DECLARE DATE_INI DATE ;
SET DATE_INI =  DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY);
--CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_ft_ventamediopago`(DATE_INI);
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_dashboard_medio_pago`();
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_dashboard_medio_pago_consolidado`();
