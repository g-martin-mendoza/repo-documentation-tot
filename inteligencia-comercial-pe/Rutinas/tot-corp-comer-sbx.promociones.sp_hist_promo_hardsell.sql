BEGIN
    -- Ventana por defecto: semana anterior (lunes a domingo) a la de hoy
    DECLARE v_desde DATE DEFAULT IFNULL(p_desde,
        DATE_SUB(DATE_TRUNC(CURRENT_DATE('America/Lima'), ISOWEEK), INTERVAL 7 DAY));
    DECLARE v_hasta DATE DEFAULT IFNULL(p_hasta, DATE_ADD(v_desde, INTERVAL 6 DAY));
    DECLARE v_carga TIMESTAMP DEFAULT CURRENT_TIMESTAMP();
    DECLARE v_corte_legacy DATE DEFAULT DATE '2026-02-05';   -- antes de esto es legacy: no se toca

    IF v_desde > v_hasta THEN
        RAISE USING MESSAGE = FORMAT('sp_hist_promo_hardsell: ventana inválida (%t a %t).', v_desde, v_hasta);
    END IF;

    -- -----------------------------------------------------------------
    -- 1. HardSell vigentes en la ventana; aviso si no hay ninguna
    -- -----------------------------------------------------------------
    -- "HARDSELL 21" -> 21. Fechas de los golpes A y B: promociones.tb_promo_mapa_fechas
    -- (HS21A, HS21B por año). Corrige campañas con fecha mal en el portal (HS18: portal
    -- 08/09, real 03/09). Si la campaña no está en el mapa, se usan las fechas del portal
    -- y la mitad A termina en la mitad del periodo (redondeada hacia arriba).
    CREATE TEMP TABLE tmp_campanias_hs AS
    WITH
    portal AS (
        SELECT
            camp.HardSellCampaniaId, camp.NombreCampania,
            camp.FechaInicio AS FechaInicioPortal, camp.FechaFin AS FechaFinPortal,
            REGEXP_EXTRACT(UPPER(TRIM(camp.NombreCampania)), r'^HARDSELL\s+(\d+)') AS NumeroCampania
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_HardSellCampania` camp
        -- 009 = Hardsell (desactivado en param 011); 010/011 = HARDSELL CONCEPTUAL/REGULAR
        WHERE camp.TipoCampania IN ('009', '010', '011')
        AND camp.Activo = TRUE
        AND REGEXP_CONTAINS(UPPER(TRIM(camp.NombreCampania)), r'^HARDSELL\s+\d+')
        AND NOT REGEXP_CONTAINS(UPPER(camp.NombreCampania), r'PRUEBA|TEST')   -- p. ej. "Hardsell 14 - Test"
    ),
    mapa AS (   -- una fila por HardSell y año: golpe A y golpe B
        SELECT
            ANIO,
            LEFT(COD_CAMPANIA, LENGTH(COD_CAMPANIA) - 1) AS COD_BASE,          -- HS21A -> HS21
            MIN(IF(ENDS_WITH(COD_CAMPANIA, 'A'), FECHA_INICIO, NULL)) AS IniA,
            MAX(IF(ENDS_WITH(COD_CAMPANIA, 'A'), FECHA_FIN, NULL))    AS FinA,
            MIN(IF(ENDS_WITH(COD_CAMPANIA, 'B'), FECHA_INICIO, NULL)) AS IniB,
            MAX(IF(ENDS_WITH(COD_CAMPANIA, 'B'), FECHA_FIN, NULL))    AS FinB
        FROM `tot-corp-comer-sbx.promociones.tb_promo_mapa_fechas`
        WHERE TIPO_CAMPANIA = 'HS'
        GROUP BY 1, 2
    ),
    fechas AS (
        SELECT
            p.HardSellCampaniaId, p.NombreCampania, p.NumeroCampania,
            p.FechaInicioPortal, p.FechaFinPortal,
            m.COD_BASE IS NOT NULL AS EnMapa,
            IFNULL(m.IniA, p.FechaInicioPortal) AS FechaInicio,
            IFNULL(m.FinA, DATE_ADD(p.FechaInicioPortal, INTERVAL
                CAST(CEIL((DATE_DIFF(p.FechaFinPortal, p.FechaInicioPortal, DAY) + 1) / 2) AS INT64) - 1 DAY)) AS FinA,
            m.IniB,
            IFNULL(m.FinB, p.FechaFinPortal) AS FechaFin
        FROM portal p
        LEFT JOIN mapa m
            ON m.COD_BASE = CONCAT('HS', LPAD(p.NumeroCampania, 2, '0'))
            AND m.ANIO = EXTRACT(YEAR FROM p.FechaInicioPortal)
    )
    SELECT
        * EXCEPT (IniB),
        IFNULL(IniB, DATE_ADD(FinA, INTERVAL 1 DAY)) AS InicioB
    FROM fechas
    -- Vigente en la ventana: al menos un día entre el inicio real (golpe A) y el fin (golpe B)
    WHERE FechaInicio <= v_hasta
    AND FechaFin >= v_desde
    AND FechaInicio >= v_corte_legacy;                      -- antes del corte manda el legacy

    -- Ventana sin HardSell vigente: aviso y termina sin tocar la tabla
    IF (SELECT COUNT(*) FROM tmp_campanias_hs) = 0 THEN
        SELECT
            v_desde AS ventana_desde,
            v_hasta AS ventana_hasta,
            FORMAT('AVISO: no hay ninguna HardSell vigente entre %t y %t. No se cargó nada.',
                   v_desde, v_hasta) AS aviso;
        DROP TABLE tmp_campanias_hs;
        RETURN;
    END IF;

    -- -----------------------------------------------------------------
    -- 2. Detalle de la campaña partido en A y B (= qry_hardsell_resumen.sql)
    -- -----------------------------------------------------------------
    CREATE TEMP TABLE tmp_hardsell AS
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
    ),

    -- Detalle de la campaña completa, igual que la query de tácticos
    detalle AS (
        SELECT
            camp.HardSellCampaniaId,
            camp.NumeroCampania,
            camp.NombreCampania,
            camp.FechaInicio,
            camp.FechaFin,
            camp.FinA,
            camp.InicioB,
            catparam.Descripcion AS categoria,
            subGru.LlamadoComercial AS llamada_apuesta,
            HSCCS.SKU AS cod_sku,
            atr.DESC_SKU AS desc_sku,
            atr.DESC_MARCA AS desc_marca,
            atr.COD_DIVISION AS cod_division,
            -- Mecánica desde el llamado (parámetro 079), así no depende de que exista la tabla de detalle
            IF(llam.Mecanica = '030', 'AUTOLIQUIDABLES', mecparam.Descripcion) AS mecanica,
            llam.Mecanica AS cod_mecanica,                      -- 001 = PUNTO PRECIO
            -- Periodos con mecánica ("14", "A", "B"); ARRAY_TO_STRING omite los NULL
            NULLIF(ARRAY_TO_STRING([
                IF(pr.Mecanica15Dias IS NOT NULL, '14', NULL),
                IF(pr.MecanicaSemanaA IS NOT NULL, 'A', NULL),
                IF(pr.MecanicaSemanaB IS NOT NULL, 'B', NULL)
            ], ', '), '') AS tipo_14_a_b,
            pr.Mecanica15Dias IS NOT NULL AS en_14,
            pr.MecanicaSemanaA IS NOT NULL AS en_a,
            pr.MecanicaSemanaB IS NOT NULL AS en_b,
            -- NULL = sin fila en la tabla de la mecánica (hoy punto precio está vacía en BQ)
            pr.PVP14 AS pvp_14,
            pr.CMR14 AS cmr_14,
            pr.PVPA AS pvp_a,
            pr.CMRA AS cmr_a,
            pr.PVPB AS pvp_b,
            pr.CMRB AS cmr_b,
            IF(IFNULL(pr.CMR14, 0) > 0 OR IFNULL(pr.CMRA, 0) > 0 OR IFNULL(pr.CMRB, 0) > 0, 'CON CMR', NULL) AS tipo_promocion,
            td.TopDeal AS top_deal_14_dias,
            td.TopDealSemanaA AS top_deal_semana_a,
            td.TopDealSemanaB AS top_deal_semana_b,
            segm.Descripcion AS segmentacion
        FROM tmp_campanias_hs camp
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
            ON td.HardSellCampaniaCategoriaSkuId = HSCCS.HardSellCampaniaCategoriaSkuId
    )

    -- Cada fila se replica en A y B y se queda sólo en la mitad que le toca
    SELECT
        'HS' AS TIPO,
        CONCAT('HS', d.NumeroCampania, mitad) AS COD_CAMPANIA,
        d.HardSellCampaniaId AS HARDSELL_CAMPANIA_ID,
        d.NombreCampania AS NOMBRE_CAMPANIA,
        IF(mitad = 'A', d.FechaInicio, d.InicioB) AS FECHA_INICIO,
        IF(mitad = 'A', d.FinA, d.FechaFin) AS FECHA_FIN,
        d.categoria AS CATEGORIA,
        d.llamada_apuesta AS LLAMADA_APUESTA,
        CAST(d.cod_sku AS STRING) AS COD_SKU,
        d.desc_sku AS DESC_SKU,
        d.desc_marca AS DESC_MARCA,
        d.cod_division AS COD_DIVISION,
        d.mecanica AS MECANICA,
        d.tipo_14_a_b AS TIPO_14_A_B,
        CAST(d.pvp_14 AS NUMERIC) AS PVP_14,
        CAST(d.cmr_14 AS NUMERIC) AS CMR_14,
        CAST(d.pvp_a AS NUMERIC) AS PVP_A,
        CAST(d.cmr_a AS NUMERIC) AS CMR_A,
        CAST(d.pvp_b AS NUMERIC) AS PVP_B,
        CAST(d.cmr_b AS NUMERIC) AS CMR_B,
        d.tipo_promocion AS TIPO_PROMOCION,
        d.top_deal_14_dias AS TOP_DEAL_14_DIAS,
        d.top_deal_semana_a AS TOP_DEAL_SEMANA_A,
        d.top_deal_semana_b AS TOP_DEAL_SEMANA_B,
        d.segmentacion AS SEGMENTACION,
        v_desde AS FECHA_PROCESO,                       -- lunes de la ventana de la última carga
        v_carga AS FECHA_CARGA
    FROM detalle d
    CROSS JOIN UNNEST(['A', 'B']) AS mitad
    WHERE (d.tipo_14_a_b IS NULL                 -- vacío -> en ambas
       OR d.en_14                                -- 14 días -> en ambas
       OR (mitad = 'A' AND d.en_a)
       OR (mitad = 'B' AND d.en_b))
    -- PUNTO PRECIO sin ningún precio (PVP/CMR de 14, A y B en 0 o NULL) no se carga:
    -- son SKUs inscritos en el llamado sin precio promocional (~58% de punto precio).
    -- Así no le ganan en prioridad a otra promoción que sí tiene precio. Otras mecánicas no se tocan.
    AND NOT (
        IFNULL(d.cod_mecanica, '') = '001'
        AND GREATEST(IFNULL(d.pvp_14, 0), IFNULL(d.cmr_14, 0),
                     IFNULL(d.pvp_a, 0),  IFNULL(d.cmr_a, 0),
                     IFNULL(d.pvp_b, 0),  IFNULL(d.cmr_b, 0)) = 0
    );

    -- Hay HardSell vigente pero ninguna trae SKUs activos: error, no se borra nada
    IF (SELECT COUNT(*) FROM tmp_hardsell) = 0 THEN
        RAISE USING MESSAGE = FORMAT(
            'sp_hist_promo_hardsell: %s vigente entre %t y %t pero sin SKUs activos.',
            (SELECT STRING_AGG(NombreCampania, ', ') FROM tmp_campanias_hs), v_desde, v_hasta);
    END IF;

    -- -----------------------------------------------------------------
    -- 3. Recarga de esas campañas en el histórico (todo o nada)
    --    Sólo las que trajeron filas: una campaña vacía en la foto no borra lo cargado.
    -- -----------------------------------------------------------------
    BEGIN
        BEGIN TRANSACTION;

        DELETE FROM `tot-corp-comer-sbx.promociones.de_hist_promo_hardsell`
        WHERE HARDSELL_CAMPANIA_ID IN (SELECT DISTINCT HARDSELL_CAMPANIA_ID FROM tmp_hardsell)
        AND FECHA_INICIO >= v_corte_legacy;                 -- nunca borra filas legacy

        INSERT INTO `tot-corp-comer-sbx.promociones.de_hist_promo_hardsell` (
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
        FROM tmp_hardsell;

        COMMIT TRANSACTION;
    EXCEPTION WHEN ERROR THEN
        ROLLBACK TRANSACTION;
        RAISE USING MESSAGE = CONCAT('sp_hist_promo_hardsell: ', @@error.message);
    END;

    -- -----------------------------------------------------------------
    -- 4. Resumen de lo cargado
    -- -----------------------------------------------------------------
    SELECT
        v_desde AS ventana_desde,
        v_hasta AS ventana_hasta,
        h.COD_CAMPANIA,
        h.HARDSELL_CAMPANIA_ID,
        h.NOMBRE_CAMPANIA,
        h.FECHA_INICIO,
        h.FECHA_FIN,
        IF(c.EnMapa, 'tb_promo_mapa_fechas',
           'PORTAL (no está en tb_promo_mapa_fechas: revisar)') AS origen_fechas,
        DATE(c.FechaInicioPortal) AS inicio_portal,
        DATE(c.FechaFinPortal) AS fin_portal,
        COUNT(*) AS filas_insertadas
    FROM tmp_hardsell h
    INNER JOIN tmp_campanias_hs c
        ON c.HardSellCampaniaId = h.HARDSELL_CAMPANIA_ID
    GROUP BY 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
    ORDER BY h.COD_CAMPANIA;

    DROP TABLE tmp_hardsell;
    DROP TABLE tmp_campanias_hs;
END