DECLARE MAX_FECHA_PROCESO DATE;

SET MAX_FECHA_PROCESO = (SELECT MAX(FECHA_PROCESO) FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.FAPRDEXT2E`);

CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.TB_PESO_PRODUCTO` AS

SELECT *
FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.FAPRDEXT2E`
WHERE FECHA_PROCESO = MAX_FECHA_PROCESO;
