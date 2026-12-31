DECLARE HORA_PE INT64;

SET HORA_PE=EXTRACT(HOUR FROM CURRENT_DATETIME('America/Lima'));

IF HORA_PE>=7 AND HORA_PE<=12 THEN


  TRUNCATE TABLE `tot-corp-comer-sbx.tot_bi_comercial_dev.dependencias_r300`;

  INSERT INTO `tot-corp-comer-sbx.tot_bi_comercial_dev.dependencias_r300`
  SELECT table_id,DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) fecha_hora_carga_pe
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.__TABLES__`
  WHERE table_id in ('AGG_COMMERCIAL_SALES','AGG_ADJUST_INVENTORY','AGG_COMMERCIAL_PAYMENT_METHODS','AGG_PURCHASE_PROV','FT_INVENTARIO','FT_ACORTAMIENTO')
  UNION ALL
  SELECT table_id,DATETIME_ADD(DATETIME(TIMESTAMP_MILLIS(last_modified_time)), INTERVAL -5 HOUR) fecha_hora_carga_pe
  FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.__TABLES__`
  WHERE table_id = 'FT_PLAN_VENTA_ACC'
  ORDER BY TABLE_ID DESC;

END IF;