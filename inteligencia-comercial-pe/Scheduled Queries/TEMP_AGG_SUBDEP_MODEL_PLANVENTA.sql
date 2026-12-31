CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_ADJUST_INVENTORY_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
 SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id
      ,SUM(F_BAJAS)                AS F_BAJAS
      ,SUM(F_F2C)                  AS F_F2C
      ,SUM(F_MERMA_DESCONOCIDA)    AS F_MERMA_DESCONOCIDA
      ,SUM(F_REVAL)                AS F_REVAL
      ,SUM(F_UNIDADESBAJAS)        AS F_UNIDADESBAJAS
      ,SUM(F_UNIDAD_DESCONOCIDA)   AS F_UNIDAD_DESCONOCIDA
      ,SUM(F_BONIF)                AS F_BONIF
      ,SUM(F_AJUSTEINVFISICO)      AS F_AJUSTEINVFISICO
  FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_ADJUST_INVENTORY` a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  WHERE a.prod_id = b.id_sku
  GROUP BY a.day_id,a.loc_id,b.id_supdepartamento;


CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_COMMERCIAL_SALES_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id
      ,SUM(TRAN_TOTAL_AMT)        TRAN_TOTAL_AMT
      ,SUM(TRAN_QTY)              TRAN_QTY
      ,SUM(TRAN_DISC_AMT)         TRAN_DISC_AMT
      ,SUM(TRAN_TOTAL_TAX_AMT)    TRAN_TOTAL_TAX_AMT
      ,SUM(TRAN_NET_AMT)          TRAN_NET_AMT
      ,SUM(TRAN_COST_AMT)         TRAN_COST_AMT
      ,SUM(TRAN_COST_PURCH_AMT)   TRAN_COST_PURCH_AMT
   FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES` a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  WHERE a.prod_id = b.id_sku
  GROUP BY a.day_id,a.loc_id,b.id_supdepartamento;

