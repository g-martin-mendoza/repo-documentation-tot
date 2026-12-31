BEGIN

-- =============================================================================
-- METADATA Y CONTROL DE VERSIONES
-- =============================================================================
-- Objeto        : sp_scorecard_mp
-- Dataset       : marca_propia
-- Capa          : Datamart Semántico Comercial (Scorecard Marca Propia)
-- Granularidad  : TIPO_FECHA, PERIODO, TIPO_GRANO, ENTIDAD, NIVEL, ELEMENTO, TIPO_MARCA
--
-- HISTORIAL DE CAMBIOS:
-- Versión | Fecha      | Autor             | Descripción
-- --------+------------+-------------------+-------------------------------------------------------------
-- v1.0.0  | 2026-10-09 | Equipo Comercial  | Creación inicial del SP de refresh de scorecard MP.
-- v1.1.0  | 2026-10-20 | Data Engineering  | FIX de ES_ULTIMO_PERIODO duplicado mediante UPDATE global.
-- v1.2.0  | 2026-10-21 | Data Engineering  | Se incorpora DDL explícito con PARTITION BY y CLUSTER BY.
-- v1.3.0  | 2026-10-22 | Data Engineering  | Alineación a estructura depurada de vw_sem_scorecard_mp.
-- v2.4.0  | 2026-10-29 | Data & BI         | 1. Homologación de TMP_PERIODOS_AFECTADOS con regla de ANIO
--                                          |    a Mes Cerrado (FECHA = LAST_DAY(FECHA)) desde calendario
--                                          |    oficial para no alterar ANIO en corridas diarias intra-mes.
--                                          | 2. Casteo explícito de tipos (FLOAT64/NUMERIC/INT64) e INSERT
--                                          |    nominal seguro.
--                                          | 3. Mapeo de ELEMENTO = 'Total' cuando NIVEL = 'Todo' (conservando
--                                          |    'FOOD' en ELEMENTO_CODIGO).
-- =============================================================================

-- =============================================================================
-- 1. VALIDACIÓN DE PARÁMETROS Y ESTRUCTURA DE TABLA
-- =============================================================================
ASSERT P_FECHA_INI IS NOT NULL AS 'P_FECHA_INI no puede ser NULL';
ASSERT P_FECHA_FIN IS NOT NULL AS 'P_FECHA_FIN no puede ser NULL';
ASSERT P_FECHA_INI <= P_FECHA_FIN AS 'P_FECHA_INI no puede ser mayor que P_FECHA_FIN';

