
DECLARE fecha_ini DATE;
DECLARE fecha_fin DATE;

SET fecha_ini = '2026-01-01';
SET fecha_fin = '2026-04-21';

WHILE fecha_ini <= fecha_fin DO

  CALL `tot-corp-comer-sbx.ic_tottus_pe.sp_base_maestra_quiebres`(fecha_ini);

  SET fecha_ini = DATE_ADD(fecha_ini, INTERVAL 1 DAY);

END WHILE;