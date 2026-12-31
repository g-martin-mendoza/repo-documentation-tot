BEGIN

-- ==========================================================
-- 00. PARAMETROS Y CONFIGURACION
-- ==========================================================
DECLARE v_fecha DATE DEFAULT date_ini;

DECLARE v_fecha_anterior DATE DEFAULT DATE_SUB(v_fecha, INTERVAL 1 DAY);

DECLARE v_inicio_pareto DATE DEFAULT DATE_SUB(v_fecha, INTERVAL 90 DAY);

DECLARE v_fin_pareto DATE DEFAULT DATE_SUB(v_fecha, INTERVAL 1 DAY);

DECLARE
  v_ultimo_cierre
    DATE
      DEFAULT
        CURRENT_DATE('America/Lima');

DECLARE v_es_ultimo_cierre BOOL DEFAULT v_fecha = v_ultimo_cierre;

-- Configuracion de llaves de la fuente de motivos.
-- Valores permitidos: ID / COD.
-- Validar semanticamente antes del reproceso masivo.

DECLARE v_modo_local STRING DEFAULT 'COD';
DECLARE v_modo_producto STRING DEFAULT 'COD';

-- Umbral preventivo de cobertura del cruce logistico.
-- Configurable luego de validar la fuente.

DECLARE v_min_cobertura FLOAT64 DEFAULT 0.50;

DECLARE v_total_base INT64;
DECLARE v_total_quiebres INT64;
DECLARE v_match_elegido INT64;
DECLARE v_mejor_match INT64;
DECLARE v_cobertura_motivo FLOAT64;
DECLARE v_surtido_disponible BOOL;

ASSERT v_fecha IS NOT NULL
AS 'La fecha de evaluacion no puede ser nula';

ASSERT v_fecha <= v_ultimo_cierre
AS 'La fecha debe corresponder a un dia cerrado';

ASSERT v_modo_local IN ('ID', 'COD')
AS 'Modo de local invalido';

ASSERT v_modo_producto IN ('ID', 'COD')
AS 'Modo de producto invalido';

-- ==========================================================
-- 01. MAESTRO DE PRODUCTOS
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_dim_producto
AS
SELECT DISTINCT
  ID_SKU,
  COD_SKU,
  COD_DIVISION,
  DESC_DIVISION,
  COD_DEPARTAMENTO,
  DESC_DEPARTAMENTO,
  COD_SUBDEPARTAMENTO,
  DESC_SUBDEPARTAMENTO,
  COD_CLASE,
  DESC_CLASE,
  COD_SUBCLASE,
  DESC_SUBCLASE,
  DESC_SKU,
  DESC_MARCA,
  DESC_PROVEEDOR,
  DESC_ESTADO
FROM
  `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO`
WHERE UPPER(COD_DIVISION) IN ('J01', 'J02', 'J05');

CREATE OR REPLACE TEMP TABLE tmp_q_map_producto
AS
SELECT DISTINCT
  ID_SKU,
  COD_SKU,
  COD_DIVISION
FROM tmp_q_dim_producto;

ASSERT
  NOT EXISTS(
    SELECT ID_SKU
    FROM tmp_q_map_producto
    GROUP BY ID_SKU
    HAVING COUNT(*) > 1
  )
AS 'Existen multiples homologaciones para ID_SKU';

-- ==========================================================
-- 02. MAESTRO DE LOCALES
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_dim_local
AS
SELECT DISTINCT
  ID_LOCALFISICO,
  COD_LOCALFISICO,
  DESC_LOCALFISICO
FROM
  `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`;

CREATE OR REPLACE TEMP TABLE tmp_q_map_local
AS
SELECT DISTINCT
  ID_LOCALFISICO,
  COD_LOCALFISICO
FROM tmp_q_dim_local;

ASSERT
  NOT EXISTS(
    SELECT ID_LOCALFISICO
    FROM tmp_q_map_local
    GROUP BY ID_LOCALFISICO
    HAVING COUNT(*) > 1
  )
AS 'Existen multiples homologaciones para ID_LOCALFISICO';