CREATE TABLE IF NOT EXISTS `tot-corp-comer-sbx.marca_propia.tb_scorecard_mp`(
  -- TEMPORAL
  TIPO_FECHA STRING NOT NULL
    OPTIONS (description = 'Tipo de calendario utilizado para el análisis temporal: DIA, SEMANA, MES_COMERCIAL, MES_GREGORIANO y ANIO.'),
  PERIODO STRING NOT NULL
    OPTIONS (description = 'Identificador del período analítico según TIPO_FECHA.'),

  -- UNIVERSO / JERARQUÍA
  TIPO_GRANO STRING
    OPTIONS (description = 'Nivel de agrupación organizacional (GLOBAL, BANDERA, LOCAL).'),
  ENTIDAD STRING
    OPTIONS (description = 'Entidad comercial evaluada (Total General, Bandera o COD_LOCALFISICO - DESC_LOCALFISICO).'),
  NIVEL STRING NOT NULL
    OPTIONS (description = 'Nivel de la jerarquía comercial: Todo, DIVISION, DEPARTAMENTO, SUBDEPARTAMENTO, CLASE o SUBCLASE.'),
  COD_DIVISION STRING
    OPTIONS (description = 'Código de división comercial (J01, J02, J05).'),
  DESC_DIVISION STRING
    OPTIONS (description = 'Descripción de la división comercial.'),
  COD_DEPARTAMENTO STRING
    OPTIONS (description = 'Código de departamento comercial.'),
  DESC_DEPARTAMENTO STRING
    OPTIONS (description = 'Descripción del departamento comercial.'),
  COD_SUBDEPARTAMENTO STRING
    OPTIONS (description = 'Código de subdepartamento comercial.'),
  DESC_SUBDEPARTAMENTO STRING
    OPTIONS (description = 'Descripción del subdepartamento comercial.'),
  COD_CLASE STRING
    OPTIONS (description = 'Código de clase comercial.'),
  DESC_CLASE STRING
    OPTIONS (description = 'Descripción de la clase comercial.'),
  COD_SUBCLASE STRING
    OPTIONS (description = 'Código de subclase comercial.'),
  DESC_SUBCLASE STRING
    OPTIONS (description = 'Descripción de la subclase comercial.'),

  -- NIVEL DEL SCORECARD Y MARCA
  COD_NIVEL STRING
    OPTIONS (description = 'Código del elemento correspondiente al NIVEL evaluado.'),
  DESCRIPCION_NIVEL STRING
    OPTIONS (description = 'Descripción del elemento correspondiente al NIVEL evaluado.'),
  TIPO_MARCA STRING
    OPTIONS (description = 'Identificador de tipo de marca para el Scorecard: MP (Marca Propia) o MF (Marca Fabricante).'),

  -- VENTAS
  VENTA_SI FLOAT64
    OPTIONS (description = 'Venta neta sin IGV del período actual.'),
  VENTA_SI_AP FLOAT64
    OPTIONS (description = 'Venta neta sin IGV del período comparable de Año Pasado (AP).'),
  UNIDADES FLOAT64
    OPTIONS (description = 'Unidades vendidas en el período actual.'),
  UNIDADES_AP FLOAT64
    OPTIONS (description = 'Unidades vendidas en el período comparable de Año Pasado (AP).'),

  -- COSTOS / GPE
  COSTO FLOAT64
    OPTIONS (description = 'Costo de venta comercial del período actual.'),
  COSTO_AP FLOAT64
    OPTIONS (description = 'Costo de venta comercial del período comparable de Año Pasado (AP).'),
  GPE FLOAT64
    OPTIONS (description = 'Gross Profit de Entrada (VENTA_SI - COSTO) del período actual.'),
  GPE_AP FLOAT64
    OPTIONS (description = 'Gross Profit de Entrada del período comparable de Año Pasado (AP).'),

  -- APORTES COMERCIALES
  TOTAL_APORTES_COMERCIAL NUMERIC
    OPTIONS (description = 'Monto total de aportes comerciales (Rebates) del período actual.'),
  TOTAL_APORTES_COMERCIAL_AP NUMERIC
    OPTIONS (description = 'Monto total de aportes comerciales (Rebates) del período comparable de Año Pasado (AP).'),

  -- GP (GPE + MERMA_CONOCIDA + REVAL + TOTAL_APORTES_COMERCIAL)
  GP FLOAT64
    OPTIONS (description = 'Gross Profit Total (GPE + MERMA_CONOCIDA + REVAL + TOTAL_APORTES_COMERCIAL) del período actual.'),
  GP_AP FLOAT64
    OPTIONS (description = 'Gross Profit Total (GPE_AP + MERMA_CONOCIDA_AP + REVAL_AP + TOTAL_APORTES_COMERCIAL_AP) del período AP.'),

  -- CLIENTES
  CLIENTES INT64
    OPTIONS (description = 'Cantidad de clientes distintos en el período actual.'),
  CLIENTES_AP INT64
    OPTIONS (description = 'Cantidad de clientes distintos en el período comparable de Año Pasado (AP).'),
  CLIENTES_ID INT64
    OPTIONS (description = 'Cantidad de clientes identificables en la maestra oficial en el período actual.'),
  CLIENTES_ID_AP INT64
    OPTIONS (description = 'Cantidad de clientes identificables en la maestra oficial en el período AP.'),

  -- TRANSACCIONES
  TRANSACCIONES INT64
    OPTIONS (description = 'Cantidad total de transacciones comerciales distintas en el período actual.'),
  TRANSACCIONES_AP INT64
    OPTIONS (description = 'Cantidad total de transacciones comerciales distintas en el período AP.'),
  TRANSACCIONES_ID INT64
    OPTIONS (description = 'Cantidad de transacciones asociadas a clientes identificables en el período actual.'),
  TRANSACCIONES_ID_AP INT64
    OPTIONS (description = 'Cantidad de transacciones asociadas a clientes identificables en el período AP.'),

  -- CMR Y DÉBITO BF
  VENTA_CMR FLOAT64
    OPTIONS (description = 'Venta pagada con tarjeta CMR en el período actual.'),
  VENTA_CMR_AP FLOAT64
    OPTIONS (description = 'Venta pagada con tarjeta CMR en el período AP.'),
  VENTA_DEBITOBF FLOAT64
    OPTIONS (description = 'Venta pagada con Débito Banco Falabella en el período actual.'),
  VENTA_DEBITOBF_AP FLOAT64
    OPTIONS (description = 'Venta pagada con Débito Banco Falabella en el período AP.'),

  -- INVENTARIO (OH Y DOH BASE)
  OH FLOAT64
    OPTIONS (description = 'Costo de inventario disponible (On Hand) al último snapshot del período actual.'),
  OH_AP FLOAT64
    OPTIONS (description = 'Costo de inventario disponible (On Hand) al último snapshot del período AP.'),
  COSTO_VENTA_PROMEDIO_U12M FLOAT64
    OPTIONS (description = 'Costo de venta promedio diario de los últimos 12 meses (base para DOH actual).'),
  COSTO_VENTA_PROMEDIO_U12M_AP FLOAT64
    OPTIONS (description = 'Costo de venta promedio diario de los últimos 12 meses (base para DOH AP).'),

  -- FILL RATE (BASE UNIDADES)
  UNIDADES_RECIBIDAS FLOAT64
    OPTIONS (description = 'Unidades recibidas acumuladas en el período actual.'),
  UNIDADES_SOLICITADAS FLOAT64
    OPTIONS (description = 'Unidades solicitadas acumuladas en el período actual.'),
  UNIDADES_RECIBIDAS_AP FLOAT64
    OPTIONS (description = 'Unidades recibidas acumuladas en el período comparable de Año Pasado (AP).'),
  UNIDADES_SOLICITADAS_AP FLOAT64
    OPTIONS (description = 'Unidades solicitadas acumuladas en el período comparable de Año Pasado (AP).'),

  -- MERMA / REVAL
  MERMA_CONOCIDA FLOAT64
    OPTIONS (description = 'Valor de merma conocida acumulada en el período actual.'),
  MERMA_CONOCIDA_AP FLOAT64
    OPTIONS (description = 'Valor de merma conocida acumulada en el período AP.'),
  MERMA_DESCONOCIDA FLOAT64
    OPTIONS (description = 'Valor de merma desconocida acumulada en el período actual.'),
  MERMA_DESCONOCIDA_AP FLOAT64
    OPTIONS (description = 'Valor de merma desconocida acumulada en el período AP.'),
  REVAL FLOAT64
    OPTIONS (description = 'Valor de revalorización acumulada en el período actual.'),
  REVAL_AP FLOAT64
    OPTIONS (description = 'Valor de revalorización acumulada en el período AP.'),

  -- QUIEBRES
  QUIEBRES INT64
    OPTIONS (description = 'Cantidad de eventos de quiebre acumulados en el período actual.'),
  QUIEBRES_AP INT64
    OPTIONS (description = 'Cantidad de eventos de quiebre acumulados en el período AP.'),
  VENTA_PERDIDA FLOAT64
    OPTIONS (description = 'Monto de venta perdida acumulada por quiebres en el período actual.'),
  VENTA_PERDIDA_AP FLOAT64
    OPTIONS (description = 'Monto de venta perdida acumulada por quiebres en el período AP.'),
  SKU_LOCAL_EVALUADOS INT64
    OPTIONS (description = 'Combinaciones SKU-Local evaluadas para quiebre en el período actual.'),
  SKU_LOCAL_CON_QUIEBRE INT64
    OPTIONS (description = 'Combinaciones SKU-Local con quiebre en el período actual.'),
  SKU_CON_QUIEBRE INT64
    OPTIONS (description = 'Cantidad de SKUs únicos con quiebre en el período actual.'),
  QUIEBRE_PORC FLOAT64
    OPTIONS (description = 'Porcentaje de quiebre del período actual.'),
  SKU_LOCAL_EVALUADOS_AP INT64
    OPTIONS (description = 'Combinaciones SKU-Local evaluadas para quiebre en el período AP.'),
  SKU_LOCAL_CON_QUIEBRE_AP INT64
    OPTIONS (description = 'Combinaciones SKU-Local con quiebre en el período AP.'),
  SKU_CON_QUIEBRE_AP INT64
    OPTIONS (description = 'Cantidad de SKUs únicos con quiebre en el período AP.'),
  QUIEBRE_PORC_AP FLOAT64
    OPTIONS (description = 'Porcentaje de quiebre del período AP.'),

  -- ATRIBUTOS DE CONTROL Y PARTICIÓN
  ES_ULTIMO_PERIODO INT64 NOT NULL
    OPTIONS (description = 'Flag (1/0) que identifica el período más reciente cargado en la tabla para cada TIPO_FECHA.'),
  ELEMENTO_CODIGO STRING
    OPTIONS (description = 'Código original del elemento comercial antes de concatenar su descripción.'),
  ELEMENTO STRING
    OPTIONS (description = 'Etiqueta compuesta del elemento jerárquico (CODIGO - DESCRIPCION).'),
  FECHA_PARTICION DATE NOT NULL
    OPTIONS (description = 'Fecha de inicio del período analítico utilizada para el particionamiento físico de la tabla.')
)
PARTITION BY FECHA_PARTICION
CLUSTER BY
  TIPO_FECHA,
  TIPO_GRANO,
  NIVEL,
  TIPO_MARCA
