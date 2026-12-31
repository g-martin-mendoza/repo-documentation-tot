-- CREATE OR REPLACE PROCEDURE `tot-corp-comer-sbx.ic_tottus_pe.sp_process_modelo_surtido`(DATE_PROCESS DATE)
-- BEGIN
	CREATE OR REPLACE TABLE	`tot-corp-comer-sbx.ic_tottus_pe.TB_TOT_BI_PE_SURTIDO` partition by day_id  
	AS
		SELECT
		DISTINCT
		A.PRD_AFH_KEY
		,A.PRD_APH_KEY
		,B.PRD_LVL_CHILD
		,C.PRD_APH_CODE
		,C.PRD_APH_NAME
		,D.ORG_LVL_CHILD
		,D.SEQ_NUMBER
		,D.START_DATE
		,D.END_DATE
		,A.FECHA_PROCESO AS HIGHWATERMARK
		,E.ID_SKU as prod_id
		,E.ID_PROVEEDOR_DEF as proveedor_id
		,F.ID_LOCALFISICO as loc_id
		,CURRENT_DATE()-1  as day_id
		FROM  tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAFDEE A
		LEFT JOIN (
			SELECT *
			FROM tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPDEE B
			WHERE DATE(B.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		) B
			ON A.PRD_APH_KEY = B.PRD_APH_KEY AND
			A.FECHA_PROCESO=B.FECHA_PROCESO
		LEFT JOIN (
			SELECT *
			FROM tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPHEE C
			WHERE DATE(C.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		) C
			ON A.PRD_APH_KEY = C.PRD_APH_KEY AND
			A.FECHA_PROCESO=C.FECHA_PROCESO
		LEFT JOIN (
			SELECT *
			FROM tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDFXSEE D
			WHERE DATE(D.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		) D
			ON A.PRD_AFH_KEY = D.PRD_AFH_KEY AND
			A.FECHA_PROCESO=C.FECHA_PROCESO
		LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` E
			ON  B.PRD_LVL_CHILD=E.ID_SKU
		LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` F
			ON  D.ORG_LVL_CHILD = F.ID_LOCALFISICO
		WHERE A.FECHA_PROCESO= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		AND DATE(A.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		-- AND	DATE(B.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		-- AND	DATE(C.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
		-- AND	DATE(D.FECHA_PROCESO)= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY);
-- END;