-- ==========================================================
-- 03. BASE ORIGEN DE QUIEBRES
-- Granularidad: FECHA + SKU + LOCAL
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_base
AS
SELECT DISTINCT
  A.day_id AS FECHA,
  L.ID_LOCALFISICO,
  L.COD_LOCALFISICO,
  L.DESC_LOCALFISICO,
  S.ID_SKU,
  S.COD_DIVISION,
  S.DESC_DIVISION,
  S.COD_DEPARTAMENTO,
  S.DESC_DEPARTAMENTO,
  S.COD_SUBDEPARTAMENTO,
  S.DESC_SUBDEPARTAMENTO,
  S.COD_CLASE,
  S.DESC_CLASE,
  S.COD_SUBCLASE,
  S.DESC_SUBCLASE,
  S.COD_SKU,
  S.DESC_SKU,
  S.DESC_MARCA,
  S.DESC_PROVEEDOR,
  A.F_UNIDADESINVENTARIODISPO
    AS UNIDADES_DISPONIBLES,
  A.VENDADIARIAMEDIA
    AS VENTA_DIARIA_MEDIA,
  A.VENDADIARIAMEDIA_MONTO
    AS VENTA_DIARIA_MEDIA_MONTO,
  A.F_PRECIO_VIGENTE
    AS PRECIO_VIGENTE,
  A.MET_ABASTECIMIENTO
    AS METODO_ABASTECIMIENTO,
  S.DESC_ESTADO
    AS ESTADO_SKU,
  CASE
    WHEN A.RUPTURAAMDISPO = 1 THEN 1
    ELSE 0
    END AS FLAG_QUIEBRE,
  CASE
    WHEN A.RUPTURAAMDISPO = 0 THEN 1
    ELSE 0
    END AS FLAG_DISPONIBLE,
  A.ABC
FROM
  `tot-bi-corp-tottusone-prd.tot_bi_planificacion_pe_vw.SVW_BTD_PE_QUIEBRE_AYM_V2`
    A
INNER JOIN tmp_q_dim_producto S
  ON A.COD_SKU = S.COD_SKU
LEFT JOIN tmp_q_dim_local L
  ON A.COD_LOCALFISICO = L.COD_LOCALFISICO
WHERE
  A.day_id = v_fecha
  AND A.TIPO_QUIEBRE = 'Quiebre Abastecimiento';

SET v_total_base = (
  SELECT COUNT(*)
  FROM tmp_q_base
);

SET v_total_quiebres = (
  SELECT COUNTIF(FLAG_QUIEBRE = 1)
  FROM tmp_q_base
);

ASSERT v_total_base > 0
AS 'La fuente origen no tiene registros para la fecha';

ASSERT
  NOT EXISTS(
    SELECT 1
    FROM tmp_q_base
    WHERE
      COD_SKU IS NULL
      OR COD_LOCALFISICO IS NULL
  )
AS 'Existen combinaciones con llaves nulas';

ASSERT
  NOT EXISTS(
    SELECT
      FECHA,
      COD_LOCALFISICO,
      COD_SKU
    FROM tmp_q_base
    GROUP BY 1, 2, 3
    HAVING COUNT(*) > 1
  )
AS 'La base origen presenta duplicidad SKU-local-fecha';

