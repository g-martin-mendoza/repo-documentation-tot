BEGIN
DECLARE FEC_PROCESO DATE;

SET FEC_PROCESO = DATE(DATE_SUB(CURRENT_DATE(), INTERVAL 1 DAY))
/*SET FEC_PROCESO = '2024-12-16'*/
;


CREATE OR REPLACE TABLE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_REPORTE_PLANOGRAMA_LOOKER` AS
WITH
Q_PLANIGRAMA AS
(
  SELECT
    str_number AS COD_LOCALFISICO,    
    pog_name AS Planograma,
    prod_id AS SKU,
    pog_pos_desc30 AS Desc_30,
    pog_pos_locationid AS Ubicacion,
    pog_pos_vfacings AS VFacings,
    pog_pos_hfacings AS HFacings,
    pog_pos_dfacings AS DFacings,
    pog_pos_capacity AS Capacity,
    pog_pos_capacityunrestricted AS Capacity_Unrestricted,
    pog_pfix_segment AS Cuerpo,
    pog_fix_locationid AS Bandeja,
    pog_fix_name AS fix_name
  FROM
    `tot-bi-corp-datalake-prd.raw_tot_bi_pe_itx_prd_dms.STG_TOT_REPLN_GCP`
  WHERE
    DATE(FECHA_PROCESO) = FEC_PROCESO
),
Q_CASEPACK AS
(
  SELECT
    ID_CASEPACK,
    ID_SKU,
    ID_PROVEEDOR,
    F_CANT,
    FLAG_PRIMARIO,
    F_COSTOEMPAQUE,
    ROW_NUMBER() OVER(Partition by ID_SKU,FLAG_PRIMARIO ORDER BY ID_CASEPACK DESC) AS Nro
  FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_CPK_CASEPACK`
  WHERE ID_SKU IS NOT NULL AND F_CANT IS NOT NULL AND  FLAG_PRIMARIO = 'T'
)
SELECT
  FEC_PROCESO AS day_id,
  A.planograma,
  SK.id_sku as prod_id,
  L.id_localfisico as loc_id,
  C.id_casepack as casepack_id,
  A.cuerpo,
  A.bandeja,
  A.ubicacion,
  A.vfacings,
  A.hfacings,
  A.dfacings,
  A.desc_30,
  A.capacity,
  A.capacity_unrestricted,
  A.fix_name,
  CT.orden_sub_cluster      
FROM Q_PLANIGRAMA A
INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` SK ON SK.COD_SKU=A.SKU
INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L ON L.COD_LOCALFISICO = A.COD_LOCALFISICO
INNER JOIN `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_CLUSTERIZACIONTIENDAS` CT ON CT.CODIGO_TIENDA= L.COD_LOCALFISICO
LEFT JOIN Q_CASEPACK C ON C.ID_SKU = SK.ID_SKU AND Nro = 1
;
END