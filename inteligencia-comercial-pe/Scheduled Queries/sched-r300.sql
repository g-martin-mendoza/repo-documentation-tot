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
-----------------------------------
DECLARE promedio FLOAT64;
DECLARE registros_hoy INT64;
DECLARE umbral_min FLOAT64;
DECLARE umbral_max FLOAT64;
DECLARE FLG_COMSALES INT64;
DECLARE FLG_PAYMTHS  INT64;
DECLARE FLG_INVENT   INT64;
DECLARE FLG_PLNVTA   INT64;
DECLARE FLG_ACORT    INT64;
DECLARE FLG_ADJINV   INT64;
DECLARE FLG_ORDERS   INT64;
DECLARE FL_CONTROL_REGS INT64;
------------------------------------


SET LOG_FECHA = CURRENT_DATETIME('America/Lima');
SET LOG_DATE = CURRENT_DATE('America/Lima');
SET AREA='PRD';
SET PAIS='PE';
SET TIPO='PROCESO';
SET DESCRIPCION='Reporte R300';
SET TABLA='TB_TOT_BI_PE_R300';

SET FL_PROCESO=1 /*SOLO SE PROCESA EL REPROCESO, SI SE QUIERE REPROCESAR MAS DIAS CAMBIA 0*/;

SET FL_INSUMO = (
	SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id IN ('AGG_COMMERCIAL_SALES') -- , 'AGG_ADJUST_INVENTORY', 'AGG_COMMERCIAL_PAYMENT_METHODS', 'AGG_PURCHASE_PROV', 'FT_INVENTARIO', 'FT_ACORTAMIENTO', 'FT_PLAN_VENTA')
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
);


SET FL_BASE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.tot_bi_pe_r300_prd.__TABLES__`
  WHERE table_id = 'TB_TOT_BI_PE_R300'
	AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE('America/Lima')
);

-----------------------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------------------
-- valida si existe datos en AGG_COMMERCIAL_SALES
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT TRAN_PROCESS_DTTM,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES`
                         WHERE TRAN_PROCESS_DTTM BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY TRAN_PROCESS_DTTM)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES`
WHERE TRAN_PROCESS_DTTM = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.60;
SET umbral_max = promedio * 1.50;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_COMSALES = 1;
ELSE
    SET FLG_COMSALES = 0;
END IF;

/*
-- SE COMENTA VALIDACION DE CALIDAD DEL DATO POR ACUERDO CON LUIS ZUMAETA
-- valida si existe datos en AGG_COMMERCIAL_PAYMENT_METHODS
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT TRAN_PROCESS_DTTM,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_PAYMENT_METHODS`
                         WHERE TRAN_PROCESS_DTTM BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY TRAN_PROCESS_DTTM)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_PAYMENT_METHODS`
WHERE TRAN_PROCESS_DTTM = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.60;
SET umbral_max = promedio * 1.50;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_PAYMTHS = 1;
ELSE
    SET FLG_PAYMTHS = 0;
END IF;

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

-- valida si existe datos en FT_PLAN_VENTA
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT ID_DIAPROCVENTA,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_PLAN_VENTA`
                         WHERE ID_DIAPROCVENTA BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY ID_DIAPROCVENTA)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_PLAN_VENTA`
WHERE ID_DIAPROCVENTA = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.60;
SET umbral_max = promedio * 1.50;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_PLNVTA = 1;
ELSE
    SET FLG_PLNVTA = 0;
END IF;

-- valida si existe datos en FT_ACORTAMIENTO
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT fecha_proceso,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_ACORTAMIENTO`
                         WHERE fecha_proceso BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY fecha_proceso)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_ACORTAMIENTO`
WHERE fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.40;
SET umbral_max = promedio * 1.50;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_ACORT = 1;
ELSE
    SET FLG_ACORT = 0;
END IF;

-- valida si existe datos en AGG_ADJUST_INVENTORY
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT fecha_proceso,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_ADJUST_INVENTORY`
                         WHERE fecha_proceso BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY fecha_proceso)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_ADJUST_INVENTORY`
WHERE fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.20;
SET umbral_max = promedio * 2;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_ADJINV = 1;
ELSE
    SET FLG_ADJINV = 0;
END IF;

-- valida si existe datos en AGG_PURCHASE_PROV
SET promedio = (
                SELECT ROUND(AVG(REGISTROS)) 
                  FROM (SELECT fecha_proceso,COUNT(*) REGISTROS
                          FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_PURCHASE_PROV`
                         WHERE fecha_proceso BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 8 DAY)
                           AND DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 2 DAY)
                 GROUP BY fecha_proceso)
);