OPTIONS (
  description = 'Tabla física del Scorecard de Marca Propia (MP) y Marca Fabricante (MF). Contiene métricas base para Looker Studio. Particionada por FECHA_PARTICION y clusterizada por TIPO_FECHA, TIPO_GRANO, NIVEL y TIPO_MARCA.'
);

-- ===========================================================================
-- 2. CALENDARIO Y PERÍODOS AFECTADOS (HOMOLOGADO CON LAS 5 FACTS + REGLA ANIO)
-- ===========================================================================
CREATE OR REPLACE TEMP TABLE TMP_CALENDARIO_INPUT AS
SELECT DISTINCT
  ID_DIAANALISIS AS FECHA,
  ID_SEMANACANALISIS,
  ID_MESGANALISIS,
  ID_MESCANALISIS,
  ID_ANOCANALISIS
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
WHERE ID_DIAANALISIS BETWEEN P_FECHA_INI AND P_FECHA_FIN;

CREATE OR REPLACE TEMP TABLE TMP_PERIODOS_AFECTADOS AS
-- DIA
SELECT
  'DIA' AS TIPO_FECHA,
  FORMAT_DATE('%Y-%m-%d', FECHA) AS PERIODO,
  FECHA AS FECHA_PARTICION
FROM TMP_CALENDARIO_INPUT
UNION ALL
-- SEMANA
SELECT
  'SEMANA' AS TIPO_FECHA,
  CAST(C.ID_SEMANACANALISIS AS STRING) AS PERIODO,
  MIN(D.ID_DIAANALISIS) AS FECHA_PARTICION
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` D
INNER JOIN (SELECT DISTINCT ID_SEMANACANALISIS FROM TMP_CALENDARIO_INPUT) C
  ON D.ID_SEMANACANALISIS = C.ID_SEMANACANALISIS
WHERE D.ID_DIAANALISIS <= P_FECHA_FIN
GROUP BY 1, 2
UNION ALL
-- MES_COMERCIAL
SELECT
  'MES_COMERCIAL' AS TIPO_FECHA,
  CAST(C.ID_MESCANALISIS AS STRING) AS PERIODO,
  MIN(D.ID_DIAANALISIS) AS FECHA_PARTICION
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` D
INNER JOIN (SELECT DISTINCT ID_MESCANALISIS FROM TMP_CALENDARIO_INPUT) C
  ON D.ID_MESCANALISIS = C.ID_MESCANALISIS
