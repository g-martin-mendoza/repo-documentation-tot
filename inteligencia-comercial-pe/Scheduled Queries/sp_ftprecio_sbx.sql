DECLARE date_ini DATE;

SET date_ini = CURRENT_DATE('America/Lima');

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_ft_precio`(date_ini);