DECLARE date_ini DATE ;

SET date_ini = CURRENT_DATE('America/Lima')-1;

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_seguimiento_vxv`(date_ini);