WHERE D.ID_DIAANALISIS <= P_FECHA_FIN
GROUP BY 1, 2
UNION ALL
-- MES_GREGORIANO
SELECT
  'MES_GREGORIANO' AS TIPO_FECHA,
  CAST(C.ID_MESGANALISIS AS STRING) AS PERIODO,
  MIN(D.ID_DIAANALISIS) AS FECHA_PARTICION
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` D
INNER JOIN (SELECT DISTINCT ID_MESGANALISIS FROM TMP_CALENDARIO_INPUT) C
  ON D.ID_MESGANALISIS = C.ID_MESGANALISIS
WHERE D.ID_DIAANALISIS <= P_FECHA_FIN
GROUP BY 1, 2
UNION ALL
-- ANIO (Solo se activa si el rango procesado incluye al menos un cierre de mes: LAST_DAY)
SELECT
  'ANIO' AS TIPO_FECHA,
  CAST(C.ID_ANOCANALISIS AS STRING) AS PERIODO,
  MIN(D.ID_DIAANALISIS) AS FECHA_PARTICION
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` D
INNER JOIN (
  SELECT ID_ANOCANALISIS, MAX(FECHA) AS FECHA_CORTE_MES_CERRADO
  FROM TMP_CALENDARIO_INPUT
  WHERE FECHA = LAST_DAY(FECHA)
  GROUP BY ID_ANOCANALISIS
) C
  ON D.ID_ANOCANALISIS = C.ID_ANOCANALISIS
