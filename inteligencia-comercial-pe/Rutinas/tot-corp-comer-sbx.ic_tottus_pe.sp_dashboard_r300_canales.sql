BEGIN

DECLARE-- DATE_INI, 
  DATE_END DATE;

--set date_ini = '2025-01-01';

--SELECT DATE_INI, DATE_END;

--CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` PARTITION BY ID_DIAVENTA AS

DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` 
WHERE ID_DIAVENTA >= date_ini;

INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales`

--------------------------------------------
-- SECCIÓN ONLINE (TIENDA 244)
--------------------------------------------
WITH
BaseActual_Online AS (
  SELECT 
    fecha_facturacion AS ID_DIAVENTA,
    CASE WHEN pickup_id = 'CD' THEN '930' ELSE pickup_id END AS COD_LOCALFISICO,
    'ONLINE' AS CANAL,
    channel AS SUBCANAL,
    T2.ID_SUBCLASE,
    SUM(unidades) AS UNIDADES_ACT,
    SUM(venta_si) AS VENTAS_ACT
  FROM `tot-corp-ecomm-sbx.ds_venta_ecommerce.venta_facturada_pe` V
  LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` T2
    ON V.id_sku = CAST(T2.ID_SKU AS STRING)
  WHERE fecha_facturacion BETWEEN date_ini AND LAST_DAY(CURRENT_DATE('America/Lima'))
    AND id_localfisico = 244
  GROUP BY 1,2,3,4,5
),

