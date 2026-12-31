DECLARE sql STRING;
DECLARE locales STRING;

-- Generar lista de locales entre comillas
SET locales = (
  SELECT STRING_AGG(DISTINCT CAST(LOC_ID AS STRING))
  FROM `tot-bi-corp-tottusone-prd.tot_bi_planifcomercial_pe_vw.TB_REPORT_TOT_BI_PE_CATMAN`
);

-- Construir y ejecutar el PIVOT dinámico
SET sql = '''
  -- SELECT *
  -- FROM (
  --   SELECT PROD_ID, LOC_ID, INDICE_SURTIDO
  --   FROM `tot-bi-corp-tottusone-prd.tot_bi_planifcomercial_pe_vw.TB_REPORT_TOT_BI_PE_CATMAN`
  -- )
  -- PIVOT (
  --   MAX(INDICE_SURTIDO) FOR LOC_ID IN (''' || locales || ''')
  -- )

  CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tmp_catman_pivot` 
  OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 2 HOUR))
  AS
  WITH BASE_PIVOT AS (
    SELECT *
    FROM (
      SELECT PROD_ID, LOC_ID, COALESCE(INDICE_SURTIDO,0) INDICE_SURTIDO
      FROM `tot-bi-corp-tottusone-prd.tot_bi_planifcomercial_pe_vw.TB_REPORT_TOT_BI_PE_CATMAN`
    )
    PIVOT (
      MAX(INDICE_SURTIDO) FOR LOC_ID IN (''' || locales || ''')
    )
  )
  SELECT J.DIVISION,
  J.DEPARTAMENTO,
  J.SUBDEPARTAMENTO,
  J.CLASE,
  J.SUBCLASE,
  J.COD_SKU,
  J.DESC_SKU,
  J.DESC_MARCA MARCA,
  J.COD_EAN,
  J.DESC_ESTADO ESTADO,
  B.* EXCEPT(PROD_ID)
  FROM BASE_PIVOT B
  LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ATR_PRODUCTO` J
    ON B.PROD_ID = J.ID_SKU
''';

EXECUTE IMMEDIATE sql;

EXPORT DATA OPTIONS (
    uri = 'gs://gcs_ic_tottus_pe/surtido_tienda/CATMAN_INDICE_SURTIDO_*.csv',
    format = 'CSV',
    overwrite = TRUE,
    header = TRUE,
    field_delimiter = ';'
)


AS 
SELECT *
FROM  `tot-corp-comer-sbx.ic_tottus_pe.tmp_catman_pivot`
