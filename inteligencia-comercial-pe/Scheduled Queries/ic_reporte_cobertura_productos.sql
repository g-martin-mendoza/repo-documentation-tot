DECLARE FECHA_I DATE;

SET FECHA_I = CURRENT_DATE()-1;


CALL `tot-corp-comer-sbx.Temporal.sp_reporte_cobertura`(FECHA_I);