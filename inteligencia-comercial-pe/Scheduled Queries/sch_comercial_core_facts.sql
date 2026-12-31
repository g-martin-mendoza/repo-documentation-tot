DECLARE DATE_INI DATE; 
DECLARE DATE_END DATE;

SET DATE_END = CURRENT_DATE('America/Lima') - 1;
SET DATE_INI = DATE_SUB(DATE_END, INTERVAL 7 DAY);

--SELECT DATE_INI, DATE_END;

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_inventarios`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_ventas`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_clientes`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_transacciones`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_aportes`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_plan_venta`(
  DATE_INI,
  DATE_END
);

CALL `tot-corp-comer-sbx.marca_propia.sp_scorecard_mp`(
  DATE_INI,
  DATE_END
);


CALL `tot-corp-comer-sbx.marca_propia.sp_reporte_lanzamientos_mp`(NULL, NULL);

CALL `tot-corp-comer-sbx.comercial_core.sp_fact_campaneros_sku` (DATE_END, DATE_END);
