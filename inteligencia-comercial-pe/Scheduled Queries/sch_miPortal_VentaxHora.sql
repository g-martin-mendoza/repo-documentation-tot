
-- Fecha de ejecución en hora de Lima
DECLARE _FECHA DATE DEFAULT CURRENT_DATE('America/Lima');

-- Horas como enteros
DECLARE _HORA_MIN INT64;
DECLARE _HORA_MAX INT64;

-- Obtener MIN y MAX de HORA en una sola pasada del particionado
SET (_HORA_MIN, _HORA_MAX) = (
  SELECT AS STRUCT
    SAFE_CAST(MIN(HORA) AS INT64),
    SAFE_CAST(MAX(HORA) AS INT64)
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd.vxh_subdepartamento`
  WHERE DATE(_PARTITIONTIME) = _FECHA
    AND ORG_LVL_CHILD NOT IN (244,114,29,275,247)
);

-- Defaults si no hay datos para la fecha (opcional)
SET _HORA_MIN = COALESCE(_HORA_MIN, 0);
SET _HORA_MAX = COALESCE(_HORA_MAX, 0);

EXPORT DATA OPTIONS(
    uri = 'gs://btot-pe-prd-dispoinformacion-archivosnegocio/COMERCIAL/VENTAXHORA/PERU/rpt_ventaxhora-*.csv',
    format = 'CSV',
    overwrite = true,
    header = true,
    field_delimiter = ';'
) AS 


--CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_ventaxhora_miportal` AS 

-- Reducimos antes del JOIN
WITH A0 AS (
  SELECT
    A.DCOMPRA AS FECHA_VENTA,
    A.ORG_LVL_CHILD,
    A.PRD_LVL_CHILD,
    A.VENTAJ,
    A.CUOTAJ,
    SAFE_CAST(A.HORA AS INT64) AS HORA
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd.vxh_subdepartamento` A
  WHERE DATE(A._PARTITIONTIME) = _FECHA
    AND A.ORG_LVL_CHILD NOT IN (244,114,29,275,247)
    AND A.VENTAJ > 0
    AND SAFE_CAST(A.HORA AS INT64) BETWEEN _HORA_MIN AND _HORA_MAX
)

SELECT
  FECHA_VENTA,
  FORMAT('%02d', _HORA_MIN) || ' A ' || FORMAT('%02d', _HORA_MAX) AS RANGO_HORA,
  B.COD_LOCALFISICO,
  S.COD_SKU,
  SUM(VENTAJ) AS VENTA_SI,
  SUM(CUOTAJ) AS UNIDADES
FROM A0
LEFT JOIN `tot-corp-comer-sbx.ic_tottus_pe.svw_atrb_sku` S
  ON A0.PRD_LVL_CHILD = S.ID_SKU
LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` B
  ON A0.ORG_LVL_CHILD = B.ID_LOCALFISICO
WHERE
  S.COD_DIVISION NOT IN ('J99', 'JSJ')
GROUP BY ALL
ORDER BY FECHA_VENTA, B.COD_LOCALFISICO, S.COD_SKU
LIMIT 999999999999;  
