BEGIN

 
DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO` WHERE ID_DIAANALISIS = date_ini;

INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO`

--DECLARE DATE_INI DATE;

--SET DATE_INI = '2025-09-01';

--CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO` PARTITION BY ID_DIAANALISIS AS


WITH precio_regular as (

  SELECT FECHA_PROCESO,
    PRD_LVL_CHILD as ID_SKU,
    PRC_PRICE as RAW_PRECIOREG 
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CHLMPVE2` mpv
  WHERE ORG_LVL_CHILD   = 0
   AND PRD_UPC         = 0
   AND PRC_BOOK_NUMBER = 1
   AND FECHA_PROCESO = DATE_SUB(date_ini, INTERVAL 1 DAY)
 
),

precio_vigente as (

  SELECT LAST_EXE_DATE,
    PRD_LVL_CHILD as id_sku,
    ORG_LVL_CHILD as ID_LOCALFISICO,
    PRC_TYPE,
    PRC_PROMO_LEVEL,
    PRC_PRICE AS RAW_PRECIOVIG,
    RANK() OVER (PARTITION BY PRD_LVL_CHILD, ORG_LVL_CHILD ORDER BY LAST_EXE_DATE DESC) AS LAST_UPDATED
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CHLPRCE2` tb01
  WHERE LAST_EXE_DATE <= DATE_SUB(date_ini, INTERVAL 1 DAY)
  QUALIFY LAST_UPDATED = 1

), 

prc_type as (
    
    SELECT DISTINCT PRC_TYPE, PRC_TYPE_NAME, PRC_TYPE_AVAIL
    FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRCTYPEE` 
    WHERE FECHA_PROCESO = DATE_SUB(date_ini, INTERVAL 1 DAY)
),

Base AS (
  
  SELECT
  DISTINCT
  re.FECHA_PROCESO
  ,DATE_INI AS ID_DIAANALISIS
  ,vg.ID_LOCALFISICO
  ,lo.COD_LOCALFISICO
  ,lo.DESC_LOCALFISICO
  ,sku.COD_DIVISION
  ,re.ID_SKU
  ,sku.COD_SKU
  ,sku.DESC_SKU
  ,sku.COD_EAN
  ,CAST(vg.RAW_PRECIOVIG AS FLOAT64) AS PRECIOVIG
  ,CAST(vg.Prc_Type AS INT64) as COD_TIPO_PRIORIDAD
  ,Typ.Prc_Type_Name AS DESC_TIPO_PRIORIDAD
  ,CAST(vg.Prc_Promo_Level AS INT64) as COD_TIPO_SUBPRIORIDAD
  ,Pmo.PRC_PROMO_DESC as DESC_TIPO_SUBPRIORIDAD
  ,CASE WHEN re.RAW_PRECIOREG IS NULL AND CAST(vg.PRC_TYPE AS STRING) = "1" AND vg.RAW_PRECIOVIG IS NOT NULL 
    THEN CAST(vg.RAW_PRECIOVIG AS FLOAT64)
  ELSE CAST(re.RAW_PRECIOREG AS FLOAT64) END AS PRECIOREG
  --FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_PRECIO` pr
  FROM precio_regular re
--    on pr.id_sku = re.id_sku
  LEFT JOIN precio_vigente vg
    ON re.ID_SKU = vg.ID_SKU
--    and pr.ID_LOCALFISICO = vg.ID_LOCALFISICO
  LEFT JOIN prc_type typ
    ON Typ.PRC_TYPE = vg.PRC_TYPE
  LEFT JOIN `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRCPMOEE` pmo
    ON pmo.PRC_PROMO_LEVEL= vg.PRC_PROMO_LEVEL
  LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO` lo
    ON lo.ID_LOCALFISICO = vg.ID_LOCALFISICO
  LEFT JOIN `tot-corp-comer-sbx.ic_tottus_pe.svw_atrb_sku` sku
    ON sku.ID_SKU = vg.ID_SKU
  WHERE re.FECHA_PROCESO = DATE_SUB(date_ini, INTERVAL 1 DAY)

)
  SELECT * FROM Base;
--  WHERE ID_SKU = 91925926
--  AND COD_LOCALFISICO = 474

END