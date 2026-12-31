CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.RECONOCIMIENTO_SO_J01_J02`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  svw_pe_agg_commercial_sales AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )

      )
  ,  svw_pe_agg_commercial_payment_methods AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_PAYMENT_METHODS`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )

  ,  svw_pe_lk_org_localfisico AS (SELECT *, CONCAT(COD_LOCALFISICO, ' - ' ,DESC_LOCALFISICO) AS LOCAL
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (id_mesganalisis = '202603')
      )

SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    vw_pe_unv_tot_bi_jerarquia.desc_clase  AS desc_clase,
    vw_pe_unv_tot_bi_jerarquia.desc_subclase  AS desc_subclase,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    CASE
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 912 THEN 'Fcom'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 930 THEN 'App + Web'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 935 THEN 'Linio'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 932 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 933 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 959 THEN 'Partners'
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "HB%" THEN "HB"
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "SB%" THEN "SB"
        ELSE "Tottus"
    END  AS bandera,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_qty ), 0) AS unidades_venta,
    COALESCE(SUM(svw_pe_agg_commercial_payment_methods.tran_cmr_pymt_qty ), 0) AS unidades_cmr,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_net_amt ), 0) AS monto_venta_si,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_cost_amt ), 0) AS costo_venta
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        svw_pe_agg_commercial_sales
        ON DATE(svw_pe_agg_commercial_sales.day_id) = tab_pe_base_comercial.day_id

        FULL OUTER JOIN
        svw_pe_agg_commercial_payment_methods
        ON DATE(svw_pe_agg_commercial_payment_methods.day_id) = tab_pe_base_comercial.day_id

        LEFT JOIN

      svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      svw_pe_agg_commercial_sales.day_id,
      svw_pe_agg_commercial_payment_methods.day_id
      )


      LEFT JOIN

      svw_pe_lk_org_localfisico

      ON svw_pe_lk_org_localfisico.id_localfisico =
      COALESCE(
      tab_pe_base_comercial.loc_id,
      svw_pe_agg_commercial_sales.loc_id,
      svw_pe_agg_commercial_payment_methods.loc_id
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      svw_pe_agg_commercial_sales.prod_id,
      svw_pe_agg_commercial_payment_methods.prod_id
      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis ) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division IN ('J01','J02')
AND (
    COALESCE(
    tab_pe_base_comercial.day_id,
    svw_pe_agg_commercial_sales.day_id,
    svw_pe_agg_commercial_payment_methods.day_id
    ) IS NOT NULL
    )
GROUP BY
    1,
    2,
    3,
    4,
    5,
    6,7
ORDER BY
    8 DESC;



CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.RECONOCIMIENTO_SO_J03_J08`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  svw_pe_agg_commercial_sales AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )

      )
  ,  svw_pe_agg_commercial_payment_methods AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_PAYMENT_METHODS`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )

  ,  svw_pe_lk_org_localfisico AS (SELECT *, CONCAT(COD_LOCALFISICO, ' - ' ,DESC_LOCALFISICO) AS LOCAL
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (id_mesganalisis = '202603')
      )

SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    vw_pe_unv_tot_bi_jerarquia.desc_clase  AS desc_clase,
    vw_pe_unv_tot_bi_jerarquia.desc_subclase  AS desc_subclase,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    CASE
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 912 THEN 'Fcom'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 930 THEN 'App + Web'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 935 THEN 'Linio'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 932 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 933 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 959 THEN 'Partners'
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "HB%" THEN "HB"
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "SB%" THEN "SB"
        ELSE "Tottus"
    END  AS bandera,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_qty ), 0) AS unidades_venta,
    COALESCE(SUM(svw_pe_agg_commercial_payment_methods.tran_cmr_pymt_qty ), 0) AS unidades_cmr,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_net_amt ), 0) AS monto_venta_si,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_cost_amt ), 0) AS costo_venta
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        svw_pe_agg_commercial_sales
        ON DATE(svw_pe_agg_commercial_sales.day_id) = tab_pe_base_comercial.day_id

        FULL OUTER JOIN
        svw_pe_agg_commercial_payment_methods
        ON DATE(svw_pe_agg_commercial_payment_methods.day_id) = tab_pe_base_comercial.day_id

        LEFT JOIN

      svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      svw_pe_agg_commercial_sales.day_id,
      svw_pe_agg_commercial_payment_methods.day_id
      )


      LEFT JOIN

      svw_pe_lk_org_localfisico

      ON svw_pe_lk_org_localfisico.id_localfisico =
      COALESCE(
      tab_pe_base_comercial.loc_id,
      svw_pe_agg_commercial_sales.loc_id,
      svw_pe_agg_commercial_payment_methods.loc_id
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      svw_pe_agg_commercial_sales.prod_id,
      svw_pe_agg_commercial_payment_methods.prod_id
      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis ) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division IN ('J03','J04','J05','J06','J07','J08')
