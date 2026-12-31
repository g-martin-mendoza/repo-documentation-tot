BEGIN
    DECLARE v_carga TIMESTAMP DEFAULT CURRENT_TIMESTAMP();

    IF p_desde IS NULL OR p_hasta IS NULL OR p_desde > p_hasta THEN
        RAISE USING MESSAGE = FORMAT(
            'sp_hist_promo_diario_sku: rango inválido (%t a %t).', p_desde, p_hasta);
    END IF;

    -- -----------------------------------------------------------------
    -- 1. Promoción ganadora por SKU y día
    -- -----------------------------------------------------------------
    CREATE TEMP TABLE tmp_diario AS
    WITH
    promos AS (
        SELECT * FROM `tot-corp-comer-sbx.promociones.de_hist_promo_tactico`
        WHERE FECHA_INICIO <= p_hasta AND FECHA_FIN >= p_desde
        UNION ALL
        SELECT * FROM `tot-corp-comer-sbx.promociones.de_hist_promo_perecibles`
        WHERE FECHA_INICIO <= p_hasta AND FECHA_FIN >= p_desde
        UNION ALL
        SELECT * FROM `tot-corp-comer-sbx.promociones.de_hist_promo_hardsell`
        WHERE FECHA_INICIO <= p_hasta AND FECHA_FIN >= p_desde
        UNION ALL
        SELECT * FROM `tot-corp-comer-sbx.promociones.de_hist_promo_boletines_mensuales`
        WHERE FECHA_INICIO <= p_hasta AND FECHA_FIN >= p_desde
    ),

    -- Una fila por día de vigencia, recortada al rango pedido
    diario AS (
        SELECT
            p.*,
            dia AS VIGENCIA,
            -- Campañas especiales (promociones.tb_promos_especiales, p. ej. BW) le ganan a todo
            CASE
                WHEN p.COD_CAMPANIA IN (SELECT COD_CAMPANIA FROM `tot-corp-comer-sbx.promociones.tb_promos_especiales`) THEN 0
                WHEN p.TIPO = 'T'  THEN 1
                WHEN p.TIPO = 'PS' THEN 2
                WHEN p.TIPO = 'HS' THEN 3
                WHEN p.TIPO = 'OU' THEN 4
                WHEN p.TIPO = 'BM' THEN 5
                ELSE 6
            END AS PRIORIDAD,
            -- Desempate DENTRO de la misma campaña y día: prioridad por mecánica.
            -- Se busca por texto para aceptar las variantes del portal y del legacy
            -- (p. ej. 'DESC. CANTIDAD' / 'DESCUENTO CANTIDAD'). CANTIDAD se evalúa
            -- antes que '%' porque 'DESC. CANTIDAD' no lleva '%' pero sí 'DESC'.
            CASE
                WHEN UPPER(p.MECANICA) LIKE '%PUNTO PRECIO%'   THEN 1
                WHEN UPPER(p.MECANICA) LIKE '%CANTIDAD%'       THEN 5
                WHEN STRPOS(p.MECANICA, '%') > 0               THEN 2   -- % DESCUENTO
                WHEN UPPER(p.MECANICA) LIKE '%PRECIO OFERTA%'  THEN 3
                WHEN UPPER(p.MECANICA) LIKE '%PACK VIRTUAL%'   THEN 4
                WHEN UPPER(p.MECANICA) LIKE '%GRATIS%'         THEN 6   -- ITEM GRATIS
                WHEN UPPER(p.MECANICA) LIKE '%AUTOLIQUIDABLE%' THEN 7
                ELSE 8                                                  -- sin mecánica / otra
            END AS PRIORIDAD_MECANICA
        FROM promos p,
        UNNEST(GENERATE_DATE_ARRAY(GREATEST(p.FECHA_INICIO, p_desde), LEAST(p.FECHA_FIN, p_hasta))) AS dia
        WHERE p.COD_SKU IS NOT NULL
    )

    SELECT
        COD_SKU,
        VIGENCIA,
        COD_CAMPANIA AS PROMOCION,
        TIPO AS CAMPANIA,
        FECHA_INICIO,
        FECHA_FIN,
        CATEGORIA,
        REGEXP_REPLACE(LLAMADA_APUESTA, r'[[:cntrl:]]', '') AS LLAMADA_APUESTA,   -- = Text.Clean
        DESC_SKU,
        DESC_MARCA,
        COD_DIVISION,
        MECANICA,
        TIPO_PROMOCION,
        TOP_DEAL_14_DIAS,
        TOP_DEAL_SEMANA_A,
        TOP_DEAL_SEMANA_B,
        CAST(NULL AS STRING) AS ARRIENDO,                                          -- pendiente
        SAFE_CAST(CONCAT(COD_SKU, FORMAT_DATE('%Y%m%d', VIGENCIA)) AS INT64) AS FECHA_SKU,
        PRIORIDAD,
        HARDSELL_CAMPANIA_ID,
        NOMBRE_CAMPANIA,
        TIPO_14_A_B,
        PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B,
        SEGMENTACION,
        v_carga AS FECHA_CARGA
    FROM diario
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY COD_SKU, VIGENCIA
        ORDER BY PRIORIDAD, FECHA_CARGA DESC, COD_CAMPANIA, PRIORIDAD_MECANICA, LLAMADA_APUESTA
    ) = 1;

    -- -----------------------------------------------------------------
    -- 2. Recarga de esos días (todo o nada)
    -- -----------------------------------------------------------------
    BEGIN
        BEGIN TRANSACTION;

        DELETE FROM `tot-corp-comer-sbx.promociones.de_hist_promo_diario_sku`
        WHERE VIGENCIA BETWEEN p_desde AND p_hasta;

        INSERT INTO `tot-corp-comer-sbx.promociones.de_hist_promo_diario_sku` (
            COD_SKU, VIGENCIA, PROMOCION, CAMPANIA, FECHA_INICIO, FECHA_FIN, CATEGORIA,
            LLAMADA_APUESTA, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, ARRIENDO, FECHA_SKU,
            PRIORIDAD, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, TIPO_14_A_B,
            PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, SEGMENTACION, FECHA_CARGA
        )
        SELECT
            COD_SKU, VIGENCIA, PROMOCION, CAMPANIA, FECHA_INICIO, FECHA_FIN, CATEGORIA,
            LLAMADA_APUESTA, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, ARRIENDO, FECHA_SKU,
            PRIORIDAD, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, TIPO_14_A_B,
            PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, SEGMENTACION, FECHA_CARGA
        FROM tmp_diario;

        COMMIT TRANSACTION;
    EXCEPTION WHEN ERROR THEN
        ROLLBACK TRANSACTION;
        RAISE USING MESSAGE = CONCAT('sp_hist_promo_diario_sku: ', @@error.message);
    END;

    -- -----------------------------------------------------------------
    -- 3. Resumen: SKU-día ganados por cada promoción
    -- -----------------------------------------------------------------
    SELECT
        p_desde AS desde,
        p_hasta AS hasta,
        CAMPANIA,
        PROMOCION,
        MIN(VIGENCIA) AS primer_dia,
        MAX(VIGENCIA) AS ultimo_dia,
        COUNT(DISTINCT COD_SKU) AS skus,
        COUNT(*) AS sku_dias
    FROM tmp_diario
    GROUP BY CAMPANIA, PROMOCION
    ORDER BY MIN(PRIORIDAD), PROMOCION;

    DROP TABLE tmp_diario;
END