-- ==========================================================
-- 04. PARETO DE VENTA
-- Ventana movil de 90 dias anteriores a la fecha evaluada
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_pareto_venta
AS
WITH
  VENTAS_BASE AS (
    SELECT
      L.COD_LOCALFISICO,
      S.COD_SKU,
      S.COD_DIVISION,
      SUM(V.TRAN_QTY) AS UNIDADES,
      SUM(V.TRAN_NET_AMT) AS VENTA_SI
    FROM
      `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` V
    INNER JOIN tmp_q_map_producto S
      ON V.TRAN_PRODUCT_ID = S.ID_SKU
    INNER JOIN tmp_q_map_local L
      ON V.TRAN_STORE_ID = L.ID_LOCALFISICO
    WHERE
      V.TRAN_PROCESS_DTTM
        BETWEEN v_inicio_pareto
        AND v_fin_pareto
      AND L.ID_LOCALFISICO NOT IN (139)
    GROUP BY 1, 2, 3
    HAVING SUM(V.TRAN_NET_AMT) > 0
  ),
  ACUMULADOS AS (
    SELECT
      *,
      SUM(VENTA_SI)
        OVER (
          PARTITION BY
            COD_LOCALFISICO,
            COD_DIVISION
        ) AS VENTA_TOTAL_DIV_TIENDA,
      SUM(VENTA_SI)
        OVER (
          PARTITION BY
            COD_LOCALFISICO,
            COD_DIVISION
          ORDER BY
            VENTA_SI DESC,
            COD_SKU
          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS VENTA_ACUMULADA
    FROM VENTAS_BASE
  )
SELECT DISTINCT
  COD_LOCALFISICO,
  COD_SKU
FROM ACUMULADOS

-- Incluye el SKU que cruza el umbral del 80%.
WHERE
  SAFE_DIVIDE(
    VENTA_ACUMULADA - VENTA_SI,
    VENTA_TOTAL_DIV_TIENDA)
  < 0.80;

-- ==========================================================
-- 05. PARETO TRANSACCIONAL
-- Identificacion correcta de tickets
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_pareto_transaccional
AS
WITH
  TRANSACCIONES_BASE AS (
    SELECT
      L.COD_LOCALFISICO,
      S.COD_SKU,
      COUNT(
        DISTINCT
          TO_JSON_STRING(
            STRUCT(
              V.ID_DIAVENTA,
              V.ID_LOCALFISICO,
              V.ID_TERMINAL,
              V.NUM_TRANSACVENTA))) AS TRANSACCIONES
    FROM
      `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA`
        V
    INNER JOIN tmp_q_map_local L
      ON V.ID_LOCALFISICO = L.ID_LOCALFISICO
    INNER JOIN tmp_q_map_producto S
      ON V.ID_SKU = S.ID_SKU
    WHERE
      V.ID_DIAVENTA
        BETWEEN v_inicio_pareto
        AND v_fin_pareto
      AND V.ID_TIPOTRANSACVENTA IN (1, 30, 31)
      AND L.ID_LOCALFISICO NOT IN (139)
      AND V.NUM_TRANSACVENTA IS NOT NULL
      AND V.ID_TERMINAL IS NOT NULL
    GROUP BY 1, 2
  ),
  ACUMULADOS AS (
    SELECT
      *,
      SUM(TRANSACCIONES)
        OVER (
          PARTITION BY COD_LOCALFISICO
        ) AS TOTAL_INCIDENCIAS_SKU_TICKET,
      SUM(TRANSACCIONES)
        OVER (
          PARTITION BY COD_LOCALFISICO
          ORDER BY
            TRANSACCIONES DESC,
            COD_SKU
          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS TRANSACCIONES_ACUMULADAS
    FROM TRANSACCIONES_BASE
  )
SELECT
  COD_LOCALFISICO,
  COD_SKU
FROM ACUMULADOS
WHERE
  SAFE_DIVIDE(
    TRANSACCIONES_ACUMULADAS - TRANSACCIONES,
    TOTAL_INCIDENCIAS_SKU_TICKET)
  < 0.80;

-- ==========================================================
-- 06. ORDENES DE COMPRA
-- Una sola fila por SKU-local.
--
-- La fuente no tiene un snapshot historico confirmado.
-- Solo se utiliza para el ultimo cierre disponible.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_ordenes
AS
SELECT
  L.COD_LOCALFISICO,
  S.COD_SKU,
  MIN(A.ID_DIAESPERADARECEP_OC)
    AS PROX_DIA_RECEPCION,
  SUM(A.F_UNIDADESSOLICITADO)
    AS UNIDADES_SOLICITADAS
FROM
  `tot-bi-corp-tottusone-prd.tot_bi_poc_corp_dev.VW_TB_TOT_BI_PE_PLANETA_ORDENES_COMPRA`
    A
INNER JOIN tmp_q_map_producto S
  ON A.PROD_ID = S.ID_SKU
INNER JOIN tmp_q_map_local L
  ON A.LOC_ID = L.ID_LOCALFISICO
WHERE
  v_es_ultimo_cierre
  AND A.ESTADO_GENERAL_OC = 'On Order'
  AND A.F_UNIDADESSOLICITADO > 0
GROUP BY 1, 2;

-- ==========================================================
-- 07. SURTIDO
-- Se conserva el desfase D-1 de la SP original.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_surtido
AS
SELECT DISTINCT
  S.COD_SKU,
  L.COD_LOCALFISICO
FROM
  `tot-corp-comer-sbx.ic_tottus_pe.TB_TOT_BI_PE_SURTIDO` A
INNER JOIN tmp_q_map_producto S
  ON A.PROD_ID = S.ID_SKU
INNER JOIN tmp_q_map_local L
  ON A.LOC_ID = L.ID_LOCALFISICO
WHERE A.day_id = v_fecha_anterior;

SET v_surtido_disponible = (
  SELECT COUNT(*) > 0
  FROM tmp_q_surtido
);

-- ==========================================================
-- 08. DIAS DE INVENTARIO - DOH
-- Se mantienen ambas variables por compatibilidad.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_doh
AS
WITH
  DOH_BASE AS (
    SELECT
      S.COD_SKU,
      L.COD_LOCALFISICO,
      SUM(FT.F_COSTOINVENTARIODISPO)
        AS COSTO_INVENTARIO_DISPONIBLE,
      SAFE_DIVIDE(
        SUM(FT.F_COSTOVENTAU4SEMANAS),
        MAX(FT.NRODIAS_U4SEMANAS)) AS COSTO_VENTA_PROM_U4SEM,
      SAFE_DIVIDE(
        SUM(FT.F_COSTOVENTAU12MESES),
        MAX(FT.NRODIAS_U12MESES)) AS COSTO_VENTA_PROM_U12MES
    FROM
      `btot-pe-prd-dispoinformacion.tot_bi_planificacion_pe.ft_doh_pe` FT
    INNER JOIN tmp_q_map_local L
      ON FT.ID_LOCALFISICO = L.ID_LOCALFISICO
    INNER JOIN tmp_q_map_producto S
      ON FT.ID_SKU = S.ID_SKU
    WHERE FT.ID_DIAANALISIS = v_fecha_anterior
    GROUP BY 1, 2
  )
SELECT
  COD_SKU,
  COD_LOCALFISICO,
  SAFE_DIVIDE(
    COSTO_INVENTARIO_DISPONIBLE,
    COSTO_VENTA_PROM_U4SEM) AS DOH_U4SEM,
  SAFE_DIVIDE(
    COSTO_INVENTARIO_DISPONIBLE,
    COSTO_VENTA_PROM_U12MES) AS DOH_U12MES
FROM DOH_BASE;

-- ==========================================================
-- 09. INDICE DE SURTIDO
-- Solo ultimo cierre al no tener historia confirmada.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_indice_surtido
AS
SELECT
  S.COD_SKU,
  L.COD_LOCALFISICO,
  CASE
    WHEN COUNT(DISTINCT FT.INDICE_SURTIDO) = 1
      THEN MAX(FT.INDICE_SURTIDO)
    ELSE NULL
    END AS INDICE_SURTIDO
FROM
  `btot-pe-prd-dispoinformacion.trf_tot_pe_catman_prd.WRK_TOT_BI_PE_CATMAN_REPORTE_LOOKER`
    FT
INNER JOIN tmp_q_map_local L
  ON FT.LOC_ID = L.ID_LOCALFISICO
INNER JOIN tmp_q_map_producto S
  ON FT.PROD_ID = S.ID_SKU
WHERE v_es_ultimo_cierre
GROUP BY 1, 2;

-- ==========================================================
-- 10. FUENTE ORIGINAL DE MOTIVOS DE QUIEBRE
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_motivos_raw
AS
SELECT DISTINCT
  A.day_id AS FECHA_MOTIVO,
  TRIM(CAST(A.loc_id AS STRING))
    AS LLAVE_LOCAL,
  TRIM(CAST(A.prod_id AS STRING))
    AS LLAVE_PRODUCTO,
  A.INV_HOY_UND,
  A.OH_NEGATIVO,
  A.SOLICITADO_CD_FR,
  A.RECIBIDO_CD_FR,
  A.SOLICITADO_TIENDA_FR,
  A.RECIBIDO_TIENDA_FR,
  A.FR_ULT_4_SEM,
  A.UNIDADES_ON_ORDER_TRFS,
  A.EN_TRANSFERENCIA,
  A.UNIDADES_ON_ORDER,
  A.ON_ORDER_CD,
  A.ON_ORDER_DIRECTO_TIENDA,
  A.ON_ORDER_PREDIST,
  A.EN_OC,
  A.UN_INV_CONT_CD,
  A.UN_INV_DISP_CD,
  NULLIF(
    UPPER(TRIM(A.MOTIVO_QUIEBRE)),
    '') AS MOTIVO_QUIEBRE
FROM
  `tot-bi-corp-tottusone-prd.tot_bi_poc_corp_dev.svw_pe_ft_motivos_quiebre` A
WHERE A.day_id = v_fecha_anterior;

-- ==========================================================
-- 11. VALIDACION DE HOMOLOGACION DE LLAVES
--
-- Se comparan los cuatro escenarios posibles antes
-- de seleccionar la configuracion definida al inicio.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_motivos_llaves
AS
SELECT DISTINCT
  LLAVE_LOCAL,
  LLAVE_PRODUCTO
FROM tmp_q_motivos_raw;

CREATE OR REPLACE TEMP TABLE tmp_q_validacion_llaves
AS
SELECT
  COUNT(*) AS TOTAL_QUIEBRES,
  COUNTIF(M1.LLAVE_LOCAL IS NOT NULL)
    AS MATCH_COD_LOCAL_ID_SKU,
  COUNTIF(M2.LLAVE_LOCAL IS NOT NULL)
    AS MATCH_ID_LOCAL_ID_SKU,
  COUNTIF(M3.LLAVE_LOCAL IS NOT NULL)
    AS MATCH_COD_LOCAL_COD_SKU,
  COUNTIF(M4.LLAVE_LOCAL IS NOT NULL)
    AS MATCH_ID_LOCAL_COD_SKU
FROM tmp_q_base B
LEFT JOIN tmp_q_motivos_llaves M1
  ON
    TRIM(CAST(B.COD_LOCALFISICO AS STRING))
      = M1.LLAVE_LOCAL
    AND TRIM(CAST(B.ID_SKU AS STRING))
      = M1.LLAVE_PRODUCTO
LEFT JOIN tmp_q_motivos_llaves M2
  ON
    TRIM(CAST(B.ID_LOCALFISICO AS STRING))
      = M2.LLAVE_LOCAL
    AND TRIM(CAST(B.ID_SKU AS STRING))
      = M2.LLAVE_PRODUCTO
LEFT JOIN tmp_q_motivos_llaves M3
  ON
    TRIM(CAST(B.COD_LOCALFISICO AS STRING))
      = M3.LLAVE_LOCAL
    AND TRIM(CAST(B.COD_SKU AS STRING))
      = M3.LLAVE_PRODUCTO
LEFT JOIN tmp_q_motivos_llaves M4
  ON
    TRIM(CAST(B.ID_LOCALFISICO AS STRING))
      = M4.LLAVE_LOCAL
    AND TRIM(CAST(B.COD_SKU AS STRING))
      = M4.LLAVE_PRODUCTO
WHERE B.FLAG_QUIEBRE = 1;

SET v_match_elegido = (
  SELECT
    CASE
      WHEN
        v_modo_local = 'COD'
        AND v_modo_producto = 'ID'
        THEN MATCH_COD_LOCAL_ID_SKU
      WHEN
        v_modo_local = 'ID'
        AND v_modo_producto = 'ID'
        THEN MATCH_ID_LOCAL_ID_SKU
      WHEN
        v_modo_local = 'COD'
        AND v_modo_producto = 'COD'
        THEN MATCH_COD_LOCAL_COD_SKU
      WHEN
        v_modo_local = 'ID'
        AND v_modo_producto = 'COD'
        THEN MATCH_ID_LOCAL_COD_SKU
      END
  FROM tmp_q_validacion_llaves
);

SET v_mejor_match = (
  SELECT
    GREATEST(
      MATCH_COD_LOCAL_ID_SKU,
      MATCH_ID_LOCAL_ID_SKU,
      MATCH_COD_LOCAL_COD_SKU,
      MATCH_ID_LOCAL_COD_SKU)
  FROM tmp_q_validacion_llaves
);

-- Resultado de auditoria de homologacion.

SELECT
  v_fecha AS FECHA_EVALUACION,
  v_fecha_anterior AS FECHA_MOTIVOS,
  v_modo_local AS MODO_LOCAL,
  v_modo_producto AS MODO_PRODUCTO,
  *,
  ROUND(
    SAFE_DIVIDE(
      v_match_elegido,
      TOTAL_QUIEBRES)
      * 100,
    4) AS PCT_MATCH_CONFIGURADO
FROM tmp_q_validacion_llaves;

ASSERT v_match_elegido >= v_mejor_match
AS 'La homologacion configurada tiene menor cobertura que otro escenario';

ASSERT (
  v_total_quiebres = 0
  OR SAFE_DIVIDE(v_match_elegido, v_total_quiebres) >= v_min_cobertura)
  AS 'Cobertura insuficiente en la fuente de motivos. No se reemplazara la particion';

-- ==========================================================
-- 12. MOTIVOS DE QUIEBRE HOMOLOGADOS
-- Correccion principal de la SP.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_motivos
AS
SELECT DISTINCT
  B.COD_LOCALFISICO,
  B.COD_SKU,
  M.*
    EXCEPT (
      FECHA_MOTIVO,
      LLAVE_LOCAL,
      LLAVE_PRODUCTO)
FROM tmp_q_base B
INNER JOIN tmp_q_motivos_raw M
  ON
    M.LLAVE_LOCAL
      = CASE
        WHEN v_modo_local = 'ID'
          THEN TRIM(CAST(B.ID_LOCALFISICO AS STRING))
        ELSE TRIM(CAST(B.COD_LOCALFISICO AS STRING))
        END
    AND M.LLAVE_PRODUCTO
      = CASE
        WHEN v_modo_producto = 'ID'
          THEN TRIM(CAST(B.ID_SKU AS STRING))
        ELSE TRIM(CAST(B.COD_SKU AS STRING))
        END;

ASSERT
  NOT EXISTS(
    SELECT
      COD_LOCALFISICO,
      COD_SKU
    FROM tmp_q_motivos
    GROUP BY 1, 2
    HAVING COUNT(*) > 1
  )
AS 'La fuente de motivos contiene multiples registros diferentes por SKU-local';

SET v_cobertura_motivo = (
  SELECT
    SAFE_DIVIDE(
      COUNTIF(M.MOTIVO_QUIEBRE IS NOT NULL),
      COUNT(*))
  FROM tmp_q_base B
  LEFT JOIN tmp_q_motivos M
    ON
      B.COD_LOCALFISICO = M.COD_LOCALFISICO
      AND B.COD_SKU = M.COD_SKU
  WHERE B.FLAG_QUIEBRE = 1
);

-- ==========================================================
-- 13. CATALOGO PLANNER
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_planner
AS
SELECT DISTINCT
  COD_LOCALFISICO,
  JEFE_ABASTECIMIENTO,
  BANDERA,
  CLUSTER,
  GERENTE_ZONAL,
  REGION
FROM
  `tot-corp-comer-sbx.ic_dataentry.de_catalogo_planner`;

-- ==========================================================
-- 14. CONSOLIDACION FINAL
-- Se mantiene la estructura de la tabla original.
-- ==========================================================

CREATE OR REPLACE TEMP TABLE tmp_q_resultado
AS
SELECT

  -- Identificacion
  B.FECHA,
  B.COD_LOCALFISICO,
  B.DESC_LOCALFISICO,

  -- Jerarquia comercial
  B.COD_DIVISION,
  B.DESC_DIVISION,
  B.COD_DEPARTAMENTO,
  B.DESC_DEPARTAMENTO,
  B.COD_SUBDEPARTAMENTO,
  B.DESC_SUBDEPARTAMENTO,
  B.COD_CLASE,
  B.DESC_CLASE,
  B.COD_SUBCLASE,
  B.DESC_SUBCLASE,

  -- Producto
  B.COD_SKU,
  B.DESC_SKU,
  B.DESC_MARCA,
  B.DESC_PROVEEDOR,

  -- Variables comerciales
  B.UNIDADES_DISPONIBLES,
  B.VENTA_DIARIA_MEDIA,
  B.VENTA_DIARIA_MEDIA_MONTO,
  B.PRECIO_VIGENTE,
  B.METODO_ABASTECIMIENTO,
  B.ESTADO_SKU,

  -- Indicadores de disponibilidad
  B.FLAG_QUIEBRE,
  B.FLAG_DISPONIBLE,

  -- Ordenes de compra
  O.UNIDADES_SOLICITADAS,
  O.PROX_DIA_RECEPCION,

  -- No se utiliza la fecha esperada como recepcion real.
  -- Pendiente de identificar el campo de recepcion efectiva.
  CAST(NULL AS INT64)
    AS DIAS_SIN_RECEPCION,

  -- Dias de inventario
  D.DOH_U12MES,
  D.DOH_U4SEM,

  -- Venta perdida estimada
  CASE
    WHEN B.FLAG_QUIEBRE = 1
      THEN
        CASE
          WHEN
            B.VENTA_DIARIA_MEDIA IS NULL
            OR B.UNIDADES_DISPONIBLES IS NULL
            OR B.PRECIO_VIGENTE IS NULL
            OR B.PRECIO_VIGENTE < 0
            THEN NULL
          ELSE
            GREATEST(
              B.VENTA_DIARIA_MEDIA - GREATEST(
                B.UNIDADES_DISPONIBLES, 0),
              0)
            * B.PRECIO_VIGENTE
          END
    WHEN B.FLAG_DISPONIBLE = 1
      THEN 0
    ELSE NULL
    END AS VENTA_PERDIDA,

  -- Surtido
  CASE
    WHEN NOT v_surtido_disponible THEN NULL
    WHEN S.COD_SKU IS NOT NULL THEN 1
    ELSE 0
    END AS FLAG_SURTIDO,

  -- Pareto comercial
  IF(
    PV.COD_SKU IS NOT NULL,
    'SI',
    'NO') AS PARETO_VENTA,
  IF(
    PT.COD_SKU IS NOT NULL,
    'SI',
    'NO') AS PARETO_TRANSACCIONAL,

  -- Organizacion
  PL.JEFE_ABASTECIMIENTO,
  PL.BANDERA,
  PL.CLUSTER,
  PL.GERENTE_ZONAL,
  PL.REGION,

  -- Indice de surtido
  ISU.INDICE_SURTIDO,

  -- Variables logisticas
  MQ.INV_HOY_UND,
  MQ.OH_NEGATIVO,
  MQ.SOLICITADO_CD_FR,
  MQ.RECIBIDO_CD_FR,
  MQ.SOLICITADO_TIENDA_FR,
  MQ.RECIBIDO_TIENDA_FR,
  MQ.FR_ULT_4_SEM,
  MQ.UNIDADES_ON_ORDER_TRFS,
  MQ.EN_TRANSFERENCIA,
  MQ.UNIDADES_ON_ORDER,
  MQ.ON_ORDER_CD,
  MQ.ON_ORDER_DIRECTO_TIENDA,
  MQ.ON_ORDER_PREDIST,
  MQ.EN_OC,
  MQ.UN_INV_CONT_CD,
  MQ.UN_INV_DISP_CD,
  MQ.MOTIVO_QUIEBRE,

  -- Segmentacion logistica
  B.ABC
FROM tmp_q_base B
LEFT JOIN tmp_q_ordenes O
  ON
    B.COD_LOCALFISICO = O.COD_LOCALFISICO
    AND B.COD_SKU = O.COD_SKU
LEFT JOIN tmp_q_surtido S
  ON
    B.COD_LOCALFISICO = S.COD_LOCALFISICO
    AND B.COD_SKU = S.COD_SKU
LEFT JOIN tmp_q_pareto_venta PV
  ON
    B.COD_LOCALFISICO = PV.COD_LOCALFISICO
    AND B.COD_SKU = PV.COD_SKU
LEFT JOIN tmp_q_pareto_transaccional PT
  ON
    B.COD_LOCALFISICO = PT.COD_LOCALFISICO
    AND B.COD_SKU = PT.COD_SKU
LEFT JOIN tmp_q_doh D
  ON
    B.COD_LOCALFISICO = D.COD_LOCALFISICO
    AND B.COD_SKU = D.COD_SKU
LEFT JOIN tmp_q_indice_surtido ISU
  ON
    B.COD_LOCALFISICO = ISU.COD_LOCALFISICO
    AND B.COD_SKU = ISU.COD_SKU
LEFT JOIN tmp_q_planner PL
  ON B.COD_LOCALFISICO = PL.COD_LOCALFISICO
LEFT JOIN tmp_q_motivos MQ
  ON
    B.COD_LOCALFISICO = MQ.COD_LOCALFISICO
    AND B.COD_SKU = MQ.COD_SKU;

-- ==========================================================
-- 15. CONTROLES DE CALIDAD ANTES DE LA ESCRITURA
-- ==========================================================

ASSERT (
  SELECT COUNT(*)
  FROM tmp_q_resultado
)
  = v_total_base
      AS 'El consolidado modifico la cantidad original de combinaciones';

ASSERT (
  SELECT COUNTIF(FLAG_QUIEBRE = 1)
  FROM tmp_q_resultado
)
  = v_total_quiebres
      AS 'El consolidado modifico la cantidad original de quiebres';

ASSERT
  NOT EXISTS(
    SELECT
      FECHA,
      COD_LOCALFISICO,
      COD_SKU
    FROM tmp_q_resultado
    GROUP BY 1, 2, 3
    HAVING COUNT(*) > 1
  )
AS 'El resultado final presenta duplicidad SKU-local-fecha';

ASSERT
  NOT EXISTS(
    SELECT 1
    FROM tmp_q_resultado
    WHERE VENTA_PERDIDA < 0
  )
AS 'El resultado contiene venta perdida negativa';

ASSERT
  NOT EXISTS(
    SELECT 1
    FROM tmp_q_resultado
    WHERE
      FLAG_QUIEBRE = 1
      AND FLAG_DISPONIBLE = 1
  )
AS 'Existen estados de disponibilidad contradictorios';

-- ==========================================================
-- 16. ESCRITURA TRANSACCIONAL
--
-- La particion original solo se elimina despues de
-- superar todos los controles de calidad.
-- ==========================================================

BEGIN TRANSACTION;

DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_maestra_quiebres`
WHERE FECHA = v_fecha;

INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_base_maestra_quiebres`
  (
    FECHA,
    COD_LOCALFISICO,
    DESC_LOCALFISICO,
    COD_DIVISION,
    DESC_DIVISION,
    COD_DEPARTAMENTO,
    DESC_DEPARTAMENTO,
    COD_SUBDEPARTAMENTO,
    DESC_SUBDEPARTAMENTO,
    COD_CLASE,
    DESC_CLASE,
    COD_SUBCLASE,
    DESC_SUBCLASE,
    COD_SKU,
    DESC_SKU,
    DESC_MARCA,
    DESC_PROVEEDOR,
    UNIDADES_DISPONIBLES,
    VENTA_DIARIA_MEDIA,
    VENTA_DIARIA_MEDIA_MONTO,
    PRECIO_VIGENTE,
    METODO_ABASTECIMIENTO,
    ESTADO_SKU,
    FLAG_QUIEBRE,
    FLAG_DISPONIBLE,
    UNIDADES_SOLICITADAS,
    PROX_DIA_RECEPCION,
    DIAS_SIN_RECEPCION,
    DOH_U12MES,
    DOH_U4SEM,
    VENTA_PERDIDA,
    FLAG_SURTIDO,
    PARETO_VENTA,
    PARETO_TRANSACCIONAL,
    JEFE_ABASTECIMIENTO,
    BANDERA,
    CLUSTER,
    GERENTE_ZONAL,
    REGION,
    INDICE_SURTIDO,
    INV_HOY_UND,
    OH_NEGATIVO,
    SOLICITADO_CD_FR,
    RECIBIDO_CD_FR,
    SOLICITADO_TIENDA_FR,
    RECIBIDO_TIENDA_FR,
    FR_ULT_4_SEM,
    UNIDADES_ON_ORDER_TRFS,
    EN_TRANSFERENCIA,
    UNIDADES_ON_ORDER,
    ON_ORDER_CD,
    ON_ORDER_DIRECTO_TIENDA,
    ON_ORDER_PREDIST,
    EN_OC,
    UN_INV_CONT_CD,
    UN_INV_DISP_CD,
    MOTIVO_QUIEBRE,
    ABC)
SELECT
  *
FROM tmp_q_resultado;

COMMIT TRANSACTION;

-- ==========================================================
-- 17. REPORTE DE CONTROL DEL PROCESAMIENTO
-- ==========================================================

SELECT
  v_fecha AS FECHA_PROCESADA,
  v_fecha_anterior AS FECHA_FUENTE_LOGISTICA,
  v_inicio_pareto AS INICIO_PARETO,
  v_fin_pareto AS FIN_PARETO,
  'PROCESAMIENTO EXITOSO' AS ESTADO_PROCESO,
  COUNT(*) AS TOTAL_COMBINACIONES,
  COUNT(DISTINCT COD_SKU)
    AS TOTAL_SKUS,
  COUNT(DISTINCT COD_LOCALFISICO)
    AS TOTAL_LOCALES,
  COUNTIF(FLAG_QUIEBRE = 1)
    AS TOTAL_QUIEBRES,
  COUNTIF(FLAG_DISPONIBLE = 1)
    AS TOTAL_DISPONIBLES,
  COUNTIF(
    FLAG_QUIEBRE = 0
    AND FLAG_DISPONIBLE = 0) AS TOTAL_ESTADOS_INDETERMINADOS,
  COUNTIF(
    FLAG_QUIEBRE = 1
    AND MOTIVO_QUIEBRE IS NOT NULL) AS QUIEBRES_CON_MOTIVO,
  COUNTIF(
    FLAG_QUIEBRE = 1
    AND UN_INV_DISP_CD IS NOT NULL) AS QUIEBRES_CON_INFO_CD,
  COUNTIF(
    FLAG_QUIEBRE = 1
    AND FR_ULT_4_SEM IS NOT NULL) AS QUIEBRES_CON_INFO_FR,
  COUNTIF(
    FLAG_QUIEBRE = 1
    AND UNIDADES_ON_ORDER IS NOT NULL) AS QUIEBRES_CON_INFO_ON_ORDER,
  ROUND(
    SAFE_DIVIDE(
      COUNTIF(FLAG_QUIEBRE = 1),
      COUNTIF(
        FLAG_QUIEBRE = 1
        OR FLAG_DISPONIBLE = 1))
      * 100,
    4) AS PCT_QUIEBRE,
  ROUND(
    SAFE_DIVIDE(
      v_match_elegido,
      v_total_quiebres)
      * 100,
    4) AS PCT_MATCH_LOGISTICO,
  ROUND(
    v_cobertura_motivo * 100,
    4) AS PCT_COBERTURA_MOTIVO,
  ROUND(
    SUM(VENTA_PERDIDA),
    2) AS VENTA_PERDIDA_ESTIMADA
FROM tmp_q_resultado;

END