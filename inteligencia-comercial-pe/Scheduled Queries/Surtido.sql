DECLARE PRM_FEC_INI DATE;
SET PRM_FEC_INI = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY); 
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_process_surtd`(PRM_FEC_INI);

/*
DECLARE PRM_FEC_INI DATE;

DECLARE FL_PRDAFDEE INT64;
DECLARE FL_PRDAPDEE INT64;
DECLARE FL_PRDAPHEE INT64;
DECLARE FL_PRDFXSEE INT64;
DECLARE FL_SURTIDO INT64;

DECLARE RS_LOG STRING;
DECLARE AREA STRING;
DECLARE PAIS STRING;
DECLARE TIPO STRING;
DECLARE DESCRIPCION STRING;
DECLARE TABLA STRING;



SET PRM_FEC_INI = DATE_SUB(CURRENT_DATE(), INTERVAL 1 DAY); 

SET AREA='PRD';
SET PAIS='PE';
SET TIPO='MODELO';
SET DESCRIPCION='Modelo Surtido';
SET TABLA='TB_TOT_BI_PE_SURTIDO';


SET FL_PRDAFDEE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.__TABLES__`
  WHERE table_id = 'PRDAFDEE' 
  AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -3 HOUR) ) = CURRENT_DATE()
);

SET FL_PRDAPDEE= (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.__TABLES__`
  WHERE table_id = 'PRDAPDEE' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -3 HOUR) ) = CURRENT_DATE()
);

SET FL_PRDAPHEE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.__TABLES__`
  WHERE table_id = 'PRDAPHEE' 
  AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -3 HOUR) ) = CURRENT_DATE()
);

SET FL_PRDFXSEE = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.__TABLES__`
  WHERE table_id = 'PRDFXSEE' 
  AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -3 HOUR) ) = CURRENT_DATE()
);


SET FL_SURTIDO = (
  SELECT COUNT(1) AS CHECK_MODEL
  FROM `tot-corp-comer-sbx.ic_tottus_pe.__TABLES__`
  WHERE table_id = 'TB_TOT_BI_PE_SURTIDO' 
    AND DATE( DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) ) = CURRENT_DATE()
);
-- Ejecución condicional de la consulta principal
IF FL_SURTIDO = 0 THEN
	IF FL_PRDAFDEE = 1 THEN
		IF FL_PRDAPDEE = 1 THEN 
			IF FL_PRDAPHEE = 1 THEN 
				IF FL_PRDFXSEE = 1 THEN
					--  BEGIN
					-- 	CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_process_surtd`(PRM_FEC_INI);
					-- 	SET RS_LOG = 'ÉXITO: SP_PROCESS_SURTD EJECUTADO';
					--  EXCEPTION WHEN ERROR THEN
					-- 	-- Si ocurre un error en el bloque BEGIN/END, la variable especial $error
					-- 	-- contiene el mensaje. Lo asignamos a RS_LOG.
					-- 	SET RS_LOG = 'ERROR al ejecutar STORED PROCEDURE: ' || $error.message;
          -- 	END;

          BEGIN
            DECLARE err STRING DEFAULT '';
            CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_process_surtd`(PRM_FEC_INI);
            SET RS_LOG = 'ÉXITO: SP_PROCESS_SURTD EJECUTADO';
          EXCEPTION WHEN ERROR THEN
            SET RS_LOG = 'ERROR al ejecutar SP_PROCESS_SURTD';
          END;

				ELSE 
					SET RS_LOG = 'NO SE ACTUALIZO LA TABLA PRDFXSEE';
				END IF;
			ELSE
				SET RS_LOG = 'NO SE ACTUALIZO LA TABLA PRDAPHEE';
			END IF;
		ELSE 
			SET RS_LOG = 'NO SE ACTUALIZO LA TABLA PRDAPDEE';
		END IF;
	ELSE
		SET RS_LOG =  'NO SE ACTUALIZO LA TABLA PRDAFDEE';
	END IF;
ELSE 
	 SET  RS_LOG = 'La tabla ya esta actualizada TB_TOT_BI_PE_SURTIDO';
END IF;

INSERT INTO `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query`
(
  FECHA_PROCESO, 
  FECHA,
  AREA, 
  PAIS, 
  TIPO, 
  DESCRIPCION, 
  LOG,
  TABLA
)
VALUES (
  CURRENT_DATETIME('America/Lima'),
  CURRENT_DATE('America/Lima'),
  AREA, 
  PAIS, 
  TIPO, 
  DESCRIPCION, 
  RS_LOG,
  TABLA
);
*/