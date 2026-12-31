BEGIN
	CREATE OR REPLACE TABLE
	  `tot-corp-comer-sbx.ic_tottus_pe.TB_TOT_BI_PE_SURTIDO` partition by day_id  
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
		 LEFT JOIN tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPDEE B
		 ON A.PRD_APH_KEY = B.PRD_APH_KEY AND
			A.FECHA_PROCESO=B.FECHA_PROCESO
		 LEFT JOIN  tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPHEE C
		 ON A.PRD_APH_KEY = C.PRD_APH_KEY AND
			A.FECHA_PROCESO=C.FECHA_PROCESO
		 LEFT JOIN  tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDFXSEE D
		 ON A.PRD_AFH_KEY = D.PRD_AFH_KEY AND
			A.FECHA_PROCESO=C.FECHA_PROCESO
		 LEFT JOIN tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_PRO_SKU E
		 ON  B.PRD_LVL_CHILD=E.ID_SKU
		 LEFT JOIN tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO F
		 ON  D.ORG_LVL_CHILD = F.ID_LOCALFISICO
	  Where
				A.FECHA_PROCESO= DATE_PROCESS
				and
				DATE(A.FECHA_PROCESO)= DATE_PROCESS and
				DATE(B.FECHA_PROCESO)= DATE_PROCESS and
				DATE(C.FECHA_PROCESO)= DATE_PROCESS and
				DATE(D.FECHA_PROCESO)= DATE_PROCESS;
END