DECLARE date_end DATE;

SET date_end = CURRENT_DATE()-1;

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_precios_moda`(date_end);