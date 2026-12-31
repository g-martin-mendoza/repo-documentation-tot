DECLARE FL_BASE INT64;
DECLARE FL_INSUMO INT64;
DECLARE FL_PROCESO INT64;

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
SET TIPO='PROCESO';
SET DESCRIPCION='Reporte Detalle MMPP';
SET TABLA='TB_TOT_BI_PE_DETALLE_MMPP';

SET FL_PROCESO=1 /*SOLO SE PROCESA EL REPROCESO, SI SE QUIERE REPROCESAR MAS DIAS CAMBIA 0*/;

SET FL_INSUMO = (
	SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id IN ('FT_VENTA', 'AGG_ADJUST_INVENTORY', 'FT_INVENTARIO', 'FT_ACORTAMIENTO')
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
);


SET FL_BASE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.marca_propia.__TABLES__`
  WHERE table_id = 'TB_TOT_BI_PE_DETALLE_MMPP'
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);

-- Ejecución condicional de la consulta principal
IF FL_INSUMO = 4 THEN
	IF FL_BASE=0 THEN 
		IF FL_PROCESO = 1 THEN
			BEGIN
				BEGIN
					CALL `tot-corp-comer-sbx.marca_propia.sp_process_detalle_mmpp`('REPROCESO');
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_detalle_mmpp: ' || ERROR.message;
					RETURN;
				END;

				-- BEGIN 
				-- 	CALL `tot-corp-comer-sbx.marca_propia.sp_process_R300_Ejecutivo`();
				-- EXCEPTION WHEN ERROR THEN
				-- 	SET RS_LOG = 'Error en sp_process_R300_Ejecutivo: ' || ERROR.message;
				-- 	RETURN;
				-- END;

				-- BEGIN
				-- 	CALL `tot-corp-comer-sbx.marca_propia.sp_process_R300_Complemento`('REPROCESO',  CURRENT_DATE('America/Lima')-1);
				-- EXCEPTION WHEN ERROR THEN
				-- 	SET RS_LOG = 'Error en sp_process_R300_Complemento: ' || ERROR.message;
				-- 	RETURN;
				-- END;
					
				SET RS_LOG = 'ÉXITO: sp_process_detalle_mmpp'; --, sp_process_R300_Ejecutivo, sp_process_R300_Complemento EJECUTADO';

			END;
			
			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);		

		ELSE 
			BEGIN
				BEGIN	
					CALL `tot-corp-comer-sbx.marca_propia.sp_process_detalle_mmpp`('FULL');
				EXCEPTION WHEN ERROR THEN 
					SET RS_LOG = 'Error en sp_process_detalle_mmpp: ' || ERROR.message;
						RETURN;
				END;

				-- BEGIN
				-- 	CALL `tot-corp-comer-sbx.marca_propia.sp_process_R300_Ejecutivo`();
				-- EXCEPTION WHEN ERROR THEN
				-- 	SET RS_LOG = 'Error en sp_process_R300_Ejecutivo: ' || ERROR.message;
				-- 	RETURN;
				-- END;

				-- BEGIN
				-- 	CALL `tot-corp-comer-sbx.marca_propia.sp_process_R300_Complemento`('FULL',  CURRENT_DATE('America/Lima')-730);
				-- EXCEPTION WHEN ERROR THEN
				-- 	SET RS_LOG = 'Error en sp_process_R300_Complemento: ' || ERROR.message;
				-- 	RETURN;
				-- END;

				SET RS_LOG = 'ÉXITO: sp_process_detalle_mmpp FULL EJECUTADO'; --, sp_process_R300_Ejecutivo, sp_process_R300_Complemento FULL EJECUTADO';
				-- EXCEPTION WHEN ERROR THEN
				-- 	SET RS_LOG = 'ERROR al ejecutar STORED PROCEDURE: ' || ERROR;
			END;

			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
		
		END IF;
	END IF ;
END IF;
--