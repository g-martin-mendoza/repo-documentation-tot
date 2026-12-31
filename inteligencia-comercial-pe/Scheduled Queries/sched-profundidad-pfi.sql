DECLARE FL_BASE INT64;
DECLARE FL_INSUMO INT64;
DECLARE FL_PROCESO INT64;

DECLARE RS_LOG STRING;
DECLARE AREA STRING;
DECLARE PAIS STRING;
DECLARE TIPO STRING;
DECLARE DESCRIPCION STRING;
DECLARE TABLA1 STRING;
DECLARE TABLA2 STRING;
DECLARE LOG_FECHA DATETIME;
DECLARE LOG_DATE DATE;


SET LOG_FECHA = CURRENT_DATETIME('America/Lima');
SET LOG_DATE = CURRENT_DATE('America/Lima');
SET AREA='PRD';
SET PAIS='PE';
SET TIPO='PROCESO';
SET DESCRIPCION='Modelo Profundidad PFI';
SET TABLA1 = 'WRK_VENTAS_PE_PFI';
SET TABLA2 = 'WRK_PLANIFICACION_PE_PFI';

SET FL_PROCESO=1 /*SOLO SE PROCESA EL REPROCESO, SI SE QUIERE REPROCESAR MAS DIAS CAMBIA 0*/;

SET FL_INSUMO = (
	SELECT SUM(CHECK_MODEL)
	FROM (
    SELECT COUNT(1) AS CHECK_MODEL, 
    FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
    WHERE table_id IN ('FT_VENTA', 'FT_INVENTARIO')
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
	
  	UNION ALL

		SELECT COUNT(1) AS CHECK_MODEL
		FROM `tot-corp-plo-sbx.tot_bi_planificacion_pe.__TABLES__`
		WHERE table_id IN ('TB_TOT_BI_PE_PLANETA_ORDENES_COMPRA', 'TB_TOT_BI_PE_PNT_TRANSFERENCIAS')
		AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
	)

);


SET FL_BASE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.profundidad_pfi..__TABLES__`
  WHERE table_id IN ('WRK_VENTAS_PE_PFI', 'WRK_PLANIFICACION_PE_PFI')
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);

-- Ejecución condicional de la consulta principal
IF FL_INSUMO = 4 THEN
	IF FL_BASE < 2 THEN 
			BEGIN
				BEGIN
					CALL `tot-corp-comer-sbx.profundidad_pfi.sp_ventas_pe_pfi`();
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_ventas_pe_pfi: ' || ERROR.message;
					RETURN;
				END;


				BEGIN
					CALL `tot-corp-comer-sbx.profundidad_pfi.sp_planificacion_pe_pfi`();
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_planificacion_pe_pfi: ' || ERROR.message;
					RETURN;
				END;
					
				SET RS_LOG = 'ÉXITO: sp_ventas_pe_pfi, sp_planificacion_pe_pfi EJECUTADOS';

			END;
			
			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA1);
			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA2);	
	END IF ;
END IF;
--