DECLARE v_fecha_proceso DATE;

SET v_fecha_proceso = CURRENT_DATE('America/Lima') - 1;

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_carga_historico_precios_comercial`(v_fecha_proceso);
