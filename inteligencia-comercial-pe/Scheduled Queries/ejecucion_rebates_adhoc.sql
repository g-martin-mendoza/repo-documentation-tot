DECLARE fecha_actual DATE;
DECLARE fecha_fin DATE;
 
SET fecha_actual = '2024-01-01';
SET fecha_fin = '2026-07-01';
 
WHILE fecha_actual <= fecha_fin DO
 
  CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_modelo_rebates`(date_ini);
  CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_dashboard_modelo_rebates`(date_ini);
  CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_modelo_rebates`(date_ini);
 
  -- avanzar un día
  SET fecha_actual = DATE_ADD(fecha_actual, INTERVAL 1 MONTH);
 
  SELECT fecha_actual;
 
END WHILE;