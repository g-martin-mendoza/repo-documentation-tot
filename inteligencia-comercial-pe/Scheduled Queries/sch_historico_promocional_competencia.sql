declare date_ini date;

set date_ini = current_date('America/Lima');

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_historico_promocional_competencia` (date_ini);