BEGIN
    -- Ventana por defecto: semana anterior (lunes a domingo) a la de hoy
    DECLARE v_desde DATE DEFAULT IFNULL(p_desde,
        DATE_SUB(DATE_TRUNC(CURRENT_DATE('America/Lima'), ISOWEEK), INTERVAL 7 DAY));
    DECLARE v_hasta DATE DEFAULT IFNULL(p_hasta, DATE_ADD(v_desde, INTERVAL 6 DAY));
    DECLARE v_carga TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
    -- Antes de estas fechas es legacy: no se toca
    DECLARE v_corte_t  DATE DEFAULT DATE '2026-08-31';      -- T36
    DECLARE v_corte_ps DATE DEFAULT DATE '2026-06-08';      -- PS23

    IF v_desde > v_hasta THEN
        RAISE USING MESSAGE = FORMAT('sp_hist_promo_tactico_perecibles: ventana inválida (%t a %t).', v_desde, v_hasta);
    END IF;

    -- -----------------------------------------------------------------
    -- 1. Resultado de la query de tácticos para la semana (T y PS juntos)
    -- -----------------------------------------------------------------
    CREATE TEMP TABLE tmp_tacticos AS
    WITH
    parametros AS (
        SELECT
            p.Codigo AS CodigoParametro,
            d.Codigo,
            d.Descripcion,
            d.Valor1
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingParametroDetalle` d
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingParametro` p
            ON p.PricingParametroId = d.PricingParametroId
        WHERE d.Activo = TRUE
        AND p.Activo = TRUE
    ),

    -- Tipo T / PS y código corto: "TÁCTICO 39 SAB-DOM" -> T39, "PERECIBLES 40" -> PS40
    campanias_clasificadas AS (
        SELECT
            camp.HardSellCampaniaId, camp.NombreCampania, camp.FechaInicio, camp.FechaFin,
            CASE
                WHEN REGEXP_CONTAINS(UPPER(TRIM(camp.NombreCampania)), r'^T[AÁ]CTICO\s') THEN 'T'
                WHEN REGEXP_CONTAINS(UPPER(TRIM(camp.NombreCampania)), r'^PERECIBLES\s') THEN 'PS'
            END AS Tipo,
            REGEXP_EXTRACT(TRIM(camp.NombreCampania), r'^\S+\s+(\d+)') AS NumeroCampania
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellCampania` camp
        -- 007 = Táctico (desactivado en param 011); 012/013 = TÁCTICO CONCEPTUAL/REGULAR, 016 = PERECIBLES
        WHERE camp.TipoCampania IN ('007', '012', '013', '016')
        AND camp.Activo = TRUE
    ),

    campanias_tacticas AS (
        SELECT *, CONCAT(Tipo, NumeroCampania) AS CodCampania
        FROM campanias_clasificadas
        WHERE Tipo IS NOT NULL
        AND NumeroCampania IS NOT NULL                       -- excluye p. ej. "TACTICO PRUEBA"
        -- Campañas de prueba con número: "TACTICO 2 PRUEBA", "PERECIBLES 16 PRUEBA"
        AND NOT REGEXP_CONTAINS(UPPER(NombreCampania), r'PRUEBA|TEST')
        -- "PERECIBLES 40" duplicado (2026-09-05, 1 SKU); el real es el 1317 (2026-10-05)
        AND HardSellCampaniaId <> 1305
        -- Vigente en la ventana: al menos un día entre su inicio y su fin
        AND FechaInicio <= v_hasta
        AND FechaFin >= v_desde
        -- antes del corte manda el legacy
        AND FechaInicio >= IF(Tipo = 'T', v_corte_t, v_corte_ps)
    ),

    -- Precios y mecánica por periodo: cada mecánica los guarda en su propia tabla.
    -- En punto precio la mecánica del periodo se deduce de si tiene precio (como en el SQL Server).
    precios AS (
        SELECT
            HardSellLlamadoSubGrupoId,
            PrecioTodoMedioQuinceDias AS PVP14, PrecioCmrQuinceDias AS CMR14,
            PrecioTodoMedioSemanaA AS PVPA, PrecioCmrSemanaA AS CMRA,
            PrecioTodoMedioSemanaB AS PVPB, PrecioCmrSemanaB AS CMRB,
            IF(IFNULL(PrecioTodoMedioQuinceDias, 0) > 0 OR IFNULL(PrecioCmrQuinceDias, 0) > 0, '001', NULL) AS Mecanica15Dias,
            IF(IFNULL(PrecioTodoMedioSemanaA, 0) > 0 OR IFNULL(PrecioCmrSemanaA, 0) > 0, '001', NULL) AS MecanicaSemanaA,
            IF(IFNULL(PrecioTodoMedioSemanaB, 0) > 0 OR IFNULL(PrecioCmrSemanaB, 0) > 0, '001', NULL) AS MecanicaSemanaB
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellLlamadoSubGrupoPuntoPrecio` WHERE Activo = TRUE
        UNION ALL
        SELECT
            HardSellLlamadoSubGrupoId,
            PrecioOPorcenPvp15Dias, PrecioOPorcenCmr15Dias,
            PrecioOPorcenPvpSemanaA, PrecioOPorcenCmrSemanaA,
            PrecioOPorcenPvpSemanaB, PrecioOPorcenCmrSemanaB,
            Mecanica15Dias, MecanicaSemanaA, MecanicaSemanaB
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellLlamadoSubGrupoMecanica` WHERE Activo = TRUE
        UNION ALL
        SELECT
            HardSellLlamadoSubGrupoId,
            PrecioPvp15Dias, PrecioCmr15Dias,
            PrecioPvpSemanaA, PrecioCmrSemanaA,
            PrecioPvpSemanaB, PrecioCmrSemanaB,
            Mecanica15Dias, MecanicaSemanaA, MecanicaSemanaB
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellLlamadoSubGrupoPackVirtual` WHERE Activo = TRUE
        UNION ALL
        SELECT
            HardSellLlamadoSubGrupoId,
            PrecioPorcenPvp15Dias, PrecioPorcenCmr15Dias,
            PrecioPorcenPvpSemanaA, PrecioPorcenCmrSemanaA,
            PrecioPorcenPvpSemanaB, PrecioPorcenCmrSemanaB,
            Mecanica15Dias, MecanicaSemanaA, MecanicaSemanaB
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellLlamadoSubGrupoAutoliquidable` WHERE Activo = TRUE
    ),

    HSCCS_activos AS (
        SELECT *
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellCampaniaCategoriaSku`
        WHERE Activo = TRUE
    ),

    -- Atributos de producto; COD_SKU se repite en algunos casos -> la carga más reciente
    atr_producto AS (
        SELECT COD_SKU, DESC_SKU, DESC_MARCA, COD_DIVISION
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_LK_ATR_PRODUCTO`
        WHERE COD_SKU IN (SELECT CAST(SKU AS STRING) FROM HSCCS_activos)
        QUALIFY ROW_NUMBER() OVER (PARTITION BY COD_SKU ORDER BY fecha_proceso DESC) = 1
    ),

    -- TopDeal* viene como ["006","007"]; se cruza con parámetro 091 por Valor1
    topdeal_agg AS (
        SELECT
            x.HardSellCampaniaCategoriaSkuId,
            STRING_AGG(IF(x.origen = 'TD', t.Descripcion, NULL), ', ' ORDER BY x.pos) AS TopDeal,
            STRING_AGG(IF(x.origen = 'A',  t.Descripcion, NULL), ', ' ORDER BY x.pos) AS TopDealSemanaA,
            STRING_AGG(IF(x.origen = 'B',  t.Descripcion, NULL), ', ' ORDER BY x.pos) AS TopDealSemanaB
        FROM (
            SELECT s.HardSellCampaniaCategoriaSkuId, 'TD' AS origen, v, pos
            FROM HSCCS_activos s, UNNEST(JSON_VALUE_ARRAY(NULLIF(s.TopDeal, ''))) v WITH OFFSET pos
            UNION ALL
            SELECT s.HardSellCampaniaCategoriaSkuId, 'A', v, pos
            FROM HSCCS_activos s, UNNEST(JSON_VALUE_ARRAY(NULLIF(s.TopDealSemanaA, ''))) v WITH OFFSET pos
            UNION ALL
            SELECT s.HardSellCampaniaCategoriaSkuId, 'B', v, pos
            FROM HSCCS_activos s, UNNEST(JSON_VALUE_ARRAY(NULLIF(s.TopDealSemanaB, ''))) v WITH OFFSET pos
        ) x
        INNER JOIN parametros t
            ON t.CodigoParametro = '091'
            AND t.Valor1 = x.v
        GROUP BY x.HardSellCampaniaCategoriaSkuId
    )

    SELECT
        camp.Tipo AS TIPO,
        camp.CodCampania AS COD_CAMPANIA,
        camp.HardSellCampaniaId AS HARDSELL_CAMPANIA_ID,
        camp.NombreCampania AS NOMBRE_CAMPANIA,
        camp.FechaInicio AS FECHA_INICIO,
        camp.FechaFin AS FECHA_FIN,
        catparam.Descripcion AS CATEGORIA,
        subGru.LlamadoComercial AS LLAMADA_APUESTA,
        CAST(HSCCS.SKU AS STRING) AS COD_SKU,
        atr.DESC_SKU,
        atr.DESC_MARCA,
        atr.COD_DIVISION,
        -- Mecánica desde el llamado (parámetro 079), así no depende de que exista la tabla de detalle
        IF(llam.Mecanica = '030', 'AUTOLIQUIDABLES', mecparam.Descripcion) AS MECANICA,
        -- Periodos con mecánica ("14", "A", "B"); ARRAY_TO_STRING omite los NULL
        NULLIF(ARRAY_TO_STRING([
            IF(pr.Mecanica15Dias IS NOT NULL, '14', NULL),
            IF(pr.MecanicaSemanaA IS NOT NULL, 'A', NULL),
            IF(pr.MecanicaSemanaB IS NOT NULL, 'B', NULL)
        ], ', '), '') AS TIPO_14_A_B,
        -- NULL = sin fila en la tabla de la mecánica (hoy punto precio está vacía en BQ)
        CAST(pr.PVP14 AS NUMERIC) AS PVP_14,
        CAST(pr.CMR14 AS NUMERIC) AS CMR_14,
        CAST(pr.PVPA AS NUMERIC) AS PVP_A,
        CAST(pr.CMRA AS NUMERIC) AS CMR_A,
        CAST(pr.PVPB AS NUMERIC) AS PVP_B,
        CAST(pr.CMRB AS NUMERIC) AS CMR_B,
        IF(IFNULL(pr.CMR14, 0) > 0 OR IFNULL(pr.CMRA, 0) > 0 OR IFNULL(pr.CMRB, 0) > 0, 'CON CMR', NULL) AS TIPO_PROMOCION,
        td.TopDeal AS TOP_DEAL_14_DIAS,
        td.TopDealSemanaA AS TOP_DEAL_SEMANA_A,
        td.TopDealSemanaB AS TOP_DEAL_SEMANA_B,
        segm.Descripcion AS SEGMENTACION,
        v_desde AS FECHA_PROCESO,                       -- lunes de la ventana de la última carga
        v_carga AS FECHA_CARGA
    FROM campanias_tacticas camp
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellCampaniaCategoria` cate
        ON cate.HardSellCampaniaId = camp.HardSellCampaniaId AND cate.Activo = TRUE
    INNER JOIN parametros catparam
        ON catparam.CodigoParametro = '077'
        AND catparam.Codigo = cate.CodigoCategoria
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellCampaniaCategoriaLlamado` llam
        ON llam.HardSellCampaniaCategoriaId = cate.HardSellCampaniaCategoriaId AND llam.Activo = TRUE
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellLlamadoSubGrupo` subGru
        ON subGru.HardSellCampaniaCategoriaLlamadoId = llam.HardSellCampaniaCategoriaLlamadoId AND subGru.Activo = TRUE
    INNER JOIN HSCCS_activos HSCCS
        ON HSCCS.HardSellLlamadoSubGrupoId = subGru.HardSellLlamadoSubGrupoId
    LEFT JOIN atr_producto atr
        ON atr.COD_SKU = CAST(HSCCS.SKU AS STRING)
    LEFT JOIN parametros mecparam
        ON mecparam.CodigoParametro = '079'
        AND mecparam.Codigo = llam.Mecanica
    -- LEFT: svw_VW_HardSellLlamadoSubGrupoPuntoPrecio está vacía (0 filas al 2026-11-02);
    -- con INNER se perdían todos los SKUs de PUNTO PRECIO
    LEFT JOIN precios pr
        ON pr.HardSellLlamadoSubGrupoId = subGru.HardSellLlamadoSubGrupoId
    LEFT JOIN parametros segm
        ON segm.CodigoParametro = '095'
        AND segm.Codigo = subGru.Segmentacion
    LEFT JOIN topdeal_agg td
        ON td.HardSellCampaniaCategoriaSkuId = HSCCS.HardSellCampaniaCategoriaSkuId;

    -- -----------------------------------------------------------------
    -- 2. Recarga por campaña en cada histórico (todo o nada)
    --    Sólo las campañas que trajeron filas: una campaña vacía en la foto no borra lo cargado.
    -- -----------------------------------------------------------------
    BEGIN
        BEGIN TRANSACTION;

        DELETE FROM `tot-corp-comer-sbx.promociones.de_hist_promo_tactico`
        WHERE HARDSELL_CAMPANIA_ID IN (SELECT DISTINCT HARDSELL_CAMPANIA_ID FROM tmp_tacticos WHERE TIPO = 'T')
        AND FECHA_INICIO >= v_corte_t;                      -- nunca borra filas legacy

        INSERT INTO `tot-corp-comer-sbx.promociones.de_hist_promo_tactico` (
            TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, FECHA_INICIO, FECHA_FIN,
            CATEGORIA, LLAMADA_APUESTA, COD_SKU, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA,
            TIPO_14_A_B, PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, SEGMENTACION,
            FECHA_PROCESO, FECHA_CARGA
        )
        SELECT
            TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, FECHA_INICIO, FECHA_FIN,
            CATEGORIA, LLAMADA_APUESTA, COD_SKU, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA,
            TIPO_14_A_B, PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, SEGMENTACION,
            FECHA_PROCESO, FECHA_CARGA
        FROM tmp_tacticos
        WHERE TIPO = 'T';

        DELETE FROM `tot-corp-comer-sbx.promociones.de_hist_promo_perecibles`
        WHERE HARDSELL_CAMPANIA_ID IN (SELECT DISTINCT HARDSELL_CAMPANIA_ID FROM tmp_tacticos WHERE TIPO = 'PS')
        AND FECHA_INICIO >= v_corte_ps;                     -- nunca borra filas legacy

        INSERT INTO `tot-corp-comer-sbx.promociones.de_hist_promo_perecibles` (
            TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, FECHA_INICIO, FECHA_FIN,
            CATEGORIA, LLAMADA_APUESTA, COD_SKU, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA,
            TIPO_14_A_B, PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, SEGMENTACION,
            FECHA_PROCESO, FECHA_CARGA
        )
        SELECT
            TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, NOMBRE_CAMPANIA, FECHA_INICIO, FECHA_FIN,
            CATEGORIA, LLAMADA_APUESTA, COD_SKU, DESC_SKU, DESC_MARCA, COD_DIVISION, MECANICA,
            TIPO_14_A_B, PVP_14, CMR_14, PVP_A, CMR_A, PVP_B, CMR_B, TIPO_PROMOCION,
            TOP_DEAL_14_DIAS, TOP_DEAL_SEMANA_A, TOP_DEAL_SEMANA_B, SEGMENTACION,
            FECHA_PROCESO, FECHA_CARGA
        FROM tmp_tacticos
        WHERE TIPO = 'PS';

        COMMIT TRANSACTION;
    EXCEPTION WHEN ERROR THEN
        ROLLBACK TRANSACTION;
        RAISE USING MESSAGE = CONCAT('sp_hist_promo_tactico_perecibles: ', @@error.message);
    END;

    -- -----------------------------------------------------------------
    -- 3. Resumen de lo cargado
    -- -----------------------------------------------------------------
    SELECT
        v_desde AS ventana_desde,
        v_hasta AS ventana_hasta,
        TIPO,
        COD_CAMPANIA,
        HARDSELL_CAMPANIA_ID,
        NOMBRE_CAMPANIA,
        COUNT(*) AS filas_insertadas
    FROM tmp_tacticos
    GROUP BY 1, 2, 3, 4, 5, 6
    ORDER BY TIPO, NOMBRE_CAMPANIA;

    DROP TABLE tmp_tacticos;
END