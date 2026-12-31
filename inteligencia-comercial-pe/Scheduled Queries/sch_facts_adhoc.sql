-- =============================================================================
-- ORQUESTADOR DE REPROCESO HISTÓRICO MENSUAL - COMERCIAL CORE (5 FACTS)
-- Rango: Septiembre 2025 -> Mes Actual
-- =============================================================================
DECLARE v_mes_actual DATE DEFAULT DATE '2025-09-01';
DECLARE v_mes_fin_historico DATE DEFAULT DATE_TRUNC(CURRENT_DATE('America/Lima'), MONTH);
DECLARE v_fin_mes DATE;

WHILE v_mes_actual <= v_mes_fin_historico DO

  -- Si es el mes en curso, procesa hasta el día anterior o día actual; si es mes cerrado, hasta fin de mes
  IF v_mes_actual = DATE_TRUNC(CURRENT_DATE('America/Lima'), MONTH) THEN
    SET v_fin_mes = CURRENT_DATE('America/Lima');
  ELSE
    SET v_fin_mes = LAST_DAY(v_mes_actual);
  END IF;

  -- 1. FACT APORTES
  CALL `tot-corp-comer-sbx.comercial_core.sp_fact_aportes`(v_mes_actual, v_fin_mes);

  -- 2. FACT VENTAS
  CALL `tot-corp-comer-sbx.comercial_core.sp_fact_ventas`(v_mes_actual, v_fin_mes);

  -- 3. FACT CLIENTES
  CALL `tot-corp-comer-sbx.comercial_core.sp_fact_clientes`(v_mes_actual, v_fin_mes);

  -- 4. FACT TRANSACCIONES
  CALL `tot-corp-comer-sbx.comercial_core.sp_fact_transacciones`(v_mes_actual, v_fin_mes);

  -- 5. FACT INVENTARIOS
  CALL `tot-corp-comer-sbx.comercial_core.sp_fact_inventarios`(v_mes_actual, v_fin_mes);

  -- Avanza al siguiente mes
  SET v_mes_actual = DATE_ADD(v_mes_actual, INTERVAL 1 MONTH);

END WHILE;
