DECLARE DATE_INI DATE;

SET DATE_INI = CURRENT_DATE('America/Lima')-1;

CALL `tot-corp-comer-sbx.Temporal_WC.sp_prueba_procedure`(date_ini);