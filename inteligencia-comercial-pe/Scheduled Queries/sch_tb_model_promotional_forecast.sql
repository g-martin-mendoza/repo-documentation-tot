DECLARE DATE_INI, DATE_END DATE;
DECLARE SEMANA_INI, SEMANA_END NUMERIC;

SET DATE_END = CURRENT_DATE('America/Lima') - 1;
SET DATE_INI = DATE_ADD(DATE_END, INTERVAL - 30 DAY);

SET SEMANA_INI = (SELECT id_semanacanalisis FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` WHERE ID_DIAANALISIS = DATE_INI);
SET SEMANA_END = (SELECT id_semanacanalisis FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` WHERE ID_DIAANALISIS = DATE_END);

--SELECT DATE_INI, DATE_END, SEMANA_INI, SEMANA_END;

DELETE FROM tot-corp-comer-sbx.ic_raw_analytics.tb_input_promotional_forecast WHERE semana BETWEEN SEMANA_INI AND SEMANA_END;

INSERT INTO tot-corp-comer-sbx.ic_raw_analytics.tb_input_promotional_forecast 

WITH skus_filter AS (
  SELECT 
    sku.id_sku,
    sku.cod_sku,
    scl.cod_subclase, 
    sku.desc_sku
  FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_PRO_SKU` sku
  INNER JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_PRO_SUBCLASE` scl
    ON sku.id_subclase = scl.id_subclase
),

local_filter AS (
  SELECT 
    COD_LOCALFISICO AS cod_local, 
    ID_LOCALFISICO, 
    COD_LOCALFISICO
  FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO` lof

),

base_tx AS (
  SELECT
    tim.ID_ANOGANALISIS AS anio,
    tim.id_semanacanalisis AS semana,
    loc.cod_local AS cod_local,
    sku.cod_sku AS cod_sku,
    LEAST(CAST(SUM(vta.f_unidadesventa) AS INT64), 5) AS k,
    SUM(vta.f_unidadesventa) AS unid,
    SAFE_DIVIDE(SUM(vta.f_montoventa), SUM(vta.f_unidadesventa)) AS precio

  FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.FT_VENTA` vta
  INNER JOIN skus_filter sku
    ON vta.id_sku = sku.id_sku
  INNER JOIN local_filter loc 
    ON vta.id_localfisico = loc.ID_LOCALFISICO
  INNER JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` tim
    ON vta.id_diaventa = tim.id_diaanalisis

  WHERE vta.id_diaventa BETWEEN DATE_INI AND DATE_END
    AND vta.ID_TIPOTRANSACVENTA IN (1, 30, 3, 45, 46, 47, 48, 57, 64, 65)
    AND vta.f_unidadesventa > 0

  GROUP BY
    anio,
    semana,
    cod_local,
    sku.cod_sku,
    vta.id_diaventa,
    vta.NUM_TRANSACVENTA
),

features AS (
  SELECT
    anio,
    semana,
    cod_local,
    cod_sku,
    COUNT(*) AS total_tx,
    SUM(unid) AS unidades,
    COUNTIF(k = 1) AS tx_1_unidad,
    COUNTIF(k = 2) AS tx_2_unidades,
    COUNTIF(k >= 3) AS tx_3_mas_unidades,
    SAFE_DIVIDE(COUNTIF(k = 1), COUNT(*)) AS prop_1,
    SAFE_DIVIDE(COUNTIF(k = 2), COUNT(*)) AS prop_2,
    SAFE_DIVIDE(COUNTIF(k >= 3), COUNT(*)) AS prop_3_mas,
    AVG(k) AS k_mean,
    VAR_POP(k) AS k_var,
    SAFE_DIVIDE(SUM(precio * unid), SUM(unid)) AS precio,
    SAFE_DIVIDE(COUNTIF(k >= 2), COUNT(*)) AS p_multi,
    AVG(k) > 1.05 AS flag_promo_dist

  FROM base_tx

  GROUP BY
    anio,
    semana,
    cod_local,
    cod_sku
),

inventario AS (
  SELECT
    tim.ID_ANOGANALISIS AS anio,
    tim.id_semanacanalisis AS semana,
    loc.cod_local AS cod_local,
    sku.cod_subclase,
    sku.cod_sku,
    sku.desc_sku,
    AVG(inv.F_UNIDADESINVENTARIODISPO) AS unidades_inventario

  FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.FT_INVENTARIO` inv
  INNER JOIN skus_filter sku 
    ON inv.ID_SKU = sku.id_sku
  INNER JOIN local_filter loc 
    ON inv.ID_LOCALFISICO = loc.ID_LOCALFISICO
  INNER JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` tim
    ON inv.ID_DIAINVENTARIO = tim.id_diaanalisis

  WHERE inv.ID_DIAINVENTARIO BETWEEN DATE_INI AND DATE_END
    AND inv.F_UNIDADESINVENTARIODISPO > 0

  GROUP BY
    anio,
    semana,
    cod_local,
    sku.cod_subclase,
    sku.cod_sku,
    sku.desc_sku
)

SELECT
  f.*,
  i.cod_subclase,
  i.desc_sku,
  i.unidades_inventario

FROM features f

LEFT JOIN inventario i
  ON f.anio = i.anio
 AND f.semana = i.semana
 AND f.cod_local = i.cod_local
 AND f.cod_sku = i.cod_sku
WHERE f.semana BETWEEN SEMANA_INI AND SEMANA_END

ORDER BY
  anio,
  semana,
  cod_local,
  cod_sku