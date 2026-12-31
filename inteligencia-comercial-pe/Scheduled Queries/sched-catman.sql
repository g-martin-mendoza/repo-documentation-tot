DECLARE FL_BASE INT64;
DECLARE FL_INVENTARIO INT64;
DECLARE FL_SURTIDO_HT INT64;
DECLARE FL_REPLN_GCP INT64;
DECLARE FL_BASE_PLA INT64;

DECLARE RS_LOG STRING;
DECLARE AREA STRING;
DECLARE PAIS STRING;
DECLARE TIPO STRING;
DECLARE DESCRIPCION STRING;
DECLARE TABLA STRING;
DECLARE LOG_FECHA DATETIME;
DECLARE LOG_DATE DATE;


SET LOG_FECHA = CURRENT_DATETIME('America/Lima');
SET LOG_DATE = CURRENT_DATE('America/Lima');
SET AREA='PRD';
SET PAIS='PE';
SET TIPO='MODELO';
SET DESCRIPCION='Modelo Catman';
SET TABLA='WRK_TOT_BI_PE_CATMAN_REPORTE_LOOKER';

SET FL_INVENTARIO = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id = 'FT_INVENTARIO' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()-1
);
SET FL_SURTIDO_HT= (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id = 'FT_SURTIDO_HT' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()-1
);
SET FL_REPLN_GCP= (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_itx_prd_dms.__TABLES__`
  WHERE table_id = 'STG_TOT_REPLN_GCP' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()-1
);

SET FL_BASE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.catman.__TABLES__`
  WHERE table_id = 'WRK_TOT_BI_PE_CATMAN_REPORTE_LOOKER' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);

SET FL_BASE_PLA = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.catman.__TABLES__`
  WHERE table_id = 'WRK_TOT_BI_PE_CATMAN_REPORTE_PLANOGRAMA_LOOKER' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);



-- Ejecución condicional de la consulta principal
IF (FL_BASE=0 AND FL_BASE_PLA=0) or (FL_BASE=1 AND FL_BASE_PLA=0) or (FL_BASE=0 AND FL_BASE_PLA=1) THEN
		IF FL_INVENTARIO = 0 THEN
			IF FL_SURTIDO_HT = 0 THEN
				IF FL_REPLN_GCP = 0 THEN
					BEGIN
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_dataentry`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_rpt_surtido`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_6m`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_3m`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_j01_j02_j05_4s`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_fin_sem_12s`();
						-- CALL `tot-corp-comer-sbx.catman.sp_process_catman_vtas_union`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_rpt_looker`();
						CALL `tot-corp-comer-sbx.catman.sp_process_catman_rpt_planograma`();
						
						SET RS_LOG = 'ÉXITO: sp_process_catman_rpt_planograma y sp_process_catman_rpt_looker EJECUTADO';

					EXCEPTION WHEN ERROR THEN
					-- Si ocurre un error en el bloque BEGIN/END, la variable especial $error
					-- contiene el mensaje. Lo asignamos a RS_LOG.
						SET RS_LOG = 'ERROR al ejecutar STORED PROCEDURE: ' || ERROR;
					END;
					
					INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
					(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
					VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);		

				ELSE 
					SET RS_LOG = 'La tabla no se encuentra actualizada STG_TOT_REPLN_GCP';

					INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
					(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
					VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
	
				END IF;
			ELSE
				SET RS_LOG = 'La tabla no se encuentra actualizada FT_SURTIDO_HT';

				INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
				(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
				VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
			END IF;
		ELSE
			SET RS_LOG = 'La tabla no se encuentra actualizada FT_INVENTARIO';

			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
		END IF;
ELSE 
SET RS_LOG = 'La tabla ya se encuentra actualizada WRK_TOT_BI_PE_CATMAN_REPORTE_LOOKER Y WRK_TOT_BI_PE_CATMAN_REPORTE_PLANOGRAMA_LOOKER';

INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
END IF;
 
