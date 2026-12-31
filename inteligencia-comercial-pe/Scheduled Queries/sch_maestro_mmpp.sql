CREATE TABLE IF NOT EXISTS  `tot-corp-comer-sbx.ic_tottus_pe.LK_PRO_MARCA_PROPIA`
(
  ID_SKU INT64 OPTIONS(description="Identificador único del producto (PMM Child Level)"),
  COD_SKU STRING OPTIONS(description="Código comercial/barra del SKU"),
  DESC_SKU STRING OPTIONS(description="Descripción detallada del producto"),
  COD_MARCA STRING OPTIONS(description="Código identificador de la marca"),
  DESC_MARCA STRING OPTIONS(description="Nombre descriptivo de la marca del producto"),
  FLAG_MMPP STRING OPTIONS(description="Flag fijo ('MMPP') que identifica que el producto es Marca Propia"),
  
  -- Campos de auditoría (Metadata de control)
  PROCESO_DTTM TIMESTAMP OPTIONS(description="Fecha y hora exacta en la que se ejecutó la inserción del registro (America/Lima)"),
  PROCESO_USER STRING OPTIONS(description="Nombre de la cuenta o servicio que realizó la carga de datos"),

  -- Declaración de la llave primaria DENTRO de la lista de elementos de la tabla
  PRIMARY KEY (ID_SKU) NOT ENFORCED
)
OPTIONS(
  description="Tabla dimensional que consolida de forma diaria los SKUs correspondientes a Marcas Propias (MMPP)",
  friendly_name="Dimension de Productos Marca Propia"
);


-- 1. Limpieza de datos previa
TRUNCATE TABLE `tot-corp-comer-sbx.ic_tottus_pe.LK_PRO_MARCA_PROPIA`;

-- 2. Inserción explícita mapeando campos de negocio y campos de auditoría
INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.LK_PRO_MARCA_PROPIA` (
  ID_SKU, 
  COD_SKU, 
  DESC_SKU, 
  COD_MARCA, 
  DESC_MARCA, 
  FLAG_MMPP,
  PROCESO_DTTM,
  PROCESO_USER
)
WITH 
  -- Definición de la fecha de proceso (Ayer) centralizada
  constants AS (
    SELECT DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY) AS fecha_filtro
  ),

  catalogo AS (
    SELECT DISTINCT ATR_COD_TECH_KEY FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.BASACDEE` 
    where ATR_CODE_DESC IN ('MARCA PROPIA')
  ),

  -- Filtrado lógico de SKUs de Marcas Propias en PMM
  sku_classification AS (
    SELECT DISTINCT
      sku.Prd_Lvl_Child AS ID_SKU
    FROM 
      `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDMSTEE` AS sku
    INNER JOIN 
      `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.BASATPEE` AS atp
      ON atp.Prd_Lvl_Child = sku.Prd_Lvl_Child
    INNER JOIN catalogo cat
      ON atp.ATR_COD_TECH_KEY = cat.ATR_COD_TECH_KEY
    CROSS JOIN 
      constants AS c
    WHERE 
      sku.FECHA_PROCESO = c.fecha_filtro
      AND atp.FECHA_PROCESO = c.fecha_filtro
      --AND atp.Atr_Cod_Tech_Key IN (2002105, 2013389, 2012876)
  )

-- Selección final aplicando filtros de negocio y metadata dinámica
SELECT DISTINCT
  atr.ID_SKU, 
  atr.COD_SKU, 
  atr.DESC_SKU, 
  atr.COD_MARCA, 
  atr.DESC_MARCA, 
  'MMPP' AS FLAG_MMPP,
  CURRENT_TIMESTAMP() AS PROCESO_DTTM, -- Captura timestamp en UTC
  SESSION_USER() AS PROCESO_USER       -- Captura el correo del usuario que ejecuta
FROM 
  `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` AS atr
INNER JOIN 
  sku_classification AS sku 
  ON atr.ID_SKU = sku.ID_SKU;