SET registros_hoy = (
SELECT COUNT(*)
FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_PURCHASE_PROV`
WHERE fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'),INTERVAL 1 DAY)
);

SET umbral_min = promedio * 0.12;
SET umbral_max = promedio * 1.80;

IF registros_hoy BETWEEN umbral_min AND umbral_max THEN
    SET FLG_ORDERS = 1;
ELSE
    SET FLG_ORDERS = 0;
END IF;
*/

SET FL_CONTROL_REGS = (
  SELECT SUM(flag)
  FROM UNNEST([
    FLG_COMSALES /*,
    FLG_PAYMTHS ,
    FLG_INVENT  ,
    FLG_PLNVTA  ,
    FLG_ACORT   ,
    FLG_ADJINV  ,
    FLG_ORDERS  */
  ]) AS flag
);
-----------------------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------------------

-- Ejecución condicional de la consulta principal
IF FL_INSUMO = 1 AND FL_CONTROL_REGS = 1 THEN
	IF FL_BASE=0 THEN 
		IF FL_PROCESO = 1 THEN
			BEGIN
				BEGIN
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300`('REPROCESO',  CURRENT_DATE('America/Lima')-1);
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_R300: ' || ERROR.message;
					RETURN;
				END;

				BEGIN 
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300_Ejecutivo`();
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_R300_Ejecutivo: ' || ERROR.message;
					RETURN;
				END;

				BEGIN
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300_Complemento`('REPROCESO',  CURRENT_DATE('America/Lima')-1);
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_R300_Complemento: ' || ERROR.message;
					RETURN;
				END;
					
				SET RS_LOG = 'ÉXITO: sp_process_R300, sp_process_R300_Ejecutivo, sp_process_R300_Complemento EJECUTADO';

			-- EXCEPTION WHEN ERROR THEN
			-- -- Si ocurre un error en el bloque BEGIN/END, la variable especial $error
			-- -- contiene el mensaje. Lo asignamos a RS_LOG.
			-- 	SET RS_LOG = 'ERROR al ejecutar STORED PROCEDURE: ' || ERROR;
			END;
			
			INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
			(FECHA_PROCESO, FECHA, AREA, PAIS, TIPO, DESCRIPCION, LOG, TABLA)
			VALUES (LOG_FECHA, LOG_DATE, AREA, PAIS, TIPO, DESCRIPCION, RS_LOG, TABLA);		

		ELSE 
			BEGIN
				BEGIN	
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300`('FULL', CURRENT_DATE('America/Lima')-730);
				EXCEPTION WHEN ERROR THEN 
					SET RS_LOG = 'Error en sp_process_R300: ' || ERROR.message;
						RETURN;
				END;

				BEGIN
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300_Ejecutivo`();
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_R300_Ejecutivo: ' || ERROR.message;
					RETURN;
				END;

				BEGIN
					CALL `tot-corp-comer-sbx.tot_bi_pe_r300_prd.sp_process_R300_Complemento`('FULL',  CURRENT_DATE('America/Lima')-730);
				EXCEPTION WHEN ERROR THEN
					SET RS_LOG = 'Error en sp_process_R300_Complemento: ' || ERROR.message;
					RETURN;
				END;

				SET RS_LOG = 'ÉXITO: sp_process_R300 FULL, sp_process_R300_Ejecutivo, sp_process_R300_Complemento FULL EJECUTADO';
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