BEGIN
    DECLARE v_fecha DATE DEFAULT IFNULL(p_fecha, CURRENT_DATE('America/Lima'));
    -- Semana anterior completa (lunes a domingo)
    DECLARE v_desde DATE DEFAULT DATE_SUB(DATE_TRUNC(v_fecha, ISOWEEK), INTERVAL 7 DAY);
    DECLARE v_hasta DATE DEFAULT DATE_ADD(v_desde, INTERVAL 6 DAY);
    DECLARE v_inicio TIMESTAMP DEFAULT CURRENT_TIMESTAMP();   -- para saber qué filas cargó esta corrida
    DECLARE v_diario_desde DATE;
    DECLARE v_diario_hasta DATE;

    -- -----------------------------------------------------------------
    -- 1. Fechas de ANTES de las campañas del portal vigentes en la ventana
    --    (las filas legacy tienen HARDSELL_CAMPANIA_ID NULL y no se recargan)
    -- -----------------------------------------------------------------
    CREATE TEMP TABLE tmp_antes AS
    SELECT HARDSELL_CAMPANIA_ID, MIN(FECHA_INICIO) AS INICIO_ANTES, MAX(FECHA_FIN) AS FIN_ANTES
    FROM (
        SELECT HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_tactico`
        UNION ALL
        SELECT HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_perecibles`
        UNION ALL
        SELECT HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_hardsell`
        UNION ALL
        SELECT HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_boletines_mensuales`
    )
    WHERE HARDSELL_CAMPANIA_ID IS NOT NULL
    GROUP BY HARDSELL_CAMPANIA_ID
    HAVING MIN(FECHA_INICIO) <= v_hasta AND MAX(FECHA_FIN) >= v_desde;

    -- -----------------------------------------------------------------
    -- 2. Cargas de cada tipo de campaña (todas con la misma ventana)
    -- -----------------------------------------------------------------
    CALL `tot-corp-comer-sbx.promociones.sp_hist_promo_tactico_perecibles`(v_desde, v_hasta);
    CALL `tot-corp-comer-sbx.promociones.sp_hist_promo_hardsell`(v_desde, v_hasta);
    CALL `tot-corp-comer-sbx.promociones.sp_hist_promo_boletines_mensuales`(v_desde, v_hasta);

    -- -----------------------------------------------------------------
    -- 3. Lo que cargó esta corrida y rango de días a recalcular en la diaria
    -- -----------------------------------------------------------------
    CREATE TEMP TABLE tmp_cargado AS
    SELECT TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_tactico`             WHERE FECHA_CARGA >= v_inicio
    UNION ALL
    SELECT TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_perecibles`          WHERE FECHA_CARGA >= v_inicio
    UNION ALL
    SELECT TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_hardsell`            WHERE FECHA_CARGA >= v_inicio
    UNION ALL
    SELECT TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID, FECHA_INICIO, FECHA_FIN FROM `tot-corp-comer-sbx.promociones.de_hist_promo_boletines_mensuales` WHERE FECHA_CARGA >= v_inicio;

    -- Como mínimo la ventana; se amplía con las fechas de antes y de después de las campañas
    SET (v_diario_desde, v_diario_hasta) = (
        SELECT AS STRUCT
            LEAST(v_desde, IFNULL(MIN(FECHA_INICIO), v_desde)),
            GREATEST(v_hasta, IFNULL(MAX(FECHA_FIN), v_hasta))
        FROM (
            SELECT FECHA_INICIO, FECHA_FIN FROM tmp_cargado
            UNION ALL
            SELECT INICIO_ANTES, FIN_ANTES FROM tmp_antes
        )
    );

    CALL `tot-corp-comer-sbx.promociones.sp_hist_promo_diario_sku`(v_diario_desde, v_diario_hasta);

    -- -----------------------------------------------------------------
    -- 4. Resumen de lo cargado en esta corrida
    -- -----------------------------------------------------------------
    SELECT
        v_fecha AS fecha_ejecucion,
        v_desde AS ventana_desde,
        v_hasta AS ventana_hasta,
        v_diario_desde AS diario_desde,
        v_diario_hasta AS diario_hasta,
        TIPO,
        COD_CAMPANIA,
        HARDSELL_CAMPANIA_ID,
        MIN(FECHA_INICIO) AS fecha_inicio,
        MAX(FECHA_FIN) AS fecha_fin,
        COUNT(*) AS filas
    FROM tmp_cargado
    GROUP BY TIPO, COD_CAMPANIA, HARDSELL_CAMPANIA_ID
    ORDER BY TIPO, COD_CAMPANIA;

    DROP TABLE tmp_cargado;
    DROP TABLE tmp_antes;
END