WHERE D.ID_DIAANALISIS <= C.FECHA_CORTE_MES_CERRADO
GROUP BY 1, 2;

-- ===========================================================================
-- 3. PREPARACIÓN DEL BATCH CON CASTEO EXPLÍCITO SEGURO
-- ===========================================================================
CREATE OR REPLACE TEMP TABLE TMP_SCORECARD_MP AS
SELECT
  C.TIPO_FECHA,
  C.PERIODO,
  C.TIPO_GRANO,
  C.ENTIDAD,
  C.NIVEL,
  C.COD_DIVISION,
  C.DESC_DIVISION,
  C.COD_DEPARTAMENTO,
  C.DESC_DEPARTAMENTO,
  C.COD_SUBDEPARTAMENTO,
  C.DESC_SUBDEPARTAMENTO,
  C.COD_CLASE,
  C.DESC_CLASE,
  C.COD_SUBCLASE,
  C.DESC_SUBCLASE,
  C.COD_NIVEL,
  C.DESCRIPCION_NIVEL,
  C.TIPO_MARCA,

  -- Ventas y Costos
  CAST(C.VENTA_SI AS FLOAT64)    AS VENTA_SI,
  CAST(C.VENTA_SI_AP AS FLOAT64) AS VENTA_SI_AP,
  CAST(C.UNIDADES AS FLOAT64)    AS UNIDADES,
  CAST(C.UNIDADES_AP AS FLOAT64) AS UNIDADES_AP,
  CAST(C.COSTO AS FLOAT64)       AS COSTO,
  CAST(C.COSTO_AP AS FLOAT64)    AS COSTO_AP,
  CAST(C.GPE AS FLOAT64)         AS GPE,
  CAST(C.GPE_AP AS FLOAT64)      AS GPE_AP,

  -- Aportes y GP
  CAST(C.TOTAL_APORTES_COMERCIAL AS NUMERIC)    AS TOTAL_APORTES_COMERCIAL,
  CAST(C.TOTAL_APORTES_COMERCIAL_AP AS NUMERIC) AS TOTAL_APORTES_COMERCIAL_AP,
  CAST(C.GP AS FLOAT64)                         AS GP,
  CAST(C.GP_AP AS FLOAT64)                      AS GP_AP,

  -- Clientes y Transacciones
  CAST(C.CLIENTES AS INT64)            AS CLIENTES,
  CAST(C.CLIENTES_AP AS INT64)         AS CLIENTES_AP,
  CAST(C.CLIENTES_ID AS INT64)         AS CLIENTES_ID,
  CAST(C.CLIENTES_ID_AP AS INT64)      AS CLIENTES_ID_AP,
  CAST(C.TRANSACCIONES AS INT64)       AS TRANSACCIONES,
  CAST(C.TRANSACCIONES_AP AS INT64)    AS TRANSACCIONES_AP,
  CAST(C.TRANSACCIONES_ID AS INT64)    AS TRANSACCIONES_ID,
  CAST(C.TRANSACCIONES_ID_AP AS INT64) AS TRANSACCIONES_ID_AP,

  -- Medios de Pago
  CAST(C.VENTA_CMR AS FLOAT64)         AS VENTA_CMR,
  CAST(C.VENTA_CMR_AP AS FLOAT64)      AS VENTA_CMR_AP,
  CAST(C.VENTA_DEBITOBF AS FLOAT64)    AS VENTA_DEBITOBF,
  CAST(C.VENTA_DEBITOBF_AP AS FLOAT64) AS VENTA_DEBITOBF_AP,

  -- Inventario y Abastecimiento
  CAST(C.OH AS FLOAT64)                           AS OH,
  CAST(C.OH_AP AS FLOAT64)                        AS OH_AP,
  CAST(C.COSTO_VENTA_PROMEDIO_U12M AS FLOAT64)    AS COSTO_VENTA_PROMEDIO_U12M,
  CAST(C.COSTO_VENTA_PROMEDIO_U12M_AP AS FLOAT64) AS COSTO_VENTA_PROMEDIO_U12M_AP,
  CAST(C.UNIDADES_RECIBIDAS AS FLOAT64)           AS UNIDADES_RECIBIDAS,
  CAST(C.UNIDADES_SOLICITADAS AS FLOAT64)         AS UNIDADES_SOLICITADAS,
  CAST(C.UNIDADES_RECIBIDAS_AP AS FLOAT64)        AS UNIDADES_RECIBIDAS_AP,
  CAST(C.UNIDADES_SOLICITADAS_AP AS FLOAT64)      AS UNIDADES_SOLICITADAS_AP,

  -- Merma y Reval
  CAST(C.MERMA_CONOCIDA AS FLOAT64)       AS MERMA_CONOCIDA,
  CAST(C.MERMA_CONOCIDA_AP AS FLOAT64)    AS MERMA_CONOCIDA_AP,
  CAST(C.MERMA_DESCONOCIDA AS FLOAT64)    AS MERMA_DESCONOCIDA,
  CAST(C.MERMA_DESCONOCIDA_AP AS FLOAT64) AS MERMA_DESCONOCIDA_AP,
  CAST(C.REVAL AS FLOAT64)                AS REVAL,
  CAST(C.REVAL_AP AS FLOAT64)             AS REVAL_AP,

  -- Quiebres
  CAST(C.QUIEBRES AS INT64)                   AS QUIEBRES,
  CAST(C.QUIEBRES_AP AS INT64)                AS QUIEBRES_AP,
  CAST(C.VENTA_PERDIDA AS FLOAT64)            AS VENTA_PERDIDA,
  CAST(C.VENTA_PERDIDA_AP AS FLOAT64)         AS VENTA_PERDIDA_AP,
  CAST(C.SKU_LOCAL_EVALUADOS AS INT64)        AS SKU_LOCAL_EVALUADOS,
  CAST(C.SKU_LOCAL_CON_QUIEBRE AS INT64)      AS SKU_LOCAL_CON_QUIEBRE,
  CAST(C.SKU_CON_QUIEBRE AS INT64)            AS SKU_CON_QUIEBRE,
  CAST(C.QUIEBRE_PORC AS FLOAT64)             AS QUIEBRE_PORC,
  CAST(C.SKU_LOCAL_EVALUADOS_AP AS INT64)     AS SKU_LOCAL_EVALUADOS_AP,
  CAST(C.SKU_LOCAL_CON_QUIEBRE_AP AS INT64)   AS SKU_LOCAL_CON_QUIEBRE_AP,
  CAST(C.SKU_CON_QUIEBRE_AP AS INT64)         AS SKU_CON_QUIEBRE_AP,
  CAST(C.QUIEBRE_PORC_AP AS FLOAT64)          AS QUIEBRE_PORC_AP,

  -- Atributos de Control y Partición
  0 AS ES_ULTIMO_PERIODO,
  C.ELEMENTO AS ELEMENTO_CODIGO,
  CASE
    WHEN C.NIVEL = 'DIVISION'        THEN CONCAT(C.COD_DIVISION, ' - ', COALESCE(C.DESC_DIVISION, ''))
    WHEN C.NIVEL = 'DEPARTAMENTO'    THEN CONCAT(C.COD_DEPARTAMENTO, ' - ', COALESCE(C.DESC_DEPARTAMENTO, ''))
    WHEN C.NIVEL = 'SUBDEPARTAMENTO' THEN CONCAT(C.COD_SUBDEPARTAMENTO, ' - ', COALESCE(C.DESC_SUBDEPARTAMENTO, ''))
    WHEN C.NIVEL = 'CLASE'           THEN CONCAT(C.COD_CLASE, ' - ', COALESCE(C.DESC_CLASE, ''))
    WHEN C.NIVEL = 'SUBCLASE'        THEN CONCAT(C.COD_SUBCLASE, ' - ', COALESCE(C.DESC_SUBCLASE, ''))
    WHEN C.NIVEL = 'Todo'            THEN 'Total'
    ELSE C.ELEMENTO
  END AS ELEMENTO,
  A.FECHA_PARTICION

