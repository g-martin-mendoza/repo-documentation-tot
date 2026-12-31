BEGIN

  DECLARE FECHA_INI DATE;
  DECLARE FECHA_FIN DATE;

  -- las fechas ya no se recalculan: se toman de la semana que realmente está cargada en el reporte de SP1
  SET (FECHA_INI, FECHA_FIN) = (
    SELECT AS STRUCT MIN(FECHA_INICIO), MAX(FECHA_FIN_SEMANA)
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal`
  );

  TRUNCATE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal_neto`;

  INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal_neto`
  (
    FECHAPROCESO, FECHA_INICIO, FECHA_FIN_SEMANA, BANDERA,
    COD_LOCALFISICO, DESC_LOCALFISICO, COD_DIVISION, DESC_DIVISION,
    COD_SKU, DESC_SKU,
    F_MONTOVENTA, F_MONTOVENTASINIMPUESTO, F_UNIDADESVENTA,
    RESTA_MONTOVENTA, RESTA_MONTOVENTASINIMPUESTO, RESTA_UNIDADESVENTA
  )
  WITH VENTA_VOLUMEN_MANUAL AS (
    SELECT A.NUM_TRANSACVENTA
    FROM `tot-corp-comer-sbx.ic_dataentry.de_base_historica_venta_volumen` VM
    LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L
      ON CAST(VM.COD_LOCAL AS INT64) = L.COD_LOCALFISICO
    LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA` A
      ON A.ID_DIAVENTA = VM.FECHA_VENTA
      AND L.ID_LOCALFISICO = A.ID_LOCALFISICO
      AND A.ID_TERMINAL = CAST(VM.ID_TERMINAL AS INT64)
      AND A.TRX = CAST(VM.COD_TRANSACCION AS INT64)
    WHERE A.ID_DIAVENTA BETWEEN FECHA_INI AND FECHA_FIN
    AND A.ID_LOCALFISICO NOT IN (139)
    GROUP BY 1
  ),

  VOLUMEN_TICKETS AS (
    -- cada ticket individual (local+SKU+día+número de ticket) con >=50 unidades
    SELECT
      L.COD_LOCALFISICO,
      S.COD_SKU,
      V.ID_DIAVENTA,
      V.NUM_TRANSACVENTA,
      SUM(V.F_UNIDADESVENTA)          AS F_UNIDADESVENTA,
      SUM(V.F_MONTOVENTA)             AS F_MONTOVENTA,
      SUM(V.F_MONTOVENTASINIMPUESTO)  AS F_MONTOVENTASINIMPUESTO
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA` V
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L
      ON V.ID_LOCALFISICO = L.ID_LOCALFISICO
    INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` S
      ON V.ID_SKU = S.ID_SKU
    WHERE V.ID_DIAVENTA BETWEEN FECHA_INI AND FECHA_FIN
      AND V.ID_TIPOTRANSACVENTA IN (1, 30, 31)
      AND V.ID_LOCALFISICO NOT IN (139)
      AND V.NUM_TRANSACVENTA NOT IN (SELECT NUM_TRANSACVENTA FROM VENTA_VOLUMEN_MANUAL)
    GROUP BY 1, 2, 3, 4
    HAVING SUM(V.F_UNIDADESVENTA) >= 50
  ),

  VOLUMEN_LOCAL_SKU AS (
    -- se suman TODOS los tickets de volumen de la semana, por local+SKU (suma total)
    SELECT
      COD_LOCALFISICO,
      COD_SKU,
      SUM(F_UNIDADESVENTA)         AS VOL_UNIDADESVENTA,
      SUM(F_MONTOVENTA)            AS VOL_MONTOVENTA,
      SUM(F_MONTOVENTASINIMPUESTO) AS VOL_MONTOVENTASINIMPUESTO
    FROM VOLUMEN_TICKETS
    GROUP BY 1, 2
  )

  SELECT
    R.FECHAPROCESO, R.FECHA_INICIO, R.FECHA_FIN_SEMANA, R.BANDERA,
    R.COD_LOCALFISICO, R.DESC_LOCALFISICO, R.COD_DIVISION, R.DESC_DIVISION,
    R.COD_SKU, R.DESC_SKU,
    R.F_MONTOVENTA, R.F_MONTOVENTASINIMPUESTO, R.F_UNIDADESVENTA,
    -- resta: suma total del reporte MENOS suma total de tickets de volumen (suma contra suma)
    CAST(R.F_MONTOVENTA            - V.VOL_MONTOVENTA            AS NUMERIC) AS RESTA_MONTOVENTA,
    CAST(R.F_MONTOVENTASINIMPUESTO - V.VOL_MONTOVENTASINIMPUESTO AS NUMERIC) AS RESTA_MONTOVENTASINIMPUESTO,
    CAST(R.F_UNIDADESVENTA         - V.VOL_UNIDADESVENTA         AS NUMERIC) AS RESTA_UNIDADESVENTA
  FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal` R
  INNER JOIN VOLUMEN_LOCAL_SKU V
    ON CAST(R.COD_LOCALFISICO AS STRING) = CAST(V.COD_LOCALFISICO AS STRING)
    AND R.COD_SKU = V.COD_SKU;

END