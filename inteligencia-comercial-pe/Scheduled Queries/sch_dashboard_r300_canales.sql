DECLARE DATE_INI DATE;

SET DATE_INI = DATE_TRUNC(CURRENT_DATE('America/Lima')-1, MONTH);

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_dashboard_r300_canales`(DATE_INI);
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_r300_canales`();




