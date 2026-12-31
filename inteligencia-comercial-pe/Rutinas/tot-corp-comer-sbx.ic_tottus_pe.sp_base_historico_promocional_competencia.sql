BEGIN

DELETE FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_historico_promocional_competencia` 
WHERE FECHA = date_ini;

INSERT INTO  `tot-corp-comer-sbx.ic_tottus_pe.tb_base_historico_promocional_competencia` 


WITH SKU_MAP AS (
  SELECT DISTINCT
    CAST(COD_SKU AS STRING) AS COD_SKU,
    ID_SKU
  FROM tot-corp-comer-sbx.ic_tottus_pe.svw_atrb_sku
),

PRECIOS_ONLINE AS (
  SELECT
    P.ID_SKU,
    P.PRECIOVIG,
    P.PRECIOREG
  FROM tot-corp-comer-sbx.ic_sharing_pe.svw_FT_PRECIO P
  WHERE P.ID_DIAANALISIS = CURRENT_DATE('America/Lima')
    AND P.ID_LOCALFISICO = 114   -- Tienda Internet (COD_LOCALFISICO 912)
)

SELECT
  H.BANDERA,
  H.CAMPANA,
  H.DESC_TT,
  PO.PRECIOVIG,
  PO.PRECIOREG,
  H.DESC_COMP,
  H.PRECIO_COMP,
  H.PRECIO_COMP_ACTUAL,
  NULLIF(H.PRECIO_COMP_ACTUAL, 9999876)                              AS PRECIO_COMP_LIMPIO,
  ROUND(PO.PRECIOVIG - NULLIF(H.PRECIO_COMP_ACTUAL, 9999876), 2)    AS DIF_PRECIO,
  ROUND(
    SAFE_DIVIDE(
      PO.PRECIOVIG - NULLIF(H.PRECIO_COMP_ACTUAL, 9999876),
      NULLIF(H.PRECIO_COMP_ACTUAL, 9999876)
    ) * 100, 1
  )                                                                  AS VAR_PCT_PRECIO,
  CASE
    WHEN NULLIF(H.PRECIO_COMP_ACTUAL, 9999876) IS NULL        THEN 'SIN PRECIO COMP'
    WHEN PO.PRECIOVIG IS NULL                                 THEN 'SIN PRECIO TT'
    WHEN PO.PRECIOVIG < NULLIF(H.PRECIO_COMP_ACTUAL, 9999876) THEN 'TOTTUS MÁS BARATO'
    WHEN PO.PRECIOVIG > NULLIF(H.PRECIO_COMP_ACTUAL, 9999876) THEN 'TOTTUS MÁS CARO'
    ELSE 'PRECIO IGUAL'
  END                                                                AS POSICION_PRECIO,
  H.COD_SKU,
  SK.ID_SKU,
  H.FECHA

FROM `tot-corp-comer-sbx.ic_dataentry.de_base_historica_promocional_competencia` H

LEFT JOIN SKU_MAP SK
  ON CAST(H.COD_SKU AS STRING) = SK.COD_SKU

LEFT JOIN PRECIOS_ONLINE PO
  ON SK.ID_SKU = PO.ID_SKU

WHERE H.FECHA = DATE_INI
  AND H.COD_SKU <> '0'
  AND H.COD_SKU IS NOT NULL

ORDER BY
  H.BANDERA,
  VAR_PCT_PRECIO DESC ;

END