BaseAnterior_Online AS (
  SELECT V.*, D.ID_DIAANALISIS FROM (
    SELECT
      FECHA_FACTURACION AS ID_DIAVENTA, -- Mapeamos la fecha del año pasado a la fecha actual
      CASE WHEN pickup_id = 'CD' THEN '930' ELSE pickup_id END AS COD_LOCALFISICO,
      'ONLINE' AS CANAL,
      channel AS SUBCANAL,
      T2.ID_SUBCLASE,
      SUM(unidades) AS UNIDADES_LY,
      SUM(venta_si) AS VENTAS_LY
    FROM `tot-corp-ecomm-sbx.ds_venta_ecommerce.venta_facturada_pe` V
    LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` T2
      ON V.id_sku = CAST(T2.ID_SKU AS STRING)
    WHERE (V.FECHA_FACTURACION BETWEEN DATE_SUB(CAST(date_ini AS DATE), INTERVAL 1 YEAR) 
      AND DATE_ADD(LAST_DAY(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 YEAR)), INTERVAL 1 DAY))
    AND id_localfisico = 244
    GROUP BY 1,2,3,4,5
  ) V   INNER JOIN  (
        SELECT
        ID_APADIAANALISIS,
        ID_DIAANALISIS
        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
        WHERE ID_DIAANALISIS BETWEEN CAST(date_ini AS DATE) AND DATE_ADD(CURRENT_DATE('America/Lima'), INTERVAL 100 DAY)
    ) D ON V.ID_DIAVENTA = D.ID_APADIAANALISIS
),

--------------------------------------------
-- SECCIÓN PISO (TIENDAS FÍSICAS)
--------------------------------------------
BaseActual_Piso AS (
   SELECT
    TRAN_PROCESS_DTTM AS ID_DIAVENTA,
    LF.COD_LOCALFISICO,
    'PISO' AS CANAL,
    'PISO' AS SUBCANAL,
    T2.ID_SUBCLASE,
    SUM(TRAN_QTY) AS UNIDADES_ACT,
    SUM(TRAN_NET_AMT) AS VENTAS_ACT
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` V
  LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` T2
    ON V.TRAN_PRODUCT_ID = T2.ID_SKU
  LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
    ON V.TRAN_STORE_ID = LF.ID_LOCALFISICO
  WHERE TRAN_PROCESS_DTTM BETWEEN date_ini AND LAST_DAY(CURRENT_DATE('America/Lima'))
    AND LF.ID_LOCALFISICO NOT IN (139, 244)
  GROUP BY 1,2,3,4,5
),

BaseAnterior_Piso AS (

SELECT V.*, D.ID_DIAANALISIS FROM (
   SELECT
    TRAN_PROCESS_DTTM AS ID_DIAVENTA,
    LF.COD_LOCALFISICO,
    'PISO' AS CANAL,
    'PISO' AS SUBCANAL,
    T2.ID_SUBCLASE,
    SUM(TRAN_QTY) AS UNIDADES_LY,
    SUM(TRAN_NET_AMT) AS VENTAS_LY
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` V
  LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
    ON V.TRAN_STORE_ID = LF.ID_LOCALFISICO
  LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` T2
    ON V.TRAN_PRODUCT_ID = T2.ID_SKU
  WHERE (V.TRAN_PROCESS_DTTM BETWEEN DATE_SUB(CAST(date_ini AS DATE), INTERVAL 1 YEAR) 
    AND DATE_ADD(LAST_DAY(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 YEAR)), INTERVAL 1 DAY))
  AND LF.ID_LOCALFISICO NOT IN (139, 244)
  GROUP BY 1,2,3,4,5
  ) V INNER JOIN  (
        SELECT
        ID_APADIAANALISIS,
        ID_DIAANALISIS
        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
        WHERE ID_DIAANALISIS BETWEEN CAST(date_ini AS DATE) AND DATE_ADD(CURRENT_DATE('America/Lima'), INTERVAL 100 DAY)
    ) D ON V.ID_DIAVENTA = D.ID_APADIAANALISIS
),

--------------------------------------------
-- CONSOLIDACIÓN (UNION + FULL JOIN)
--------------------------------------------
BaseConsolidada AS (
  -- Consolidación Online
  SELECT
    COALESCE(a.ID_DIAVENTA, b.ID_DIAANALISIS) AS ID_DIAVENTA,
    COALESCE(a.COD_LOCALFISICO, b.COD_LOCALFISICO, '930') AS COD_LOCALFISICO,
    COALESCE(a.CANAL, b.CANAL) AS CANAL,
    UPPER(COALESCE(a.SUBCANAL, b.SUBCANAL)) AS SUBCANAL,
    COALESCE(a.ID_SUBCLASE, b.ID_SUBCLASE) AS ID_SUBCLASE,
    COALESCE(a.UNIDADES_ACT, 0) AS UNIDADES_ACT,
    COALESCE(a.VENTAS_ACT, 0) AS VENTAS_ACT,
    COALESCE(b.UNIDADES_LY, 0) AS UNIDADES_LY,
    COALESCE(b.VENTAS_LY, 0) AS VENTAS_LY
  FROM BaseActual_Online a
  FULL OUTER JOIN BaseAnterior_Online b 
    ON a.ID_DIAVENTA = b.ID_DIAANALISIS AND a.COD_LOCALFISICO = b.COD_LOCALFISICO 
    AND a.SUBCANAL = b.SUBCANAL AND a.ID_SUBCLASE = b.ID_SUBCLASE AND a.CANAL = b.CANAL

  UNION ALL

  -- Consolidación Piso
  SELECT
    COALESCE(a.ID_DIAVENTA, b.ID_DIAANALISIS) AS ID_DIAVENTA,
    CAST(COALESCE(a.COD_LOCALFISICO, b.COD_LOCALFISICO) AS STRING) AS COD_LOCALFISICO,
    COALESCE(a.CANAL, b.CANAL) AS CANAL,
    UPPER(COALESCE(a.SUBCANAL, b.SUBCANAL)) AS SUBCANAL,
    COALESCE(a.ID_SUBCLASE, b.ID_SUBCLASE) AS ID_SUBCLASE,
    COALESCE(a.UNIDADES_ACT, 0) AS UNIDADES_ACT,
    COALESCE(a.VENTAS_ACT, 0) AS VENTAS_ACT,
    COALESCE(b.UNIDADES_LY, 0) AS UNIDADES_LY,
    COALESCE(b.VENTAS_LY, 0) AS VENTAS_LY
  FROM BaseActual_Piso a
  FULL OUTER JOIN BaseAnterior_Piso b 
    ON a.ID_DIAVENTA = b.ID_DIAANALISIS AND a.COD_LOCALFISICO = b.COD_LOCALFISICO 
    AND a.ID_SUBCLASE = b.ID_SUBCLASE AND a.CANAL = b.CANAL AND a.SUBCANAL = b.SUBCANAL
)


SELECT 
  ID_DIAVENTA,
  CANAL,
  SUBCANAL,
  COD_LOCALFISICO,
  ID_SUBCLASE,
  SUM(UNIDADES_ACT) AS UNIDADES,
  SUM(UNIDADES_LY) AS UNIDADES_AP,
  SUM(VENTAS_ACT) AS VENTAS,
  SUM(VENTAS_LY) AS VENTAS_AP
FROM BaseConsolidada A
--WHERE ID_DIAVENTA BETWEEN date_ini AND CURRENT_DATE('America/Lima')-1
GROUP BY ID_DIAVENTA,
  CANAL,
  SUBCANAL,
  COD_LOCALFISICO,
  ID_SUBCLASE;

END