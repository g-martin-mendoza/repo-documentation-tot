BEGIN
  /*=================================================================================================
    NOMBRE DEL OBJETO : tot-corp-comer-sbx.ic_tottus_pe.sp_carga_historico_precios_comercial
    TABLA DESTINO     : tot-corp-comer-sbx.ic_tottus_pe.TB_HISTORICO_PRECIOS_COMERCIAL
    FRECUENCIA        : Diaria (Incremental por Deltas)

    HISTORIAL DE VERSIONES:
      | Versión | Fecha       | Autor                     | Descripción del Cambio                                                       |
      |---------|-------------|---------------------------|------------------------------------------------------------------------------|
      | v1.0.0  | 2026-11-17  | Analytics / BI Comercial  | Creación inicial con soporte One-Shot y Deltas MERGE.                        |
      | v1.3.0  | 2026-11-25  | Analytics / BI Comercial  | Integración MPT + T6 + NumeroSolicitud + Usuario en MARCA_ORIGEN.            |
      | v2.0.0  | 2026-11-25  | Analytics / BI Comercial  | Desacople de fuentes: BASELINE/NUEVOS solo PMM; CAMBIOS exclusivamente MPT.  |
  =================================================================================================*/

  DECLARE v_fecha_ejecucion DATE DEFAULT COALESCE(p_fecha_proceso, CURRENT_DATE('America/Lima') - 1);
  DECLARE v_version_sp STRING DEFAULT 'v2.0.0';
  DECLARE v_es_tabla_vacia BOOL DEFAULT FALSE;

  BEGIN
    SET v_es_tabla_vacia = (
      SELECT COUNT(1) = 0
      FROM `tot-corp-comer-sbx.ic_tottus_pe.TB_HISTORICO_PRECIOS_COMERCIAL`
      WHERE FECHA_PROCESO < v_fecha_ejecucion
    );

    MERGE `tot-corp-comer-sbx.ic_tottus_pe.TB_HISTORICO_PRECIOS_COMERCIAL` T
    USING (
      WITH
      -- [Fuente 1]: Foto diaria de PMM (solo para BASELINE o detectar SKUs NUEVOS)
      FOTO_PMM AS (
        SELECT
          mpv.PRD_LVL_CHILD AS ID_SKU,
          P.COD_SKU,
          P.DESC_SKU,
          DATE(mpv.PRC_FROM_DATE) AS FECHA_INICIO,
          DATE(mpv.PRC_TO_DATE) AS FECHA_FIN,
          CAST(mpv.PRC_PRICE AS NUMERIC) AS PRC_PRICE
        FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CHLMPVE2` mpv
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_LK_ATR_PRODUCTO` P
          ON mpv.PRD_LVL_CHILD = P.ID_SKU
        WHERE mpv.ORG_LVL_CHILD = 0
          AND mpv.PRD_UPC = 0
          AND mpv.PRC_BOOK_NUMBER = 1
          AND mpv.FECHA_PROCESO = v_fecha_ejecucion
          AND mpv.PRC_PRICE IS NOT NULL
          AND P.DESC_ESTADO NOT IN ('Purgado')
          AND P.COD_DIVISION NOT IN ('JSJ', 'J99')
        QUALIFY ROW_NUMBER() OVER (
          PARTITION BY mpv.PRD_LVL_CHILD
          ORDER BY mpv.PRC_FROM_DATE DESC, mpv.LAST_EXE_DATE DESC, mpv.PRC_KEY DESC
        ) = 1
      ),

      -- [Fuente 2]: Solicitudes REGULAR de MPT aprobadas en T6 con vigencia en v_fecha_ejecucion
      FOTO_MPT AS (
        SELECT
          P.ID_SKU,
          P.COD_SKU,
          P.DESC_SKU,
          SAFE_CAST(T1.FechaInicio AS DATE) AS FECHA_INICIO,
          SAFE_CAST(T1.FechaFin AS DATE) AS FECHA_FIN,
          CAST(T4.Precio AS NUMERIC) AS PRC_PRICE,
          CONCAT(
            'MPT - ',
            COALESCE(NULLIF(TRIM(CAST(T1.NumeroSolicitud AS STRING)), ''), 'SIN_NUM'),
            ' - ',
            COALESCE(NULLIF(TRIM(T1.NombreSolicitud), ''), 'SIN_NOMBRE'),
            ' - ',
            COALESCE(NULLIF(TRIM(T5.Email), ''), 'SIN_USUARIO')
          ) AS MARCA_MPT
        FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitud` T1
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitudMotivoDetalle` T3
          ON T1.PricingSolicitudMotivoDetalleId = T3.PricingSolicitudMotivoDetalleId
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitudDetalle` T4
          ON T1.PricingSolicitudId = T4.PricingSolicitudId
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitudProgramacion` T6
          ON T1.PricingSolicitudId = T6.PricingSolicitudId
        LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_Usuario` T5
          ON T1.UsuarioRegistroId = T5.UsuarioId
        INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_LK_ATR_PRODUCTO` P
          ON CAST(T4.Sku AS STRING) = CAST(P.COD_SKU AS STRING)
        WHERE SAFE_CAST(T1.FechaInicio AS DATE) = v_fecha_ejecucion
          AND UPPER(TRIM(T3.Descripcion)) = 'REGULAR'
          AND (
            TRIM(T6.CodigoProgramacion) = 'Precio de lista subido GCP'
            --OR REGEXP_CONTAINS(TRIM(T6.CodigoProgramacion), r'^[0-9,\s]+$')
          )
          AND T4.Precio IS NOT NULL
          AND P.DESC_ESTADO NOT IN ('Purgado')
          AND P.COD_DIVISION NOT IN ('JSJ', 'J99')
        QUALIFY ROW_NUMBER() OVER (
          PARTITION BY P.ID_SKU
          ORDER BY T1.FechaRegistro DESC, T1.PricingSolicitudId DESC
        ) = 1
      ),

      -- [Memoria Histórica]: Último precio conocido antes de v_fecha_ejecucion
      ULTIMO_ESTADO_HISTORICO AS (
        SELECT
          ID_SKU,
          PRC_PRICE AS ULTIMO_PRECIO_CONOCIDO
        FROM `tot-corp-comer-sbx.ic_tottus_pe.TB_HISTORICO_PRECIOS_COMERCIAL`
        WHERE FECHA_PROCESO < v_fecha_ejecucion
        QUALIFY ROW_NUMBER() OVER (
          PARTITION BY ID_SKU
          ORDER BY FECHA_PROCESO DESC, FECHA_INICIO DESC
        ) = 1
      ),

      -- [Rama A]: BASELINE o NUEVOS exclusivamente desde PMM (nunca genera CAMBIO)
      MOVIMIENTOS_PMM AS (
        SELECT
          v_fecha_ejecucion AS FECHA_PROCESO,
          P.ID_SKU,
          P.COD_SKU,
          P.DESC_SKU,
          P.FECHA_INICIO,
          P.FECHA_FIN,
          IF(v_es_tabla_vacia, 'BASELINE', 'NUEVO') AS TIPO_PRECIO,
          P.PRC_PRICE,
          CAST(NULL AS NUMERIC) AS PRC_PRICE_ANTERIOR,
          'PMM' AS MARCA_ORIGEN
        FROM FOTO_PMM P
        LEFT JOIN ULTIMO_ESTADO_HISTORICO U
          ON P.ID_SKU = U.ID_SKU
        WHERE v_es_tabla_vacia = TRUE
           OR U.ID_SKU IS NULL
      ),

      -- [Rama B]: CAMBIOS exclusivamente desde MPT (T6) sobre SKUs ya existentes
      MOVIMIENTOS_MPT AS (
        SELECT
          v_fecha_ejecucion AS FECHA_PROCESO,
          M.ID_SKU,
          M.COD_SKU,
          M.DESC_SKU,
          M.FECHA_INICIO,
          M.FECHA_FIN,
          'CAMBIO' AS TIPO_PRECIO,
          M.PRC_PRICE,
          U.ULTIMO_PRECIO_CONOCIDO AS PRC_PRICE_ANTERIOR,
          M.MARCA_MPT AS MARCA_ORIGEN
        FROM FOTO_MPT M
        INNER JOIN ULTIMO_ESTADO_HISTORICO U
          ON M.ID_SKU = U.ID_SKU
        WHERE v_es_tabla_vacia = FALSE
          AND M.PRC_PRICE != U.ULTIMO_PRECIO_CONOCIDO
      )

      SELECT
        *,
        CURRENT_TIMESTAMP() AS AUDIT_FECHA_CARGA,
        v_version_sp AS AUDIT_VERSION_SP
      FROM (
        SELECT * FROM MOVIMIENTOS_PMM
        UNION ALL
        SELECT * FROM MOVIMIENTOS_MPT
      )
    ) S
    ON T.FECHA_PROCESO = v_fecha_ejecucion
       AND T.ID_SKU = S.ID_SKU

    WHEN MATCHED THEN
      UPDATE SET
        T.COD_SKU = S.COD_SKU,
        T.DESC_SKU = S.DESC_SKU,
        T.FECHA_INICIO = S.FECHA_INICIO,
        T.FECHA_FIN = S.FECHA_FIN,
        T.TIPO_PRECIO = S.TIPO_PRECIO,
        T.PRC_PRICE = S.PRC_PRICE,
        T.PRC_PRICE_ANTERIOR = S.PRC_PRICE_ANTERIOR,
        T.MARCA_ORIGEN = S.MARCA_ORIGEN,
        T.AUDIT_FECHA_CARGA = S.AUDIT_FECHA_CARGA,
        T.AUDIT_VERSION_SP = S.AUDIT_VERSION_SP

    WHEN NOT MATCHED THEN
      INSERT (
        FECHA_PROCESO, ID_SKU, COD_SKU, DESC_SKU, FECHA_INICIO, FECHA_FIN,
        TIPO_PRECIO, PRC_PRICE, PRC_PRICE_ANTERIOR, MARCA_ORIGEN,
        AUDIT_FECHA_CARGA, AUDIT_VERSION_SP
      )
      VALUES (
        S.FECHA_PROCESO, S.ID_SKU, S.COD_SKU, S.DESC_SKU, S.FECHA_INICIO, S.FECHA_FIN,
        S.TIPO_PRECIO, S.PRC_PRICE, S.PRC_PRICE_ANTERIOR, S.MARCA_ORIGEN,
        S.AUDIT_FECHA_CARGA, S.AUDIT_VERSION_SP
      )

    WHEN NOT MATCHED BY SOURCE AND T.FECHA_PROCESO = v_fecha_ejecucion THEN
      DELETE;

  EXCEPTION WHEN ERROR THEN
    RAISE USING MESSAGE = FORMAT(
      'Error en sp_carga_historico_precios_comercial [Fecha Proceso: %t | Versión: %s]: %s',
      v_fecha_ejecucion,
      v_version_sp,
      @@error.message
    );
  END;
END