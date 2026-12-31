BEGIN

  --DECLARE DATE_INI DATE;
  DECLARE DATE_END DATE;

  --SET DATE_INI = '2025-01-01';
  SET DATE_END = LAST_DAY(DATE_INI);

  -----------------------------------------------------------------------
  -- 1) BASE COMERCIAL PROMOCIONAL (venta vs promo)
  -----------------------------------------------------------------------
  CREATE OR REPLACE TEMP TABLE BASE_COMERCIAL_PROMOCIONAL AS

  WITH tmp_promocional AS (
    SELECT
      P.DAY_ID                              AS FECHA,
      P.LOC_ID                              AS ID_LOCALFISICO,
      P.PROD_ID                             AS ID_SKU,
      SUM(P.UNIDADES)                       AS UNIDADES_PROMO,
      ABS(SUM(P.MONTO_COSTO))               AS MONTO_COSTO_PROMO,
      SUM(P.MONTOVENTASINIMPUESTO)          AS MONTO_VENTA_PROMO,
      ABS(SUM(P.MONTO_REBAJA))              AS MONTO_REBAJA_PROMO
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_tottusone_prd_tot_bi_comercial_pe_vw.svw_VW_BTD_PE_ID_PROMOCIONAL` P
    LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA` R
      ON R.ID_REBAJA = P.ID_REBAJA
    WHERE
      P.DAY_ID BETWEEN DATE_INI AND DATE_END
      AND P.ID_TIPOTRANSACVENTA IN (1,30,31)
      AND P.LOC_ID <> 139
      AND (
           R.DESC_REBAJAS IS NULL
           OR NOT REGEXP_CONTAINS(
               UPPER(R.DESC_REBAJAS),
               r'(CUENTA SUELDO|EMPLEADO|NO DEFINIDO| EMP |COLABORADOR|20S DESCUENTO X COMPRAS DE 80S|30S XCOMP 70S|RSIS)'
           )
      )
    GROUP BY
      FECHA, ID_LOCALFISICO, ID_SKU
  ),

  tmp_base_comercial AS (
    SELECT
      V.ID_DIAVENTA                         AS FECHA,
      V.ID_LOCALFISICO                      AS ID_LOCALFISICO,
      V.ID_SKU                              AS ID_SKU,
      MAX(V.F_PRECIOVIGENTEV)               AS PRECIO_VIGENTE,
      SUM(V.F_UNIDADESVENTA)               AS UNIDADES_COMERCIAL,
      ABS(SUM(V.F_COSTOVENTA))             AS MONTO_COSTO_COMERCIAL,
      SUM(V.F_MONTOVENTASINIMPUESTO)       AS MONTO_VENTA_COMERCIAL
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA` V
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L
      ON V.ID_LOCALFISICO = L.ID_LOCALFISICO
    INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` S
      ON V.ID_SKU = S.ID_SKU
    WHERE
      V.ID_DIAVENTA BETWEEN DATE_INI AND DATE_END
      AND V.ID_TIPOTRANSACVENTA IN (1,30,31)
      AND V.ID_LOCALFISICO <> 139
    GROUP BY
      FECHA, ID_LOCALFISICO, ID_SKU
  )

  SELECT
    c.FECHA,
    lf.COD_LOCALFISICO,
    lf.DESC_LOCALFISICO,
    pr.COD_DIVISION,
    pr.DESC_DIVISION,
    pr.COD_DEPARTAMENTO,
    pr.DESC_DEPARTAMENTO,
    pr.COD_SUBDEPARTAMENTO,
    pr.DESC_SUBDEPARTAMENTO,
    pr.COD_CLASE,
    pr.DESC_CLASE,
    pr.COD_SUBCLASE,
    pr.DESC_SUBCLASE,
    pr.COD_SKU,
    pr.DESC_SKU,
    pr.COD_PROVEEDOR,
    pr.DESC_PROVEEDOR,
    pr.COD_MARCA,
    pr.DESC_MARCA,
    c.PRECIO_VIGENTE,
    c.MONTO_COSTO_COMERCIAL,
    c.MONTO_VENTA_COMERCIAL,
    c.UNIDADES_COMERCIAL,
    COALESCE(p.MONTO_COSTO_PROMO,  0) AS MONTO_COSTO_PROMO,
    COALESCE(p.MONTO_VENTA_PROMO,  0) AS MONTO_VENTA_PROMO,
    COALESCE(p.UNIDADES_PROMO,     0) AS UNIDADES_PROMO,
    COALESCE(p.MONTO_REBAJA_PROMO, 0) AS MONTO_REBAJA_PROMO
  FROM tmp_base_comercial c
  LEFT JOIN tmp_promocional p
    ON  c.FECHA          = p.FECHA
    AND c.ID_LOCALFISICO = p.ID_LOCALFISICO
    AND c.ID_SKU         = p.ID_SKU
  LEFT JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` pr
    ON c.ID_SKU = pr.ID_SKU
  LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` lf
    ON c.ID_LOCALFISICO = lf.ID_LOCALFISICO
  WHERE pr.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07');

  -----------------------------------------------------------------------
  -- 2) TMP_CONSOLIDADO_MPT: EXTRACCION DE MPT (tácticas + cruce)
  -----------------------------------------------------------------------
  CREATE OR REPLACE TEMP TABLE tmp_consolidado_mpt AS

  WITH pre_liq_tienda_comercial AS (
    SELECT
      'TIENDA.COM'                              AS TIPO_LIQUIDACION,
      a.CODIGOLOCALFISICO                       AS COD_LOCALFISICO,
      a.SKU                                     AS COD_SKU,
      DATE(a.FECHAINICIOVIGENCIA)               AS FECHA_INICIO_VIGENCIA,
      DATE(a.FECHAFINVIGENCIA)                  AS FECHA_FIN_VIGENCIA,
      a.PRECIOVENTA                             AS PRECIO_VIGENTE,
      a.PRECIOOFERTAUNITARIO                    AS PRECIO_OFERTA_UNITARIO
    FROM `tot-corp-comer-sbx.ic_tottus_pe.svw_miportal_base_solicitudes` a
    WHERE DATE(a.FechaRegistro) BETWEEN DATE_INI AND DATE_END
      AND a.EstadoSolicitud IN ('PENDIENTE','PROGRAMADA','ASIGNADA','FINALIZADA','ATENDIDA')
      AND a.Codigo_Division IN ('J01','J02','J03','J04','J05','J06','J07')
      AND a.LiquidacionTienda = 'SI'
  ),

  pre_liq_comercial_pmm AS (
    SELECT
      'COMERCIAL_PMM'                           AS TIPO_LIQUIDACION,
      a.CODIGOLOCALFISICO                       AS COD_LOCALFISICO,
      a.SKU                                     AS COD_SKU,
      DATE(a.FECHAINICIOVIGENCIA)               AS FECHA_INICIO_VIGENCIA,
      DATE(a.FECHAFINVIGENCIA)                  AS FECHA_FIN_VIGENCIA,
      a.PRECIOVENTA                             AS PRECIO_VIGENTE,
      a.PRECIOOFERTAUNITARIO                    AS PRECIO_OFERTA_UNITARIO
    FROM `tot-corp-comer-sbx.ic_tottus_pe.svw_miportal_base_solicitudes` a
    WHERE DATE(a.FechaRegistro) BETWEEN DATE_INI AND DATE_END
      AND a.EstadoSolicitud IN ('PENDIENTE','PROGRAMADA','ASIGNADA','FINALIZADA','ATENDIDA')
      AND a.Codigo_Division IN ('J01','J02','J03','J04','J05','J06','J07')
      AND UPPER(a.DESCRIPCIONSOLICITUD) LIKE '%LIQ%'
      AND UPPER(a.USUARIOSOLICITANTE) IN (
          'JOSE MONTAÑEZ','MARIA SEMINARIO','ALESSANDRO','KARLA MARCA',
          'INES ICAZA','MARCO','LEONARDO JARA','CHRISTIAN','YASER',
          'ADOLFO BECORENA','ALEXIA SEOPA','SALVADOR VERA','ALFONSO OSHIRO',
          'ELIZABETH ACUÑA','IAN LEON','NATALIE','RACHEL','PAMELA CERNA'
      )
  ),

  pre_liq_x_vencimiento AS (
    SELECT
      'LIQ_X_VENCIMIENTO'                                               AS TIPO_LIQUIDACION,
      d.CodigoLocal                                                     AS COD_LOCALFISICO,
      d.Sku                                                             AS COD_SKU,
      DATE(d.FechaLiquidacionIni)                                       AS FECHA_INICIO_VIGENCIA,
      DATE(d.FechaLiquidacionFin)                                       AS FECHA_FIN_VIGENCIA,
      CAST(d.PrecioLiquidacion AS FLOAT64) + CAST(d.Descuento AS FLOAT64) AS PRECIO_VIGENTE,
      CAST(d.PrecioLiquidacion AS FLOAT64)                              AS PRECIO_OFERTA_UNITARIO
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitudLiquidacionVencimiento` c
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_pe_miportaltottus_prd.svw_VW_PricingSolicitudLiquidacionVencimientoDetalle` d
      ON d.PricingSolicitudLiquidacionVencimientoId = c.PricingSolicitudLiquidacionVencimientoId
    WHERE d.Activo = 1
      AND c.FechaRegistro BETWEEN DATE_INI AND DATE_END
      AND d.FechaLiquidacionIni IS NOT NULL
      AND d.FechaLiquidacionFin IS NOT NULL
  ),

  pre_liq_descontinuados AS (
    SELECT
      'DESCONTINUADOS'                          AS TIPO_LIQUIDACION,
      a.CODIGOLOCALFISICO                                   AS COD_LOCALFISICO,
      a.SKU                                     AS COD_SKU,
      DATE(a.FECHAINICIOVIGENCIA)               AS FECHA_INICIO_VIGENCIA,
      DATE(a.FECHAFINVIGENCIA)                  AS FECHA_FIN_VIGENCIA,
      a.PRECIOVENTA                             AS PRECIO_VIGENTE,
      a.PRECIOOFERTAUNITARIO                    AS PRECIO_OFERTA_UNITARIO
    FROM `tot-corp-comer-sbx.ic_tottus_pe.svw_miportal_base_solicitudes` a
    WHERE DATE(a.FechaRegistro) BETWEEN DATE_INI AND DATE_END
      AND a.EstadoSolicitud IN ('PENDIENTE','PROGRAMADA','ASIGNADA','FINALIZADA','ATENDIDA')
      AND a.Codigo_Division IN ('J01','J02','J03','J04','J05','J06','J07')
      AND UPPER(a.DescripcionSolicitud) LIKE '%DATOS%MAESTROS%LIQ%'
  ),

  pre_tacticas_consolidadas AS (
    SELECT * FROM pre_liq_tienda_comercial
    UNION ALL
    SELECT * FROM pre_liq_comercial_pmm
    UNION ALL
    SELECT * FROM pre_liq_x_vencimiento
    UNION ALL
    SELECT * FROM pre_liq_descontinuados
  ),

  tacticas_consolidadas AS (
    SELECT
      a.TIPO_LIQUIDACION,
      FECHA,
      a.COD_LOCALFISICO,
      a.COD_SKU,
      a.PRECIO_VIGENTE,
      a.PRECIO_OFERTA_UNITARIO
    FROM pre_tacticas_consolidadas a
    CROSS JOIN UNNEST(
      GENERATE_DATE_ARRAY(
        DATE(a.FECHA_INICIO_VIGENCIA),
        LEAST(DATE(a.FECHA_FIN_VIGENCIA), DATE_END)
      )
    ) AS fecha
    -- Filtro adicional para no generar fechas fuera del rango de interés
    WHERE DATE(a.FECHA_INICIO_VIGENCIA) <= DATE_END
      AND DATE(a.FECHA_FIN_VIGENCIA)   >= DATE_INI
  ),

