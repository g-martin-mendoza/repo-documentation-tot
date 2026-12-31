
DECLARE _FECHA DATE;
DECLARE _HORA STRING;
DECLARE _HORAMIN STRING;

SET _FECHA = CURRENT_DATE('America/Lima');
SET _HORA = (SELECT CAST(MAX(CAST(HORA AS NUMERIC)) AS STRING) FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd.vxh_subdepartamento` WHERE DATE(_PARTITIONTIME) = _FECHA
                AND ORG_LVL_CHILD NOT IN (244,114,29,275,247));
--SELECT _HORA
    
--SET _HORA = '10';
SET _HORAMIN = (SELECT CAST(MIN(CAST(HORA AS NUMERIC)) AS STRING) FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd.vxh_subdepartamento` WHERE DATE(_PARTITIONTIME) = _FECHA
                AND ORG_LVL_CHILD NOT IN (244,114,29,275,247));
--SELECT _FECHA, _HORA, _HORAMIN;

-- TRUNCATE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_base_email_ventaxhora` ;

-- INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_base_email_ventaxhora`

--CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_base_email_ventaxhora` AS


EXPORT DATA OPTIONS(
    uri = 'gs://btot-pe-prd-dispoinformacion-archivosnegocio/COMERCIAL/VENTAXHORA/PERU/rpt_ventaxhora-*.csv',
    format = 'CSV',
    overwrite = true,
    header = true,
    field_delimiter = ';'
) AS 

  SELECT
    DCOMPRA AS FECHA_VENTA,
    CONCAT(_HORAMIN, ' A ', _HORA) AS RANGO_HORA,
    B.COD_LOCALFISICO,
    S.COD_SKU,
    SUM(VENTAJ) AS VENTA_SI,
    SUM(CUOTAJ) AS UNIDADES
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd.vxh_subdepartamento` A
  LEFT JOIN `tot-corp-comer-sbx.ic_tottus_pe.svw_atrb_sku` S ON A.PRD_LVL_CHILD = S.ID_SKU
  LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` B 
    ON A.ORG_LVL_CHILD = B.ID_LOCALFISICO
  WHERE 
    1=1 
    AND S.COD_DIVISION NOT IN ('J99', 'JSJ')
    AND ORG_LVL_CHILD NOT IN (244,114,29,275,247)
    AND VENTAJ > 0
    AND DATE(_PARTITIONTIME) = _FECHA
    AND CAST(HORA AS NUMERIC) BETWEEN CAST(_HORAMIN AS NUMERIC) AND CAST(_HORA AS NUMERIC)
  GROUP BY ALL