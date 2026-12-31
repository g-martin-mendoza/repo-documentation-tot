DECLARE PERIODO, MES_ANTERIOR DATE;

SET PERIODO = DATE_TRUNC(CURRENT_DATE('America/Lima') - 1, MONTH);
SET MES_ANTERIOR = DATE_SUB(PERIODO, INTERVAL 1 MONTH);

--SELECT PERIODO, MES_ANTERIOR

CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_seguimiento_mmpp` (PERIODO);
CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_seguimiento_mmpp` (MES_ANTERIOR);