cruce_modelo AS (

  SELECT
    a.TIPO_LIQUIDACION,
    a.FECHA,
    a.COD_LOCALFISICO,
    a.COD_SKU,
    GREATEST(b.UNIDADES_COMERCIAL - COALESCE(b.UNIDADES_PROMO, 0),0) AS UNIDADES,
    GREATEST(b.MONTO_VENTA_COMERCIAL - COALESCE(b.MONTO_VENTA_PROMO, 0),0) AS MONTO_VENTA,
    SAFE_DIVIDE(b.MONTO_COSTO_COMERCIAL, NULLIF(b.UNIDADES_COMERCIAL,0)) * GREATEST(b.UNIDADES_COMERCIAL - COALESCE(b.UNIDADES_PROMO,0),0) AS MONTO_COSTO,

    LEAST(
        GREATEST(
            (SAFE_DIVIDE(b.MONTO_VENTA_COMERCIAL - COALESCE(b.MONTO_VENTA_PROMO,0), 
              NULLIF(b.UNIDADES_COMERCIAL - COALESCE(b.UNIDADES_PROMO,0),0))- a.PRECIO_OFERTA_UNITARIO) *
            GREATEST(b.UNIDADES_COMERCIAL - COALESCE(b.UNIDADES_PROMO,0),0),0),

        GREATEST(b.MONTO_VENTA_COMERCIAL - COALESCE(b.MONTO_VENTA_PROMO,0),0)
    ) AS MONTO_REBAJA

  FROM tacticas_consolidadas a
  LEFT JOIN BASE_COMERCIAL_PROMOCIONAL b
    ON  a.FECHA           = b.FECHA
    AND a.COD_LOCALFISICO = CAST(b.COD_LOCALFISICO AS STRING)
    AND a.COD_SKU         = CAST(b.COD_SKU AS STRING)
)

  SELECT
    v.TIPO_LIQUIDACION,
    v.FECHA,
    CAST(l.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
    l.DESC_LOCALFISICO,
    v.COD_SKU,
    COALESCE(v.UNIDADES,    0)            AS UNIDADES,
    COALESCE(v.MONTO_VENTA, 0)            AS MONTO_VENTA,
    ABS(COALESCE(v.MONTO_COSTO,   0))    AS MONTO_COSTO,
    COALESCE(v.MONTO_REBAJA, 0) AS MONTO_REBAJA
  FROM cruce_modelo v
  INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` s
    ON v.COD_SKU = s.COD_SKU
  INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` l
    ON v.COD_LOCALFISICO = CAST(l.COD_LOCALFISICO AS STRING)
  ;


CREATE OR REPLACE TEMP TABLE base_vxv AS
  WITH

  venta_volumen AS (
    SELECT
      COD_LOCAL,
      COD_SKU,
      FECHA_VENTA,
      DESC_TRANSACCION,
      MONTO_VENTA,
      UNIDS_VENTA
    FROM `tot-corp-comer-sbx.ic_dataentry.de_base_historica_venta_volumen`
    WHERE FECHA_VENTA BETWEEN DATE_INI AND DATE_END
  ),

  venta_volumen_unicos AS (
    SELECT DISTINCT
      CAST(COD_LOCAL AS NUMERIC) AS COD_LOCAL,
      COD_SKU
    FROM venta_volumen
  ),

  base_ventas AS (
    SELECT
      day_id AS FECHA,
      s.COD_SKU,
      l.COD_LOCALFISICO,
      SUM(a.TRAN_NET_AMT)                AS VENTA_SI,
      SUM(a.TRAN_COST_AMT) * -1          AS COSTO_SI  
    FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES` a
    INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` s
        ON a.prod_id = s.ID_SKU
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` l
        ON a.loc_id = l.ID_LOCALFISICO
    INNER JOIN venta_volumen_unicos v
        ON s.COD_SKU = v.COD_SKU
      AND l.COD_LOCALFISICO = v.COD_LOCAL
    WHERE day_id BETWEEN DATE_INI AND DATE_END
    GROUP BY FECHA, s.COD_SKU, l.COD_LOCALFISICO
  ),

  venta_sin_notas_credito AS (
    SELECT
      FECHA_VENTA,
      CAST(COD_LOCAL AS NUMERIC) AS COD_LOCALFISICO,
      COD_SKU,
      SUM(MONTO_VENTA) AS MONTO_VENTA,
      SUM(UNIDS_VENTA) AS UNIDADES
    FROM venta_volumen
    WHERE UPPER(DESC_TRANSACCION) <> 'NOTA DE CREDITO'
    GROUP BY FECHA_VENTA, COD_LOCALFISICO, COD_SKU
  )

  SELECT
    v.FECHA_VENTA AS FECHA,
    CAST(v.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
    v.COD_SKU,
    v.UNIDADES,
    v.MONTO_VENTA,
    b.COSTO_SI AS MONTO_COSTO,
    0 AS MONTO_REBAJA
  FROM venta_sin_notas_credito v
  INNER JOIN base_ventas b
    ON v.COD_SKU = b.COD_SKU
  AND v.COD_LOCALFISICO = b.COD_LOCALFISICO
  AND v.FECHA_VENTA = b.FECHA;

  -----------------------------------------------------------------------
  -- 2) PROMOCIONAL
  -----------------------------------------------------------------------
  CREATE OR REPLACE TEMP TABLE tmp_promocional_vxv AS
  SELECT
    P.DAY_ID AS FECHA,
    CAST(L.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
    S.COD_SKU,
    SUM(P.UNIDADES) AS UNIDADES,
    SUM(P.MONTOVENTASINIMPUESTO) AS MONTO_VENTA,
    SUM(P.MONTO_COSTO) * -1 AS MONTO_COSTO,
    SUM(P.MONTO_REBAJA) * -1 AS MONTO_REBAJA
  FROM `tot-corp-comer-sbx.svw_tot_bi_corp_tottusone_prd_tot_bi_comercial_pe_vw.svw_VW_BTD_PE_ID_PROMOCIONAL` P
  INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` S
    ON P.PROD_ID = S.ID_SKU
  INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L
    ON P.LOC_ID = L.ID_LOCALFISICO
  LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA` R
    ON R.ID_REBAJA = P.ID_REBAJA
  WHERE
    P.DAY_ID BETWEEN DATE_INI AND DATE_END
    AND R.DESC_REBAJAS = 'Dscto S/. Art'
    AND S.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07')
    AND P.ID_TIPOTRANSACVENTA IN (1,30,31)
    AND P.LOC_ID <> 139
  GROUP BY FECHA, COD_LOCALFISICO, S.COD_SKU;

  -----------------------------------------------------------------------
  -- 4) CONSOLIDACION FINAL
-----------------------------------------------------------------------
CREATE OR REPLACE TEMP TABLE base_final_agrupada AS
WITH

  dscto_manual_sin_vxv AS (
      SELECT
      'DSCT_MANUAL_SIN_VXV' AS TIPO_LIQUIDACION,
      p.FECHA AS FECHA,
      CAST(LF.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
      LF.DESC_LOCALFISICO,
      p.COD_SKU,
    GREATEST(p.UNIDADES - COALESCE(b.UNIDADES,0),0) AS UNIDADES,
    GREATEST(p.MONTO_VENTA - COALESCE(b.MONTO_VENTA,0),0) AS MONTO_VENTA,
    SAFE_DIVIDE(p.MONTO_COSTO, NULLIF(p.UNIDADES,0))
      * GREATEST(p.UNIDADES - COALESCE(b.UNIDADES,0),0) AS MONTO_COSTO,
    GREATEST(p.MONTO_REBAJA - COALESCE(b.MONTO_REBAJA,0),0) AS MONTO_REBAJA
  FROM tmp_promocional_vxv p
  LEFT JOIN base_vxv b
    ON p.FECHA = b.FECHA
  AND p.COD_LOCALFISICO = b.COD_LOCALFISICO
  AND p.COD_SKU = b.COD_SKU
  INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` J
    ON p.COD_SKU = J.COD_SKU
  INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
  ON P.COD_LOCALFISICO = CAST(LF.ID_LOCALFISICO AS STRING)
  ),

  tacticas_mpt AS (
    SELECT * FROM tmp_consolidado_mpt
  ),

  cupon_35 AS (
    SELECT
      'CUPON_35' AS TIPO_LIQUIDACION,
      P.DAY_ID AS FECHA,
      CAST(LF.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
      LF.DESC_LOCALFISICO,
      J.COD_SKU,
      SUM(P.UNIDADES) AS UNIDADES,
      SUM(P.MONTOVENTASINIMPUESTO) AS MONTO_VENTA,
      SUM(P.MONTO_COSTO) * -1  AS MONTO_COSTO,
      SUM(P.MONTO_REBAJA) * -1 AS MONTO_REBAJA
    FROM `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_ID_PROMOCIONAL` P
    INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` J
      ON P.PROD_ID = J.ID_SKU
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
      ON P.LOC_ID = LF.ID_LOCALFISICO
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA` R
      ON R.ID_REBAJA = P.ID_REBAJA
    WHERE
      P.DAY_ID BETWEEN DATE_INI AND DATE_END
      AND R.COD_REBAJA = '338966'        -- CUPON 35
      AND LF.COD_LOCALFISICO NOT IN (912,930,932,959)
    GROUP BY ALL
  ),

  liq_spfs AS (
    SELECT
      'LIQ_SPFS' AS TIPO_LIQUIDACION,
      P.DAY_ID AS FECHA,
      CAST(LF.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
      LF.DESC_LOCALFISICO,
      J.COD_SKU,
      SUM(P.UNIDADES) AS UNIDADES,
      SUM(P.MONTOVENTASINIMPUESTO) AS MONTO_VENTA,
      SUM(P.MONTO_COSTO) * -1 AS MONTO_COSTO,
      SUM(P.MONTO_REBAJA) * -1 AS MONTO_REBAJA
    FROM `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_ID_PROMOCIONAL` P
    INNER JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` J
      ON P.PROD_ID = J.ID_SKU
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
      ON P.LOC_ID = LF.ID_LOCALFISICO
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA` R
      ON R.ID_REBAJA = P.ID_REBAJA
    WHERE
      P.DAY_ID BETWEEN DATE_INI AND DATE_END
      AND UPPER(R.DESC_REBAJAS) LIKE '%LIQ%'
      AND UPPER(R.DESC_REBAJAS) NOT LIKE 'HS%'
      AND UPPER(R.DESC_REBAJAS) NOT LIKE 'TC%'
      AND UPPER(R.DESC_REBAJAS) NOT LIKE '%LIQUIDO%'
      AND LF.COD_LOCALFISICO NOT IN (912,930,932,959)
    GROUP BY ALL
  ),

  BaseCompleta AS (

  SELECT * FROM dscto_manual_sin_vxv
  UNION ALL
  SELECT * FROM cupon_35
  UNION ALL
  SELECT * FROM liq_spfs
  UNION ALL
  SELECT * FROM tacticas_mpt

  )

  SELECT b.*,
      J.COD_DIVISION,
      J.DESC_DIVISION,
      J.COD_DEPARTAMENTO,
      J.DESC_DEPARTAMENTO,
      J.COD_SUBDEPARTAMENTO,
      J.DESC_SUBDEPARTAMENTO,
      J.COD_CLASE,
      J.DESC_CLASE,
      J.COD_SUBCLASE,
      J.DESC_SUBCLASE,
      J.DESC_SKU,
      J.COD_PROVEEDOR,
      J.DESC_PROVEEDOR,
      J.COD_MARCA,
      J.DESC_MARCA
  FROM BaseCompleta b
  LEFT JOIN`tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` J
    ON b.COD_SKU = J.COD_SKU
  AND J.COD_DIVISION IN ('J01','J02', 'J03', 'J04', 'J05', 'J06', 'J07');


 
 -- CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_base_consolidado_liquidaciones` AS
  DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_consolidado_liquidaciones` WHERE FECHA BETWEEN DATE_INI AND DATE_END;

  INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_base_consolidado_liquidaciones`

  WITH

  venta_comercial_unica AS (
    SELECT
      FECHA,
      COD_LOCALFISICO,
      COD_SKU,
      SUM(MONTO_VENTA_COMERCIAL) AS VENTA_TOTAL
    FROM BASE_COMERCIAL_PROMOCIONAL
    GROUP BY FECHA, COD_LOCALFISICO, COD_SKU
  ),

  liquidaciones_por_tipo AS (
    SELECT
      c.FECHA,
      c.COD_LOCALFISICO,
      c.DESC_LOCALFISICO,
      c.COD_DIVISION,
      c.DESC_DIVISION,
      c.COD_DEPARTAMENTO,
      c.DESC_DEPARTAMENTO,
      c.COD_SUBDEPARTAMENTO,
      c.DESC_SUBDEPARTAMENTO,
      c.COD_CLASE,
      c.DESC_CLASE,
      c.COD_SUBCLASE,
      c.DESC_SUBCLASE,
      c.COD_SKU,
      c.DESC_SKU,
      c.COD_PROVEEDOR,
      c.DESC_PROVEEDOR,
      c.COD_MARCA,
      c.DESC_MARCA,
      COALESCE(bf.TIPO_LIQUIDACION, 'NO_LIQUIDACION') AS TIPO_LIQUIDACION,
      SUM(COALESCE(bf.UNIDADES,     0)) AS UNIDADES_LIQUIDACION,
      SUM(COALESCE(bf.MONTO_VENTA,  0)) AS MONTO_VENTA_LIQUIDACION,
      SUM(COALESCE(bf.MONTO_COSTO,  0)) AS MONTO_COSTO_LIQUIDACION,
      SUM(COALESCE(bf.MONTO_REBAJA, 0)) AS MONTO_REBAJA_LIQUIDACION
    FROM BASE_COMERCIAL_PROMOCIONAL c
    LEFT JOIN base_final_agrupada bf
      ON  c.FECHA           = bf.FECHA
      AND CAST(c.COD_LOCALFISICO AS STRING) = CAST(bf.COD_LOCALFISICO AS STRING)
      AND CAST(c.COD_SKU AS STRING)         = CAST(bf.COD_SKU AS STRING)
    GROUP BY
      c.FECHA,
      c.COD_LOCALFISICO,
      c.DESC_LOCALFISICO,
      c.COD_DIVISION,
      c.DESC_DIVISION,
      c.COD_DEPARTAMENTO,
      c.DESC_DEPARTAMENTO,
      c.COD_SUBDEPARTAMENTO,
      c.DESC_SUBDEPARTAMENTO,
      c.COD_CLASE,
      c.DESC_CLASE,
      c.COD_SUBCLASE,
      c.DESC_SUBCLASE,
      c.COD_SKU,
      c.DESC_SKU,
      c.COD_PROVEEDOR,
      c.DESC_PROVEEDOR,
      c.COD_MARCA,
      c.DESC_MARCA,
      bf.TIPO_LIQUIDACION
  ),

  conteo_tipos AS (
    SELECT
      FECHA,
      COD_LOCALFISICO,
      COD_SKU,
      COUNT(DISTINCT TIPO_LIQUIDACION) AS CANT_TIPOS
    FROM liquidaciones_por_tipo
    GROUP BY FECHA, COD_LOCALFISICO, COD_SKU
  )

  SELECT
    lq.FECHA,
    CAST(lq.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
    lq.DESC_LOCALFISICO,
    lq.COD_DIVISION,
    lq.DESC_DIVISION,
    lq.COD_DEPARTAMENTO,
    lq.DESC_DEPARTAMENTO,
    lq.COD_SUBDEPARTAMENTO,
    lq.DESC_SUBDEPARTAMENTO,
    lq.COD_CLASE,
    lq.DESC_CLASE,
    lq.COD_SUBCLASE,
    lq.DESC_SUBCLASE,
    lq.COD_SKU,
    lq.DESC_SKU,
    lq.COD_PROVEEDOR,
    lq.DESC_PROVEEDOR,
    lq.COD_MARCA,
    lq.DESC_MARCA,
    lq.TIPO_LIQUIDACION,
    lq.UNIDADES_LIQUIDACION,
    lq.MONTO_VENTA_LIQUIDACION,
    lq.MONTO_COSTO_LIQUIDACION,
    lq.MONTO_REBAJA_LIQUIDACION,

    CASE
      WHEN ct.CANT_TIPOS > 0
      THEN vu.VENTA_TOTAL / ct.CANT_TIPOS
      ELSE vu.VENTA_TOTAL
    END AS VENTA_TOTAL_REPARTIDA

  FROM liquidaciones_por_tipo lq

  LEFT JOIN venta_comercial_unica vu
    ON  lq.FECHA           = vu.FECHA
    AND CAST(lq.COD_LOCALFISICO AS STRING) = CAST(vu.COD_LOCALFISICO AS STRING)
    AND CAST(lq.COD_SKU AS STRING)         = CAST(vu.COD_SKU AS STRING)

  LEFT JOIN conteo_tipos ct
    ON  lq.FECHA           = ct.FECHA
    AND CAST(lq.COD_LOCALFISICO AS STRING) = CAST(ct.COD_LOCALFISICO AS STRING)
    AND CAST(lq.COD_SKU AS STRING)         = CAST(ct.COD_SKU AS STRING);

END