/*
CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id
,SUM(TRAN_CASH_PYMT_AMT)       TRAN_CASH_PYMT_AMT
,SUM(TRAN_CASH_PYMT_NET_AMT)   TRAN_CASH_PYMT_NET_AMT
,SUM(TRAN_CASH_PYMT_QTY)       TRAN_CASH_PYMT_QTY
,SUM(TRAN_CASH_PYMT_DISC_AMT)  TRAN_CASH_PYMT_DISC_AMT
,SUM(TRAN_CASH_PYMT_TAX_AMT)   TRAN_CASH_PYMT_TAX_AMT
,SUM(TRAN_CASH_COST_AMT)       TRAN_CASH_COST_AMT
,SUM(TRAN_CMR_PYMT_AMT)        TRAN_CMR_PYMT_AMT
,SUM(TRAN_CMR_NET_AMT)         TRAN_CMR_PYMT_NET_AMT
,SUM(TRAN_CMR_PYMT_QTY)        TRAN_CMR_PYMT_QTY
,SUM(TRAN_CMR_PYMT_DISC_AMT)   TRAN_CMR_PYMT_DISC_AMT
,SUM(TRAN_CMR_PYMT_TAX_AMT)    TRAN_CMR_PYMT_TAX_AMT
,SUM(TRAN_CMR_COST_AMT)        TRAN_CMR_COST_AMT
,SUM(TRAN_OTHER_PYMT_AMT)      TRAN_OTHER_PYMT_AMT
,SUM(TRAN_OTHER_PYMT_NET_AMT)  TRAN_OTHER_PYMT_NET_AMT
,SUM(TRAN_OTHER_PYMT_QTY)      TRAN_OTHER_PYMT_QTY
,SUM(TRAN_OTHER_PYMT_DISC_AMT) TRAN_OTHER_PYMT_DISC_AMT
,SUM(TRAN_OTHER_PYMT_TAX_AMT)  TRAN_OTHER_PYMT_TAX_AMT
,SUM(TRAN_OTHER_COST_AMT)      TRAN_OTHER_COST_AMT
  FROM -- `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_PAYMENT_METHODS` a,
       `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PAYMENT_METHODS_SBX` a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  WHERE a.prod_id = b.id_sku
  GROUP BY a.day_id,a.loc_id,b.id_supdepartamento;
*/
CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT a.TRAN_PROCESS_DTTM as day_id,a.TRAN_STORE_ID as loc_id,b.id_supdepartamento as subdep_id
,SUM(TRAN_CASH_PYMT_AMT)       TRAN_CASH_PYMT_AMT
,SUM(TRAN_CASH_PYMT_NET_AMT)   TRAN_CASH_PYMT_NET_AMT
,SUM(TRAN_CASH_PYMT_QTY)       TRAN_CASH_PYMT_QTY
,SUM(TRAN_CASH_PYMT_DISC_AMT)  TRAN_CASH_PYMT_DISC_AMT
,SUM(TRAN_CASH_PYMT_TAX_AMT)   TRAN_CASH_PYMT_TAX_AMT
,SUM(TRAN_CASH_COST_AMT)       TRAN_CASH_COST_AMT
,SUM(TRAN_CMR_PYMT_AMT)        TRAN_CMR_PYMT_AMT
,SUM(TRAN_CMR_NET_AMT)         TRAN_CMR_PYMT_NET_AMT
,SUM(TRAN_CMR_PYMT_QTY)        TRAN_CMR_PYMT_QTY
,SUM(TRAN_CMR_PYMT_DISC_AMT)   TRAN_CMR_PYMT_DISC_AMT
,SUM(TRAN_CMR_PYMT_TAX_AMT)    TRAN_CMR_PYMT_TAX_AMT
--,SUM(TRAN_CMR_COST_AMT)        TRAN_CMR_COST_AMT
,SUM(TRAN_OTHER_PNT_PYMT_AMT)      TRAN_OTHER_PYMT_AMT
,SUM(TRAN_OTHER_PNT_NET_AMT)  TRAN_OTHER_PYMT_NET_AMT
,SUM(TRAN_OTHER_PNT_PYMT_QTY)      TRAN_OTHER_PYMT_QTY
,SUM(TRAN_OTHER_PNT_PYMT_DISC_AMT) TRAN_OTHER_PYMT_DISC_AMT
,SUM(TRAN_OTHER_PNT_PYMT_TAX_AMT)  TRAN_OTHER_PYMT_TAX_AMT
--,SUM(TRAN_OTHER_COST_AMT)      TRAN_OTHER_COST_AMT
  FROM -- `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_PAYMENT_METHODS` a,
       `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PAYMENT_METHODS_SBX` a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  --WHERE a.prod_id = b.id_sku
  WHERE a.TRAN_PRODUCT_ID = b.id_sku
  AND a.TRAN_PROCESS_DTTM is not null
  GROUP BY a.TRAN_PROCESS_DTTM,a.TRAN_STORE_ID,b.id_supdepartamento;

CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PURCHASE_PROV_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id,
       SUM(F_COSTOCOMPRA) AS F_COSTOCOMPRA,
       SUM(F_COSTODEVOLUCION) AS F_COSTODEVOLUCION,
       SUM(F_COSTOAJUSTERECEPCION) AS F_COSTOAJUSTERECEPCION,
       SUM(F_COSTORECIBO) AS F_COSTORECIBO,
       SUM(F_UNIDADESCOMPRA) AS F_UNIDADESCOMPRA,
       SUM(F_UNIDADESVOLUCION) AS F_UNIDADESVOLUCION,
       SUM(F_UNIDADESAJUSTERECEPCION) AS F_UNIDADESAJUSTERECEPCION,
       SUM(F_UNIDADESRECIBO) AS F_UNIDADESRECIBO,
       SUM(F_MONTORECIBO)  AS F_MONTORECIBO
  FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_PURCHASE_PROV` a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  WHERE a.prod_id = b.id_sku
  GROUP BY a.day_id,a.loc_id,b.id_supdepartamento;


CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_REBATE_SKU_SUBDEP PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id,
    SUM(F_MONTO_APERTURA)              F_MONTO_APERTURA,
    SUM(F_MONTO_ARRIENDO)              F_MONTO_ARRIENDO,
    SUM(F_MONTO_B2BCOMERCIAL)          F_MONTO_B2BCOMERCIAL,
    SUM(F_MONTO_CROSSSELLING)          F_MONTO_CROSSSELLING,
    SUM(F_MONTO_DESCUENTONODEVOLUCION) F_MONTO_DESCUENTONODEVOLUCION,
    SUM(F_MONTO_DESCUENTOS)            F_MONTO_DESCUENTOS,
    SUM(F_MONTO_OPERACIONES)           F_MONTO_OPERACIONES,
    SUM(F_MONTO_PROMOCIONAL)           F_MONTO_PROMOCIONAL,
    SUM(F_MONTO_PUBLICIDAD)            F_MONTO_PUBLICIDAD,
    SUM(F_MONTO_RAPPEL)                F_MONTO_RAPPEL,
    SUM(F_MONTO_VARIABLE)              F_MONTO_VARIABLE,
    SUM(F_MONTO_LOGISTICO)             F_MONTO_LOGISTICO,
    SUM(F_MONTO_CALIDAD)               F_MONTO_CALIDAD
    FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_REBATE_SKU`  a,
       `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
  WHERE a.prod_id = b.id_sku
  GROUP BY a.day_id,a.loc_id,b.id_supdepartamento;


CREATE OR REPLACE TABLE tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_CONTRIBUCION PARTITION BY day_id
OPTIONS (
  require_partition_filter = TRUE
)
AS
SELECT coalesce(t4.day_id,t2.day_id,t3.day_id) day_id,
       coalesce(t4.loc_id,t2.loc_id,t3.loc_id) loc_id,
       coalesce(t4.subdep_id,t2.subdep_id,t3.subdep_id) subdep_id,
       SUM(IFNULL(t3.f_montoacort,0)) f_montoacort,
       SUM((IFNULL(TRAN_NET_AMT,0) - IFNULL(TRAN_COST_AMT,0)) + IFNULL(F_BAJAS,0) + IFNULL(F_REVAL,0) + IFNULL(F_F2C,0) - IFNULL(f_montoacort,0)) as contribucion
  FROM
       (SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id
              ,SUM(TRAN_NET_AMT)          TRAN_NET_AMT
              ,SUM(TRAN_COST_AMT)         TRAN_COST_AMT
          FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES` a,
               `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
         WHERE a.prod_id = b.id_sku
         GROUP BY a.day_id,a.loc_id,b.id_supdepartamento
        ) t4 FULL OUTER JOIN
       (SELECT a.day_id,a.loc_id,b.id_supdepartamento as subdep_id
              ,SUM(F_BAJAS)                AS F_BAJAS
              ,SUM(F_F2C)                  AS F_F2C
              ,SUM(F_REVAL)                AS F_REVAL
          FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_ADJUST_INVENTORY` a,
               `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` b
         WHERE a.prod_id = b.id_sku
         GROUP BY a.day_id,a.loc_id,b.id_supdepartamento
        ) t2  ON t4.day_id = t2.day_id AND t4.loc_id = t2.loc_id AND t4.subdep_id = t2.subdep_id
      FULL OUTER JOIN
      (SELECT a.id_diaacort        day_id,
              a.id_localfisico     loc_id,
              b.id_subdepartamento subdep_id,
              SUM(a.f_montoacort)  f_montoacort
         FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_ACORTAMIENTO`  a,
              `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_CLASE` b
        WHERE a.id_clase = b.id_clase
        GROUP BY a.id_diaacort,a.id_localfisico,b.id_subdepartamento
       ) t3 ON t4.day_id = t3.day_id AND t4.loc_id = t3.loc_id AND t4.subdep_id = t3.subdep_id
GROUP BY 1,2,3;