FROM `tot-corp-comer-sbx.marca_propia.vw_sem_scorecard_mp` C
INNER JOIN TMP_PERIODOS_AFECTADOS A
  ON C.TIPO_FECHA = A.TIPO_FECHA
 AND C.PERIODO    = A.PERIODO;

-- ===========================================================================
-- 4. DELETE + INSERT INCREMENTAL NOMINAL
-- ===========================================================================
DELETE FROM `tot-corp-comer-sbx.marca_propia.tb_scorecard_mp` T
WHERE EXISTS (
  SELECT 1
  FROM TMP_PERIODOS_AFECTADOS A
  WHERE T.TIPO_FECHA = A.TIPO_FECHA
    AND T.PERIODO    = A.PERIODO
);

INSERT INTO `tot-corp-comer-sbx.marca_propia.tb_scorecard_mp` (
  TIPO_FECHA, PERIODO, TIPO_GRANO, ENTIDAD, NIVEL,
  COD_DIVISION, DESC_DIVISION, COD_DEPARTAMENTO, DESC_DEPARTAMENTO,
  COD_SUBDEPARTAMENTO, DESC_SUBDEPARTAMENTO, COD_CLASE, DESC_CLASE,
  COD_SUBCLASE, DESC_SUBCLASE, COD_NIVEL, DESCRIPCION_NIVEL, TIPO_MARCA,
  VENTA_SI, VENTA_SI_AP, UNIDADES, UNIDADES_AP,
  COSTO, COSTO_AP, GPE, GPE_AP,
  TOTAL_APORTES_COMERCIAL, TOTAL_APORTES_COMERCIAL_AP, GP, GP_AP,
  CLIENTES, CLIENTES_AP, CLIENTES_ID, CLIENTES_ID_AP,
  TRANSACCIONES, TRANSACCIONES_AP, TRANSACCIONES_ID, TRANSACCIONES_ID_AP,
  VENTA_CMR, VENTA_CMR_AP, VENTA_DEBITOBF, VENTA_DEBITOBF_AP,
  OH, OH_AP, COSTO_VENTA_PROMEDIO_U12M, COSTO_VENTA_PROMEDIO_U12M_AP,
  UNIDADES_RECIBIDAS, UNIDADES_SOLICITADAS, UNIDADES_RECIBIDAS_AP, UNIDADES_SOLICITADAS_AP,
  MERMA_CONOCIDA, MERMA_CONOCIDA_AP, MERMA_DESCONOCIDA, MERMA_DESCONOCIDA_AP, REVAL, REVAL_AP,
  QUIEBRES, QUIEBRES_AP, VENTA_PERDIDA, VENTA_PERDIDA_AP,
  SKU_LOCAL_EVALUADOS, SKU_LOCAL_CON_QUIEBRE, SKU_CON_QUIEBRE, QUIEBRE_PORC,
  SKU_LOCAL_EVALUADOS_AP, SKU_LOCAL_CON_QUIEBRE_AP, SKU_CON_QUIEBRE_AP, QUIEBRE_PORC_AP,
  ES_ULTIMO_PERIODO, ELEMENTO_CODIGO, ELEMENTO, FECHA_PARTICION
)
SELECT
  TIPO_FECHA, PERIODO, TIPO_GRANO, ENTIDAD, NIVEL,
  COD_DIVISION, DESC_DIVISION, COD_DEPARTAMENTO, DESC_DEPARTAMENTO,
  COD_SUBDEPARTAMENTO, DESC_SUBDEPARTAMENTO, COD_CLASE, DESC_CLASE,
  COD_SUBCLASE, DESC_SUBCLASE, COD_NIVEL, DESCRIPCION_NIVEL, TIPO_MARCA,
  VENTA_SI, VENTA_SI_AP, UNIDADES, UNIDADES_AP,
  COSTO, COSTO_AP, GPE, GPE_AP,
  TOTAL_APORTES_COMERCIAL, TOTAL_APORTES_COMERCIAL_AP, GP, GP_AP,
  CLIENTES, CLIENTES_AP, CLIENTES_ID, CLIENTES_ID_AP,
  TRANSACCIONES, TRANSACCIONES_AP, TRANSACCIONES_ID, TRANSACCIONES_ID_AP,
  VENTA_CMR, VENTA_CMR_AP, VENTA_DEBITOBF, VENTA_DEBITOBF_AP,
  OH, OH_AP, COSTO_VENTA_PROMEDIO_U12M, COSTO_VENTA_PROMEDIO_U12M_AP,
  UNIDADES_RECIBIDAS, UNIDADES_SOLICITADAS, UNIDADES_RECIBIDAS_AP, UNIDADES_SOLICITADAS_AP,
  MERMA_CONOCIDA, MERMA_CONOCIDA_AP, MERMA_DESCONOCIDA, MERMA_DESCONOCIDA_AP, REVAL, REVAL_AP,
  QUIEBRES, QUIEBRES_AP, VENTA_PERDIDA, VENTA_PERDIDA_AP,
  SKU_LOCAL_EVALUADOS, SKU_LOCAL_CON_QUIEBRE, SKU_CON_QUIEBRE, QUIEBRE_PORC,
  SKU_LOCAL_EVALUADOS_AP, SKU_LOCAL_CON_QUIEBRE_AP, SKU_CON_QUIEBRE_AP, QUIEBRE_PORC_AP,
  ES_ULTIMO_PERIODO, ELEMENTO_CODIGO, ELEMENTO, FECHA_PARTICION
FROM TMP_SCORECARD_MP;

-- ===========================================================================
-- 5. RECÁLCULO GLOBAL DE ES_ULTIMO_PERIODO
-- ===========================================================================
UPDATE `tot-corp-comer-sbx.marca_propia.tb_scorecard_mp` T
SET ES_ULTIMO_PERIODO = CASE
  WHEN T.PERIODO = M.MAX_PERIODO THEN 1
  ELSE 0
END
FROM (
  SELECT
    TIPO_FECHA,
    MAX(PERIODO) AS MAX_PERIODO
  FROM `tot-corp-comer-sbx.marca_propia.tb_scorecard_mp`
  GROUP BY TIPO_FECHA
) M
WHERE T.TIPO_FECHA = M.TIPO_FECHA
  AND T.TIPO_FECHA IN (
    SELECT DISTINCT TIPO_FECHA
    FROM TMP_PERIODOS_AFECTADOS
  );

END