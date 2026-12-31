DECLARE date_ini DATE;

SET date_ini = CURRENT_DATE('America/Lima');
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_maestra_quiebres`(date_ini);
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_dashboard_quiebres`();

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_ventas_quiebres_act_ap`(NULL,NULL);