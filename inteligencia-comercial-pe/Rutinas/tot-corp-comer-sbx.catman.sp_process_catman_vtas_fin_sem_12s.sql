BEGIN
/* 
  Venta de fin de semana de J01, J02, J05 
  6 meses anteriores cerrados
  dias 5, 6 y 7 de la semana
*/

DECLARE FEC_PROCESO DATE;
DECLARE FECINI DATE;
DECLARE FECFIN DATE;
DECLARE FECINI_AP DATE;
DECLARE FECFIN_AP DATE;

SET FEC_PROCESO = DATE(DATE_SUB(CURRENT_DATE(), INTERVAL 1 DAY))
;

SET FECINI = ( SELECT MIN(ID_DIAANALISIS) FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
                  WHERE ID_SEMANACANALISIS = (SELECT MAX(ID_SEMANACANALISIS) FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` WHERE ID_DIAANALISIS = DATE_SUB(FEC_PROCESO, INTERVAL 84 DAY))
             );

SET FECFIN = ( SELECT MAX(ID_DIAANALISIS) FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
                  WHERE ID_SEMANACANALISIS = (SELECT MAX(ID_SEMANACANALISIS) FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` WHERE ID_DIAANALISIS = DATE_SUB(FEC_PROCESO, INTERVAL 7 DAY))
             );

CREATE OR REPLACE TABLE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_VENTAS_FINDESEMANA_12S` AS
SELECT
  A11.TRAN_PRODUCT_ID AS ID_SKU,
  A13.COD_SKU,
  A11.TRAN_STORE_ID AS ID_LOCALFISICO,
  A14.COD_LOCALFISICO,
  ROUND(SUM(IFNULL(A11.TRAN_NET_AMT,0)),2) MONTOVENTASI,
  ROUND(SUM(IFNULL(A11.TRAN_COST_AMT,0)),2) COSTOVENTA,
  ROUND(SUM(IFNULL(A11.TRAN_QTY,0)),2) UNIDADESVENTA,
  CURRENT_DATE() FECHA_CARGA
-- FROM `btot-pe-prd-dispoinformacion.tot_bi_universo.UNV_TOT_BI_PE_COMERCIAL_DETALLE` A11
FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES` A11
INNER JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS` A12 ON A11.TRAN_PROCESS_DTTM = A12.ID_DIAANALISIS
LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_LK_ATR_PRODUCTO`  A13 ON A11.TRAN_PRODUCT_ID = A13.ID_SKU
LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`  A14 ON A11.TRAN_STORE_ID = A14.ID_LOCALFISICO
WHERE
      A13.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07','J08','J09','J10','J11','J12')
  AND A12.ID_DIASEMANAANALISIS IN (5,6,7)
  AND A11.TRAN_PROCESS_DTTM BETWEEN FECINI AND FECFIN
GROUP BY
  A11.TRAN_PRODUCT_ID,
  A13.COD_SKU,
  A11.TRAN_STORE_ID,
  A14.COD_LOCALFISICO
;

END