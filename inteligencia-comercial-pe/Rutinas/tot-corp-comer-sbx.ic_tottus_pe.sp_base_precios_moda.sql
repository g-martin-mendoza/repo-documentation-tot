BEGIN


--DECLARE DATE_END DATE;

--SET DATE_END = CURRENT_DATE()-1;

--CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_base_precios_moda` AS

DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_precios_moda` WHERE FECHA_PROCESO = DATE_END;

INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_base_precios_moda` 

WITH precios AS (
  SELECT
    DISTINCT
    s.COD_SKU,
    p.PRECIOVIG
  FROM `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO` p
  JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` s
    ON p.ID_SKU = s.ID_SKU
  JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` lf
    ON p.ID_LOCALFISICO = lf.ID_LOCALFISICO
  JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_DIVISION` d
    ON s.ID_DIVISION = d.ID_DIVISION
  WHERE p.ID_DIAANALISIS BETWEEN DATE_SUB(DATE_END, INTERVAL 4 WEEK) AND DATE_SUB(DATE_END, INTERVAL 1 DAY)
    AND d.COD_DIVISION IN ('J01','J02','J05','J06','J07')
    AND lf.COD_LOCALFISICO IN (
      104,105,107,110,112,113,114,115,116,117,118,119,120,122,123,124,155,156,157,158,171,175,176,177,179,190,193,194,
      310,311,313,314,315,316,317,332,335,336,337,338,350,352,356,357,358,359,371,372,375,450,451,474,139,111,121,125,142
    )
)

SELECT
  DATE_END AS FECHA_PROCESO,
  COD_SKU,
  PRECIOVIG AS PRECIOVIG_MODA,
  frecuencia
FROM (
  SELECT
    COD_SKU,
    PRECIOVIG,
    COUNT(*) AS frecuencia,
    RANK() OVER (PARTITION BY COD_SKU ORDER BY COUNT(*) DESC) AS rnk
  FROM precios
  GROUP BY COD_SKU, PRECIOVIG
)
WHERE rnk = 1
ORDER BY COD_SKU;

END