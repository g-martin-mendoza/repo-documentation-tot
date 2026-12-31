DECLARE FL_BASE INT64;
DECLARE FL_INSUMO INT64;
DECLARE FLG_INVENT INT64;

DECLARE RS_LOG STRING;
DECLARE AREA STRING;
DECLARE PAIS STRING;
DECLARE TIPO STRING;
DECLARE DESCRIPCION STRING;
DECLARE TABLA STRING;
DECLARE LOG_FECHA DATETIME;
DECLARE LOG_DATE DATE;
DECLARE promedio FLOAT64;
DECLARE registros_hoy INT64;
DECLARE umbral_min FLOAT64;
DECLARE umbral_max FLOAT64;


SET LOG_FECHA = CURRENT_DATETIME('America/Lima');
SET LOG_DATE = CURRENT_DATE('America/Lima');
SET AREA='PRD';
SET PAIS='PE';
SET TIPO='PROCESO';
SET DESCRIPCION='REPORTE PERECIBLES';
SET TABLA='TB_TOT_BI_PE_PERECIBLES';

SET FL_INSUMO = (
	SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id IN ('AGG_COMMERCIAL_SALES', 'AGG_ADJUST_INVENTORY', 'AGG_PURCHASE_PROV', 'FT_INVENTARIO')
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
);


SET FL_BASE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.perecibles.__TABLES__`
  WHERE table_id = 'TB_TOT_BI_PE_PERECIBLES'
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);

-- valida si existe datos en FT_INVENTARIO
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT FECHA_PROCESO,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_INVENTARIO`
                         WHERE FECHA_PROCESO BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY FECHA_PROCESO)
);

SET registros_hoy = (
	SELECT COUNT(*)
	FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_INVENTARIO`
	WHERE FECHA_PROCESO = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.60;
SET umbral_max = promedio * 1.50;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_INVENT = 1;
ELSE
    SET FLG_INVENT = 0;
END IF;

-- Ejecución condicional de la consulta principal
IF FL_INSUMO = 4 THEN
	IF FLG_INVENT = 1 THEN 
		IF FL_BASE=0 THEN 
				BEGIN
					BEGIN
						CALL `tot-corp-comer-sbx.perecibles.sp_process_perecibles`('INCREMENTAL');
            /*EN CASO SE REQUIERA RECREAR LA FUENTE TOTALMENTE SE PUEDE EJECUTAR EL PROCESO PASANDO EL PARAMETRO 'FULL'*/
					EXCEPTION WHEN ERROR THEN
						SET RS_LOG = 'Error en sp_process_perecibles: ' || ERROR.message;
						RETURN;
					END;
						
					SET RS_LOG = 'ÉXITO: sp_process_perecibles';
				END;
				
				INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
				(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
				VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);
			
		END IF ;
	END IF;
END IF;
--