AND (
    COALESCE(
    tab_pe_base_comercial.day_id,
    svw_pe_agg_commercial_sales.day_id,
    svw_pe_agg_commercial_payment_methods.day_id
    ) IS NOT NULL
    )
GROUP BY
    1,
    2,
    3,
    4,
    5,
    6,7
ORDER BY
    8 DESC;


CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.RECONOCIMIENTO_SO_J09_J12`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  svw_pe_agg_commercial_sales AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_SALES`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )

      )
  ,  svw_pe_agg_commercial_payment_methods AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_AGG_COMMERCIAL_PAYMENT_METHODS`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 1 DAY)
  )
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )

  ,  svw_pe_lk_org_localfisico AS (SELECT *, CONCAT(COD_LOCALFISICO, ' - ' ,DESC_LOCALFISICO) AS LOCAL
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (id_mesganalisis = '202603')
      )

SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    vw_pe_unv_tot_bi_jerarquia.desc_clase  AS desc_clase,
    vw_pe_unv_tot_bi_jerarquia.desc_subclase  AS desc_subclase,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    CASE
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 912 THEN 'Fcom'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 930 THEN 'App + Web'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 935 THEN 'Linio'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 932 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 933 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 959 THEN 'Partners'
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "HB%" THEN "HB"
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "SB%" THEN "SB"
        ELSE "Tottus"
    END  AS bandera,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_qty ), 0) AS unidades_venta,
    COALESCE(SUM(svw_pe_agg_commercial_payment_methods.tran_cmr_pymt_qty ), 0) AS unidades_cmr,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_net_amt ), 0) AS monto_venta_si,
    COALESCE(SUM(svw_pe_agg_commercial_sales.tran_cost_amt ), 0) AS costo_venta
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        svw_pe_agg_commercial_sales
        ON DATE(svw_pe_agg_commercial_sales.day_id) = tab_pe_base_comercial.day_id

        FULL OUTER JOIN
        svw_pe_agg_commercial_payment_methods
        ON DATE(svw_pe_agg_commercial_payment_methods.day_id) = tab_pe_base_comercial.day_id

        LEFT JOIN

      svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      svw_pe_agg_commercial_sales.day_id,
      svw_pe_agg_commercial_payment_methods.day_id
      )


      LEFT JOIN

      svw_pe_lk_org_localfisico

      ON svw_pe_lk_org_localfisico.id_localfisico =
      COALESCE(
      tab_pe_base_comercial.loc_id,
      svw_pe_agg_commercial_sales.loc_id,
      svw_pe_agg_commercial_payment_methods.loc_id
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      svw_pe_agg_commercial_sales.prod_id,
      svw_pe_agg_commercial_payment_methods.prod_id
      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis ) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division IN ('J09','J10','J11','J12')
AND (
    COALESCE(
    tab_pe_base_comercial.day_id,
    svw_pe_agg_commercial_sales.day_id,
    svw_pe_agg_commercial_payment_methods.day_id
    ) IS NOT NULL
    )
GROUP BY
    1,
    2,
    3,
    4,
    5,
    6,7
ORDER BY
    8 DESC;
	
	


CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.REBAJAS_SPF_J01_J02`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  vw_tot_bi_pe_id_promocional AS (SELECT *
          FROM `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_ID_PROMOCIONAL`
         )
  ,  svw_pe_lk_rbj_rebaja AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )
SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    svw_pe_lk_rbj_rebaja.cod_rebaja  AS cod_rebaja_pmm,
    svw_pe_lk_rbj_rebaja.desc_rebajas  AS desc_rebajas,
    svw_pe_lk_tim_diaanalisis.id_mesganalisis  AS mes_gregoriano,
        (svw_pe_lk_rbj_rebaja.fecvigdesde ) AS fecha_vig_desde,
        (svw_pe_lk_rbj_rebaja.fecvighasta ) AS fecha_vig_hasta,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_marca  AS desc_marca,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(vw_tot_bi_pe_id_promocional.UNIDADES ), 0) AS unidades
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        vw_tot_bi_pe_id_promocional
        ON DATE(vw_tot_bi_pe_id_promocional.DAY_ID) = tab_pe_base_comercial.day_id



                                                                    LEFT JOIN

                                                                  svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      vw_tot_bi_pe_id_promocional.DAY_ID
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      vw_tot_bi_pe_id_promocional.PROD_ID

      )


      LEFT JOIN

      svw_pe_lk_rbj_rebaja

      ON svw_pe_lk_rbj_rebaja.id_rebaja =
      COALESCE(
      tab_pe_base_comercial.id_rebaja,
      vw_tot_bi_pe_id_promocional.ID_REBAJA

      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division in('J01','J02')
AND (COALESCE(tab_pe_base_comercial.day_id,vw_tot_bi_pe_id_promocional.DAY_ID) IS NOT NULL)
GROUP BY
    1,2,3,4,5,6,7,8,9,10
ORDER BY  4 DESC;



CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.REBAJAS_SPF_J03_J08`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  vw_tot_bi_pe_id_promocional AS (SELECT *
          FROM `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_ID_PROMOCIONAL`
         )
  ,  svw_pe_lk_rbj_rebaja AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )
SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    svw_pe_lk_rbj_rebaja.cod_rebaja  AS cod_rebaja_pmm,
    svw_pe_lk_rbj_rebaja.desc_rebajas  AS desc_rebajas,
    svw_pe_lk_tim_diaanalisis.id_mesganalisis  AS mes_gregoriano,
        (svw_pe_lk_rbj_rebaja.fecvigdesde ) AS fecha_vig_desde,
        (svw_pe_lk_rbj_rebaja.fecvighasta ) AS fecha_vig_hasta,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_marca  AS desc_marca,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(vw_tot_bi_pe_id_promocional.UNIDADES ), 0) AS unidades
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        vw_tot_bi_pe_id_promocional
        ON DATE(vw_tot_bi_pe_id_promocional.DAY_ID) = tab_pe_base_comercial.day_id



                                                                    LEFT JOIN

                                                                  svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      vw_tot_bi_pe_id_promocional.DAY_ID
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      vw_tot_bi_pe_id_promocional.PROD_ID

      )


      LEFT JOIN

      svw_pe_lk_rbj_rebaja

      ON svw_pe_lk_rbj_rebaja.id_rebaja =
      COALESCE(
      tab_pe_base_comercial.id_rebaja,
      vw_tot_bi_pe_id_promocional.ID_REBAJA

      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division in('J03','J04','J05','J06','J07','J08')
AND (COALESCE(tab_pe_base_comercial.day_id,vw_tot_bi_pe_id_promocional.DAY_ID) IS NOT NULL)
GROUP BY
    1,2,3,4,5,6,7,8,9,10
ORDER BY  4 DESC;



CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.REBAJAS_SPF_J09_J12`
AS
WITH tab_pe_base_comercial AS (SELECT
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_semana
    ,CAST(NULL AS INT64) AS loc_code_id
    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS proveedor_id
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_procedencia
    ,CAST(NULL AS INT64) AS id_marca
    ,CAST(NULL AS STRING) AS id_vendedor
    ,CAST(NULL AS INT64) AS id_diamesganalisis
    ,CAST(NULL AS INT64) AS subdep_id
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS INT64) AS cod_localfisico
    ,CAST(NULL AS INT64) AS id_rebaja
      )
  ,  vw_tot_bi_pe_id_promocional AS (SELECT *
          FROM `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_ID_PROMOCIONAL`
         )
  ,  svw_pe_lk_rbj_rebaja AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_RBJ_REBAJA`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
      )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )
SELECT
    vw_pe_unv_tot_bi_jerarquia.cod_division  AS cod_division,
    svw_pe_lk_rbj_rebaja.cod_rebaja  AS cod_rebaja_pmm,
    svw_pe_lk_rbj_rebaja.desc_rebajas  AS desc_rebajas,
    svw_pe_lk_tim_diaanalisis.id_mesganalisis  AS mes_gregoriano,
        (svw_pe_lk_rbj_rebaja.fecvigdesde ) AS fecha_vig_desde,
        (svw_pe_lk_rbj_rebaja.fecvighasta ) AS fecha_vig_hasta,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS desc_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_marca  AS desc_marca,
        (svw_pe_lk_tim_diaanalisis.id_diaanalisis ) AS dia,
    COALESCE(SUM(vw_tot_bi_pe_id_promocional.UNIDADES ), 0) AS unidades
FROM tab_pe_base_comercial

        FULL OUTER JOIN
        vw_tot_bi_pe_id_promocional
        ON DATE(vw_tot_bi_pe_id_promocional.DAY_ID) = tab_pe_base_comercial.day_id



                                                                    LEFT JOIN

                                                                  svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_base_comercial.day_id,
      vw_tot_bi_pe_id_promocional.DAY_ID
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_base_comercial.prod_id,
      vw_tot_bi_pe_id_promocional.PROD_ID

      )


      LEFT JOIN

      svw_pe_lk_rbj_rebaja

      ON svw_pe_lk_rbj_rebaja.id_rebaja =
      COALESCE(
      tab_pe_base_comercial.id_rebaja,
      vw_tot_bi_pe_id_promocional.ID_REBAJA

      )

WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis) = '202603' 
AND vw_pe_unv_tot_bi_jerarquia.cod_division in('J09','J10','J11','J12')
AND (COALESCE(tab_pe_base_comercial.day_id,vw_tot_bi_pe_id_promocional.DAY_ID) IS NOT NULL)
GROUP BY
    1,2,3,4,5,6,7,8,9,10
ORDER BY  4 DESC;


CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.TEMPLATE_OC_RECIBO`
AS
WITH tab_pe_planificacion_base AS (SELECT
    --DISTINCT
    --calendar_dt AS day_id
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS loc_id_1
    ,CAST(NULL AS INT64) AS loc_id_2
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_sku
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_semanacanalisis
    ,CAST(NULL AS STRING) AS prod_cod
    ,CAST(NULL AS STRING) AS sub_dpto
    ,CAST(NULL AS INT64) AS sourcelocation
    ,CAST(NULL AS STRING) AS procurementcalendarid
    ,CAST(NULL AS INT64) as id_comprador
    ,CAST(NULL AS INT64) as id_proveedor
    ,CAST(NULL AS INT64) as id_marca
    ,CAST(NULL AS INT64) id_metododistribucion
    ,CAST(NULL AS INT64) idtipocancelacion
    ,CAST(NULL AS INT64) id_estadolinoc
    ,CAST(NULL AS DATE) id_diacreacion_oc
    ,CAST(NULL AS DATE) id_diaesperadarecep_oc
    ,CAST(NULL AS DATE) id_dialiberacion_oc
    ,CAST(NULL AS DATE) id_diaprimerarecep_linoc
    ,CAST(NULL AS DATE) id_diaultimarecep_linoc
    ,CAST(NULL AS STRING) tipo_instock
    ,CAST(NULL AS INT64) AS subclase_id
    ,CAST(NULL AS INT64) AS corte
    ,CAST(NULL AS INT64) AS desc_marca
    ,CAST(NULL AS INT64) AS id_metododistribucion_oc
    ,CAST(NULL AS STRING) AS prd_plu
    ,CAST(NULL AS STRING) AS calendarid
    ,CAST(NULL AS INT64) AS cod_ean
    ,CAST(NULL AS DATE) AS create_date
    ,CAST(NULL AS STRING) AS cod_proveedor_pmm
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS STRING) AS cod_localfisico
    ,CAST(NULL AS INT64) AS cod_local
    ,CAST(NULL AS INT64) AS folio
    ,CAST(NULL AS DATE) AS fecha_reparto
    ,CAST(NULL AS INT64) AS prd_lvl_child
    ,CAST(NULL AS INT64) AS prd_lvl_child_rel
    ,CAST(NULL AS INT64) AS id_tipooc

    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS cod_localfisico_origen
    ,CAST(NULL AS INT64) AS cod_localfisico_destino
    ,DATE(NULL) AS diaaprobaciontransf_day_id
    ,DATE(NULL) AS diaproctransf_day_id
    ,DATE(NULL) AS diaenviotransf_day_id
    ,DATE(NULL) AS diarecibotransf_day_id
    ,CAST(NULL AS INT64) AS origen_loc_id
    ,CAST(NULL AS INT64) AS destino_loc_id
    ,CAST(NULL AS string) AS cod_proveedor
    ,CAST(NULL AS string) AS proveedor
    --,year_month_id
    --FROM pe_tiempo.SQL_TABLE_NAME AS pe_tiempo
    --WHERE condition pe_tiempo.calendar_dt pe_tiempo.calendar_dt  endcondition
      )
  ,  svw_pe_ordenes_compra AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.tot_bi_poc_corp_dev.VW_TB_TOT_BI_PE_PLANETA_ORDENES_COMPRA`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
      )
  ,  svw_pe_lk_prv_proveedor AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRV_PROVEEDOR`
       )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )
  ,  svw_pe_lk_org_localfisico AS (SELECT *, CONCAT(COD_LOCALFISICO, ' - ' ,DESC_LOCALFISICO) AS LOCAL
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
      )
  ,  svw_pe_lk_eoc_estadolinoc AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.tot_bi_planificacion_pe_vw.svw_LK_EOC_ESTADOOC`
       )
SELECT
    svw_pe_lk_prv_proveedor.desc_proveedor  AS desc_proveedor,
    vw_pe_unv_tot_bi_jerarquia.desc_subdepartamento  AS desc_subdepartamento,
    vw_pe_unv_tot_bi_jerarquia.desc_clase  AS desc_clase,
    vw_pe_unv_tot_bi_jerarquia.desc_marca  AS desc_marca,
    svw_pe_ordenes_compra.id_mesganalisis_primera_recep  AS id_mesganalisis_primera_recep,
    CASE
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 912 THEN 'Fcom'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 930 THEN 'App + Web'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 935 THEN 'Linio'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 932 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 933 THEN 'Partners'
        WHEN svw_pe_lk_org_localfisico.COD_LOCALFISICO = 959 THEN 'Partners'
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "HB%" THEN "HB"
        WHEN UPPER(svw_pe_lk_org_localfisico.DESC_LOCALFISICO) LIKE "SB%" THEN "SB"
        ELSE "Tottus"
    END  AS bandera,
    COALESCE(SUM(svw_pe_ordenes_compra.f_recbcostoneto_linoc ), 0) AS Costo_Recibo,
    COALESCE(SUM(svw_pe_ordenes_compra.f_solccostoneto_linoc ), 0) AS Costo_Pedido
FROM tab_pe_planificacion_base

        FULL OUTER JOIN
        svw_pe_ordenes_compra

      as svw_pe_ordenes_compra
      ON DATE(svw_pe_ordenes_compra.day_id) = tab_pe_planificacion_base.day_id
      LEFT JOIN svw_pe_lk_tim_diaanalisis

      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_planificacion_base.day_id,
      svw_pe_ordenes_compra.day_id
      )


      LEFT JOIN

      svw_pe_lk_org_localfisico

      ON svw_pe_lk_org_localfisico.id_localfisico =
      COALESCE(
      tab_pe_planificacion_base.loc_id,
      svw_pe_ordenes_compra.loc_id
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_planificacion_base.prod_id,
      svw_pe_ordenes_compra.prod_id
      )


    LEFT JOIN

    svw_pe_lk_prv_proveedor

      ON svw_pe_lk_prv_proveedor.id_proveedor =

      COALESCE(
      tab_pe_planificacion_base.id_proveedor,
      svw_pe_ordenes_compra.id_proveedor
      )

      LEFT JOIN

      svw_pe_lk_eoc_estadolinoc

      ON svw_pe_lk_eoc_estadolinoc.id_estadooc =

      COALESCE(
      tab_pe_planificacion_base.id_estadolinoc,
      svw_pe_ordenes_compra.id_estadolinoc
      )


WHERE (svw_pe_ordenes_compra.id_mesganalisis_primera_recep ) = 202603 
AND (( svw_pe_lk_prv_proveedor.desc_proveedor ) NOT LIKE '%TOTTUS%' OR ( svw_pe_lk_prv_proveedor.desc_proveedor ) IS NULL)
AND ( svw_pe_lk_eoc_estadolinoc.desc_estadooc  IN ('Cancelada', 'Recepción Completa', 'Recepción Parcial'))
  AND (
    COALESCE(
    tab_pe_planificacion_base.day_id,
    svw_pe_ordenes_compra.day_id
    ) IS NOT NULL) 
GROUP BY
    1,
    2,
    3,
    4,
    5,
    6
ORDER BY
    7 DESC;


CREATE OR REPLACE TABLE `tot-corp-comer-sbx.Temporal_GM.FR_ON_WEEK_PLANNING`
AS
WITH tab_pe_planificacion_base AS (SELECT
    --DISTINCT
    --calendar_dt AS day_id
    DATE(NULL) AS day_id
    ,CAST(NULL AS STRING) AS bu_country_id
    ,CAST(NULL AS INT64) AS loc_id
    ,CAST(NULL AS INT64) AS loc_id_1
    ,CAST(NULL AS INT64) AS loc_id_2
    ,CAST(NULL AS INT64) AS prod_id
    ,CAST(NULL AS INT64) AS id_sku
    ,CAST(NULL AS INT64) AS id_mesganalisis
    ,CAST(NULL AS INT64) AS id_semanacanalisis
    ,CAST(NULL AS STRING) AS prod_cod
    ,CAST(NULL AS STRING) AS sub_dpto
    ,CAST(NULL AS INT64) AS sourcelocation
    ,CAST(NULL AS STRING) AS procurementcalendarid
    ,CAST(NULL AS INT64) as id_comprador
    ,CAST(NULL AS INT64) as id_proveedor
    ,CAST(NULL AS INT64) as id_marca
    ,CAST(NULL AS INT64) id_metododistribucion
    ,CAST(NULL AS INT64) idtipocancelacion
    ,CAST(NULL AS INT64) id_estadolinoc
    ,CAST(NULL AS DATE) id_diacreacion_oc
    ,CAST(NULL AS DATE) id_diaesperadarecep_oc
    ,CAST(NULL AS DATE) id_dialiberacion_oc
    ,CAST(NULL AS DATE) id_diaprimerarecep_linoc
    ,CAST(NULL AS DATE) id_diaultimarecep_linoc
    ,CAST(NULL AS STRING) tipo_instock
    ,CAST(NULL AS INT64) AS subclase_id
    ,CAST(NULL AS INT64) AS corte
    ,CAST(NULL AS INT64) AS desc_marca
    ,CAST(NULL AS INT64) AS id_metododistribucion_oc
    ,CAST(NULL AS STRING) AS prd_plu
    ,CAST(NULL AS STRING) AS calendarid
    ,CAST(NULL AS INT64) AS cod_ean
    ,CAST(NULL AS DATE) AS create_date
    ,CAST(NULL AS STRING) AS cod_proveedor_pmm
    ,CAST(NULL AS STRING) AS cod_sku
    ,CAST(NULL AS STRING) AS cod_localfisico
    ,CAST(NULL AS INT64) AS cod_local
    ,CAST(NULL AS INT64) AS folio
    ,CAST(NULL AS DATE) AS fecha_reparto
    ,CAST(NULL AS INT64) AS prd_lvl_child
    ,CAST(NULL AS INT64) AS prd_lvl_child_rel
    ,CAST(NULL AS INT64) AS id_tipooc

    ,CAST(NULL AS STRING) AS prod_code_id
    ,CAST(NULL AS INT64) AS cod_localfisico_origen
    ,CAST(NULL AS INT64) AS cod_localfisico_destino
    ,DATE(NULL) AS diaaprobaciontransf_day_id
    ,DATE(NULL) AS diaproctransf_day_id
    ,DATE(NULL) AS diaenviotransf_day_id
    ,DATE(NULL) AS diarecibotransf_day_id
    ,CAST(NULL AS INT64) AS origen_loc_id
    ,CAST(NULL AS INT64) AS destino_loc_id
    ,CAST(NULL AS string) AS cod_proveedor
    ,CAST(NULL AS string) AS proveedor
    --,year_month_id
    --FROM pe_tiempo.SQL_TABLE_NAME AS pe_tiempo
    --WHERE condition pe_tiempo.calendar_dt pe_tiempo.calendar_dt  endcondition
      )
  ,  svw_pe_ordenes_compra AS (SELECT * FROM (
       SELECT *
        FROM `tot-bi-corp-tottusone-prd.tot_bi_poc_corp_dev.VW_TB_TOT_BI_PE_PLANETA_ORDENES_COMPRA`
        ) t1
  WHERE
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (
  (DATE(t1.day_id) BETWEEN
  DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  AND
  LAST_DAY(DATE(CAST(SUBSTR('202603',1,4) AS INT),CAST(SUBSTR('202603',5,2) AS INT),01)
  ))
  AND DATE(t1.day_id) <= DATE_SUB(DATE(DATETIME(CURRENT_TIMESTAMP(),'America/Lima')), INTERVAL 0 DAY)
  )
      )
  ,  svw_pe_lk_prv_proveedor AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRV_PROVEEDOR`
       )
  ,  vw_pe_unv_tot_bi_jerarquia AS (SELECT a.* EXCEPT(DESC_TIPOMARCA),
      (CASE WHEN b.COD_MARCA IS NOT NULL THEN 'Propia' ELSE 'No Propia' END) AS DESC_TIPOMARCA,
      c.PESO_NETO,
      c.PESO_BRUTO
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` a
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_DE_MMPP_PE` b
        ON a.cod_marca = b.cod_marca
        LEFT JOIN `tot-bi-corp-tottusone-prd.tot_bi_comercial_pe_vw.VW_BTD_PE_SKU` c
        ON A.ID_SKU = C.ID_SKU
       )
  ,  svw_pe_lk_org_localfisico AS (SELECT *, CONCAT(COD_LOCALFISICO, ' - ' ,DESC_LOCALFISICO) AS LOCAL
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO`
       )
  ,  svw_pe_lk_tim_diaanalisis AS (SELECT *, ID_DIAANALISIS as pivot_date, "Periodo Actual" as periodo_comparacion
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS`
       WHERE id_diaanalisis >= "2020-01-01" AND
  1=1 -- no filter on 'svw_pe_lk_tim_diaanalisis.day_id'
  AND (id_mesganalisis = '202603')
      )
  ,  svw_pe_lk_eoc_estadolinoc AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.tot_bi_planificacion_pe_vw.svw_LK_EOC_ESTADOOC`
       )
  ,  svw_pe_lk_oc_tipocancelacion AS (SELECT *
        FROM `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_OC_TIPOCANCELACION`
       )
SELECT
    svw_pe_lk_prv_proveedor.desc_proveedor  AS svw_pe_lk_prv_proveedor_desc_proveedor,
    vw_pe_unv_tot_bi_jerarquia.cod_sku  AS vw_pe_unv_tot_bi_jerarquia_cod_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_sku  AS vw_pe_unv_tot_bi_jerarquia_desc_sku,
    vw_pe_unv_tot_bi_jerarquia.desc_estado  AS vw_pe_unv_tot_bi_jerarquia_desc_estado,
    vw_pe_unv_tot_bi_jerarquia.desc_marca  AS vw_pe_unv_tot_bi_jerarquia_desc_marca,
    vw_pe_unv_tot_bi_jerarquia.departamento  AS vw_pe_unv_tot_bi_jerarquia_departamento,
    vw_pe_unv_tot_bi_jerarquia.subdepartamento  AS vw_pe_unv_tot_bi_jerarquia_subdepartamento,
    vw_pe_unv_tot_bi_jerarquia.clase  AS vw_pe_unv_tot_bi_jerarquia_clase,
    vw_pe_unv_tot_bi_jerarquia.subclase  AS vw_pe_unv_tot_bi_jerarquia_subclase,
    svw_pe_ordenes_compra.num_ordencompra  AS svw_pe_ordenes_compra_num_ordencompra,
    svw_pe_lk_org_localfisico.cod_localfisico  AS svw_pe_lk_org_localfisico_cod_localfisico,
    svw_pe_lk_org_localfisico.desc_localfisico  AS svw_pe_lk_org_localfisico_desc_localfisico,
        (svw_pe_ordenes_compra.id_dialiberacion_oc ) AS svw_pe_ordenes_compra_id_dialiberacion_oc,
        (svw_pe_ordenes_compra.id_diacancelacion_linoc ) AS svw_pe_ordenes_compra_id_diacancelacion_linoc,
        (svw_pe_ordenes_compra.id_diaprimerarecep_linoc ) AS svw_pe_ordenes_compra_id_diaprimerarecep_linoc,
    COALESCE(SUM(svw_pe_ordenes_compra.f_recbcostoneto_linoc ), 0) AS svw_pe_ordenes_compra_f_recbcostoneto_linoc,
    COALESCE(SUM(svw_pe_ordenes_compra.f_unidadesrecibido ), 0) AS svw_pe_ordenes_compra_f_unidadesrecibido,
    COALESCE(SUM(svw_pe_ordenes_compra.f_unidadessolicitado ), 0) AS svw_pe_ordenes_compra_f_unidadessolicitado,
    COALESCE(SUM(svw_pe_ordenes_compra.f_solccostoneto_linoc ), 0) AS svw_pe_ordenes_compra_f_solccostoneto_linoc
FROM tab_pe_planificacion_base

        FULL OUTER JOIN
        svw_pe_ordenes_compra

      as svw_pe_ordenes_compra
      ON DATE(svw_pe_ordenes_compra.day_id) = tab_pe_planificacion_base.day_id
LEFT JOIN svw_pe_lk_tim_diaanalisis
      ON svw_pe_lk_tim_diaanalisis.pivot_date =
      COALESCE(
      tab_pe_planificacion_base.day_id,
      svw_pe_ordenes_compra.day_id
      )


      LEFT JOIN

      svw_pe_lk_org_localfisico

      ON svw_pe_lk_org_localfisico.id_localfisico =
      COALESCE(
      tab_pe_planificacion_base.loc_id,
      svw_pe_ordenes_compra.loc_id
      )


      LEFT JOIN

      vw_pe_unv_tot_bi_jerarquia

      ON vw_pe_unv_tot_bi_jerarquia.id_sku =
      COALESCE(
      tab_pe_planificacion_base.prod_id,
      svw_pe_ordenes_compra.prod_id
      )


    LEFT JOIN

    svw_pe_lk_prv_proveedor

      ON svw_pe_lk_prv_proveedor.id_proveedor =

      COALESCE(
      tab_pe_planificacion_base.id_proveedor,
      svw_pe_ordenes_compra.id_proveedor
      )

      LEFT JOIN

      svw_pe_lk_oc_tipocancelacion

      ON svw_pe_lk_oc_tipocancelacion.idtipocancelacion =

      COALESCE(
      tab_pe_planificacion_base.idtipocancelacion,
      svw_pe_ordenes_compra.idtipocancelacion
      )



      LEFT JOIN

      svw_pe_lk_eoc_estadolinoc

      ON svw_pe_lk_eoc_estadolinoc.id_estadooc =

      COALESCE(
      tab_pe_planificacion_base.id_estadolinoc,
      svw_pe_ordenes_compra.id_estadolinoc
      )


WHERE (svw_pe_lk_tim_diaanalisis.id_mesganalisis ) = '202603' 
  AND ((svw_pe_lk_oc_tipocancelacion.desc_tipocancelacion ) <> 'Error de ingreso' OR (svw_pe_lk_oc_tipocancelacion.desc_tipocancelacion ) IS NULL) 
  AND (svw_pe_lk_eoc_estadolinoc.desc_estadooc ) IN ('Cancelada', 'Liberada en Tienda', 'Recepción Completa', 'Recepción Parcial') 
  AND (COALESCE(tab_pe_planificacion_base.day_id,svw_pe_ordenes_compra.day_id) IS NOT NULL
    )
GROUP BY
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
    12,
    13,
    14,
    15
ORDER BY
    13 DESC;