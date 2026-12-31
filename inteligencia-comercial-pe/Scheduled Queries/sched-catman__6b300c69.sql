DECLARE RS_LOG STRING;

DECLARE FL_PROCESS INT64 DEFAULT (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.catman.__TABLES__`
  WHERE table_id IN ('WRK_TOT_BI_PE_CATMAN_REPORTE_LOOKER')
  AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
);

DECLARE FL_INSUMO INT64 DEFAULT (
  SELECT SUM(QTY)
  FROM (
    SELECT COUNT(1) AS QTY
    FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_itx_prd_dms.__TABLES__`
    WHERE table_id = 'STG_TOT_REPLN_GCP' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')

    UNION ALL

    SELECT COUNT(1) AS QTY
    FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
    WHERE TABLE_ID IN ('FT_SURTIDO_HT', 'FT_INVENTARIO')
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
  )
);

IF FL_PROCESS = 0 AND FL_INSUMO = 3 THEN
  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_carga_dataentries`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_carga_dataentries: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_surtido`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_surtido: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_6m`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_vtas_j01_j02_j05_6m: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_12m`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_vtas_j01_j02_j05_12m: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_3m`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_vtas_j01_j02_j05_3m: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_4s`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_vtas_j01_j02_j05_4s: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_fin_sem_12s`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_vtas_fin_sem_12s: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_rpt_looker`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_rpt_looker: ' || ERROR.message;
    RETURN;
  END;

  BEGIN
    CALL `tot-corp-comer-sbx.catman.sp_process_catman_rpt_planograma`();
    EXCEPTION WHEN ERROR THEN
    SET RS_LOG = 'Error en sp_process_catman_rpt_planograma: ' || ERROR.message;
    RETURN;
  END;

  SET RS_LOG = 'Se culminó el proceso satisfactoriamente.';

END IF;

