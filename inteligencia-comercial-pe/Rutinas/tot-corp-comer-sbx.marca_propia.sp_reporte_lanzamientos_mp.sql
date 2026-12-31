BEGIN
/* =================================================================================
 * NOMBRE DEL OBJETO : tot-corp-comer-sbx.marca_propia.sp_reporte_lanzamientos_mp
 * TABLA DESTINO     : tot-corp-comer-sbx.marca_propia.tb_reporte_lanzamientos_mp
 * DOMINIO / ÁREA    : Comercial / Inteligencia Comercial & Marca Propia (Tottus Perú)
 * AUTOR             : Williams Silvestre Castañeda Sudario (Senior Data Analyst)
 * FECHA CREACIÓN    : 2026-11-15
 * ÚLTIMA MODIF.     : 2026-11-24
 * VERSIÓN ACTUAL    : v2.2.1
 * FRECUENCIA        : Diaria (Scheduled Query sugerido: 06:30 AM America/Lima, corte D-1)
 * ---------------------------------------------------------------------------------
 * HISTORIAL DE VERSIONES:
 * - v1.0.0 (2026-11-15): Creación inicial del modelo unificado de lanzamientos MP.
 * - v1.5.0 (2026-11-20): Optimización de cardinalidad (colapso de bloques MDF y MMPP
 *                        Consolidada a nivel Semana x Mes, reduciendo 97.8% de filas).
 * - v2.0.0 (2026-11-24): Estandarización a tabla productiva, automatización de ventana
 *                        móvil a ayer (D-1), inclusión de campos de auditoría y metadatos.
 * - v2.1.0 (2026-11-24): DDL separada de la carga; staging temporal; recarga idempotente
 *                        por particiones mensuales dentro de transacción; validaciones ASSERT.
 * - v2.2.0 (2026-11-24): Inclusión de 4 columnas de Categoría Influyente (*_cat_proy_*)
 *                        para medir Share por Proyecto sin Data Blending (61 columnas).
 * - v2.2.1 (2026-11-24): Corrección de partición de prorrateo agregando `cat.proyecto`
 *                        para evitar subdivisión de categoría entre proyectos que comparten
 *                        subclase (corrige casos como PIÑA PU > 100% y Detergente Líquido).
 *                        Corrección de reemplazo de mojibake en mayúsculas en `proyecto`.
 * ---------------------------------------------------------------------------------
 * CONTRATO Y USO EN LOOKER STUDIO:
 * - Para Scorecards Globales (sin filtro de proyecto) y Tabla Overview por Subclase:
 *   seguir usando `SUM(venta_total_cat_aa)` (universo completo sin traslape).
 * - Para Tabla por Proyecto o Scorecard filtrado a 1 Proyecto:
 *   usar `SUM(venta_cat_proy_aa)` y `SUM(venta_familia_aa) / SUM(venta_cat_proy_aa)`.
 *   Nota: `venta_cat_proy_aa` es exacta por proyecto individual, pero NO es aditiva
 *   en el Grand Total entre proyectos que comparten la misma subclase.
 *
 * EJECUCIÓN:
 *   -- One shot histórico (desde la fecha indicada hasta ayer):
 *   CALL `tot-corp-comer-sbx.marca_propia.sp_reporte_lanzamientos_mp`(DATE '2025-10-01', NULL);
 *   -- Scheduled Query D-1 (reconstruye únicamente el mes donde cae ayer):
 *   CALL `tot-corp-comer-sbx.marca_propia.sp_reporte_lanzamientos_mp`(NULL, NULL);
 *   -- Reproceso acotado (ej. solo Octubre 2026 para validar):
 *   CALL `tot-corp-comer-sbx.marca_propia.sp_reporte_lanzamientos_mp`(DATE '2026-10-01', DATE '2026-10-31');
 * ================================================================================= */

  -- 0. DEFINICIÓN DE VARIABLES DINÁMICAS (Por defecto corre hasta AYER en hora Lima)
  DECLARE v_fecha_fin       DATE     DEFAULT COALESCE(p_fecha_fin, DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY));
  DECLARE v_fecha_ini       DATE     DEFAULT COALESCE(
    p_fecha_ini,
    CASE WHEN p_fecha_fin IS NULL THEN DATE_TRUNC(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY), MONTH)
         ELSE DATE '2025-10-01' END
  );
  DECLARE v_fecha_ap_ini    DATE     DEFAULT DATE_SUB(v_fecha_ini, INTERVAL 1 YEAR);
  DECLARE v_fecha_ap_fin    DATE     DEFAULT DATE_SUB(v_fecha_fin, INTERVAL 1 YEAR);
  DECLARE v_fch_hora_act    DATETIME DEFAULT CURRENT_DATETIME('America/Lima');
  DECLARE v_mes_ini         DATE     DEFAULT DATE_TRUNC(v_fecha_ini, MONTH);
  DECLARE v_mes_fin         DATE     DEFAULT DATE_TRUNC(v_fecha_fin, MONTH);
  DECLARE v_version_sp      STRING   DEFAULT 'v2.2.1';

  ASSERT v_fecha_ini <= v_fecha_fin AS 'p_fecha_ini no puede ser mayor que p_fecha_fin.';

  -- =================================================================================
  -- 1. LOCALES HOMOLOGADOS POR BANDERA (TOTTUS / PU / DVD)
  -- =================================================================================
  CREATE OR REPLACE TEMP TABLE TMP_LOCAL AS
  SELECT DISTINCT
    LF.ID_LOCALFISICO AS id_localfisico,
    LF.COD_LOCALFISICO AS cod_local,
    UPPER(TRIM(LF.DESC_LOCALFISICO)) AS desc_local,
    CASE
      WHEN UPPER(TRIM(bandera)) IN ('PU', 'PRECIO UNO') THEN 'PU'
      WHEN UPPER(TRIM(bandera)) = 'TOTTUS' THEN 'TOTTUS'
      ELSE UPPER(TRIM(bandera))
    END AS bandera
  FROM `tot-bi-corp-tottusone-prd.acc_tot_bi_pe_datalake_entities_prd.STORE_LOCATION` LF
  WHERE LF.ID_LOCALFISICO NOT IN (139);

  -- =================================================================================
  -- 2. DATA ENTRY DE LANZAMIENTOS LIMPIO Y CON PARSEO RESILIENTE DE FECHA
  -- =================================================================================
  CREATE OR REPLACE TEMP TABLE TMP_LANZAMIENTOS AS
  SELECT DISTINCT
    UPPER(TRIM(l.GESTOR)) AS gestor,
    -- Saneamiento de mojibake en mayúsculas (v2.2.1: corrige ATÒN, REFORMULACIÎN, LÇCTEA, PANADERÊA)
    TRIM(REGEXP_REPLACE(
      REPLACE(
        REPLACE(
          REPLACE(
            REPLACE(
              REPLACE(
                REPLACE(UPPER(TRIM(l.PROYECTO)), 'Î', 'O'),
              '„', 'Ñ'),
            'Ç', 'A'),
          'Ê', 'I'),
        'Ò', 'U'),
      'Ô', 'Ñ'),
      r'\s+', ' '
    )) AS proyecto,
    COALESCE(
      SAFE.PARSE_DATE('%d/%m/%Y', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING))),
      SAFE.PARSE_DATE('%d/%m/%y', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING))),
      SAFE.PARSE_DATE('%Y-%m-%d', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING)))
    ) AS fecha_lanzamiento,
    DATE_TRUNC(
      COALESCE(
        SAFE.PARSE_DATE('%d/%m/%Y', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING))),
        SAFE.PARSE_DATE('%d/%m/%y', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING))),
        SAFE.PARSE_DATE('%Y-%m-%d', TRIM(CAST(l.FECHA_LANZAMIENTO AS STRING)))
      ), MONTH
    ) AS mes_lanzamiento,
    bandera_target AS bandera,
    UPPER(TRIM(l.MARCA)) AS marca_input,
    REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU AS STRING)), r'^0*(\d+)$') AS cod_sku,
    REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU_OLD AS STRING)), r'^0*(\d+)$') AS cod_sku_old,
    REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU_BENCH AS STRING)), r'^0*(\d+)$') AS cod_sku_bench,
    CASE
      WHEN REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU_OLD AS STRING)), r'^0*(\d+)$') IS NULL THEN '1. INNOVACION PURA'
      WHEN REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU AS STRING)), r'^0*(\d+)$') = REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU_OLD AS STRING)), r'^0*(\d+)$') THEN '2. RELANZAMIENTO (MISMO SKU)'
      ELSE '3. REEMPLAZO DE CODIGO'
    END AS tipo_lanzamiento,
    TRIM(REGEXP_REPLACE(REPLACE(REPLACE(UPPER(TRIM(l.DESC_SKU)), 'Ê', ' '), '„', 'Ñ'), r'\s+', ' ')) AS desc_sku_fallback,
    TRIM(REGEXP_REPLACE(REPLACE(UPPER(TRIM(l.DESC_SKU_OLD)), '„', 'Ñ'), r'\s+', ' ')) AS desc_sku_old_fallback,
    CASE WHEN UPPER(TRIM(l.DESC_SKU_BENCH)) NOT IN ('', 'NA', 'N/A', 'NO HAY  REFERENTE', 'NO HAY REFERENTE EN BANDERA PU')
      THEN TRIM(REGEXP_REPLACE(REPLACE(REPLACE(UPPER(TRIM(l.DESC_SKU_BENCH)), 'Ô', 'Ñ'), '„', 'Ñ'), r'\s+', ' '))
      ELSE NULL END AS desc_sku_bench_fallback,
    CASE WHEN UPPER(TRIM(l.MARCA_BENCH)) NOT IN ('', 'NA', 'N/A', 'NO HAY  REFERENTE', 'NO HAY REFERENTE EN BANDERA PU')
      THEN REPLACE(UPPER(TRIM(l.MARCA_BENCH)), '„', 'Ñ')
      ELSE NULL END AS marca_bench_fallback
  FROM `tot-corp-comer-sbx.marca_propia.de_lanzamientos_mmpp` l,
  UNNEST(
    CASE
      WHEN UPPER(TRIM(l.FORMATO)) = 'TOTTUS' THEN ['TOTTUS']
      WHEN UPPER(TRIM(l.FORMATO)) IN ('PRECIO UNO', 'PU') THEN ['PU']
      WHEN UPPER(TRIM(l.FORMATO)) IN ('AMBOS', 'AMBAS') THEN ['TOTTUS', 'PU']
      ELSE ['TOTTUS']
    END
  ) AS bandera_target
  WHERE REGEXP_EXTRACT(TRIM(CAST(l.COD_SKU AS STRING)), r'^0*(\d+)$') IS NOT NULL;

  -- =================================================================================
  -- 3. MAESTRO DE PRODUCTOS BLINDADO (Cruza por el número de SKU en P.SKU o P.ID_SKU)
  -- =================================================================================
  CREATE OR REPLACE TEMP TABLE TMP_PRODUCTO AS
  WITH base_atr AS (
    SELECT
      P.ID_SKU AS id_sku,
      COALESCE(
        REGEXP_EXTRACT(TRIM(CAST(P.SKU AS STRING)), r'^0*(\d+)'),
        REGEXP_EXTRACT(TRIM(CAST(P.ID_SKU AS STRING)), r'^0*(\d+)')
      ) AS cod_sku,
      UPPER(TRIM(CAST(P.SKU AS STRING))) AS desc_sku,
      P.COD_DIVISION AS cod_division,
      P.COD_DEPARTAMENTO AS cod_departamento,
      UPPER(TRIM(CAST(P.DEPARTAMENTO AS STRING))) AS departamento,
      P.COD_SUBDEPARTAMENTO AS cod_subdepartamento,
      UPPER(TRIM(CAST(P.SUBDEPARTAMENTO AS STRING))) AS subdepartamento,
      P.COD_CLASE AS cod_clase,
      UPPER(TRIM(CAST(P.CLASE AS STRING))) AS clase,
      P.COD_SUBCLASE AS cod_subclase,
      UPPER(TRIM(CAST(P.SUBCLASE AS STRING))) AS subclase,
      CASE
        WHEN P.COD_DIVISION IN ('J01', 'J02', 'J05') THEN 'FOOD'
        WHEN P.COD_DIVISION IN ('J03', 'J04', 'J06', 'J07') THEN 'PERECIBLES'
        WHEN P.COD_DIVISION IN ('J08', 'J09', 'J10', 'J11') THEN 'NONFOOD'
        ELSE NULL
      END AS macro_mundo,
      M.ID_SKU AS id_sku_mp
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.svw_LK_ATR_PRODUCTO` P
    LEFT JOIN (
      SELECT DISTINCT ID_SKU
      FROM `tot-corp-comer-sbx.ic_tottus_pe.LK_PRO_MARCA_PROPIA`
    ) M ON P.ID_SKU = M.ID_SKU
    WHERE P.COD_DIVISION IS NOT NULL
      AND SUBSTR(UPPER(TRIM(P.COD_DIVISION)), 1, 3) NOT IN ('J99', 'JSJ')
    QUALIFY ROW_NUMBER() OVER (PARTITION BY P.ID_SKU ORDER BY P.SKU) = 1
  ),
  skus_lanz AS (SELECT DISTINCT cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku IS NOT NULL),
  skus_old  AS (SELECT DISTINCT cod_sku_old AS cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku_old IS NOT NULL)
  SELECT
    b.*,
    CASE
      WHEN b.id_sku_mp IS NOT NULL OR ln.cod_sku IS NOT NULL OR lo.cod_sku IS NOT NULL THEN 'MARCA_PROPIA'
      ELSE 'MARCA_FABRICANTE'
    END AS tipo_marca
  FROM base_atr b
  LEFT JOIN skus_lanz ln ON b.cod_sku = ln.cod_sku
  LEFT JOIN skus_old  lo ON b.cod_sku = lo.cod_sku
  QUALIFY ROW_NUMBER() OVER (PARTITION BY b.cod_sku ORDER BY b.id_sku) = 1;

  -- =================================================================================
  -- 4. UNIVERSO DE SUBCLASES Y SKUS DEL CATÁLOGO + VENTAS ALINEADAS (AA y AP)
  -- =================================================================================
  CREATE OR REPLACE TEMP TABLE TMP_SUBCLASES_FOCO AS
  SELECT DISTINCT COALESCE(p_new.cod_subclase, p_old.cod_subclase, p_bench.cod_subclase) AS cod_subclase
  FROM TMP_LANZAMIENTOS l
  LEFT JOIN TMP_PRODUCTO p_new   ON l.cod_sku       = p_new.cod_sku
  LEFT JOIN TMP_PRODUCTO p_old   ON l.cod_sku_old   = p_old.cod_sku
  LEFT JOIN TMP_PRODUCTO p_bench ON l.cod_sku_bench = p_bench.cod_sku
  WHERE COALESCE(p_new.cod_subclase, p_old.cod_subclase, p_bench.cod_subclase) IS NOT NULL;

  CREATE OR REPLACE TEMP TABLE TMP_SKUS_FOCO AS
  SELECT DISTINCT cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku IS NOT NULL
  UNION DISTINCT
  SELECT DISTINCT cod_sku_old AS cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku_old IS NOT NULL
  UNION DISTINCT
  SELECT DISTINCT cod_sku_bench AS cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku_bench IS NOT NULL;

  -- Ventas Diarias (AA y AP proyectado +1 año hasta v_fecha_fin)
  CREATE OR REPLACE TEMP TABLE TMP_VENTAS_ALINEADAS AS
  SELECT
    DATE(V.TRAN_PROCESS_DTTM) AS fecha,
    L.id_localfisico,
    L.bandera,
    P.cod_sku,
    P.cod_subclase,
    P.tipo_marca,
    SUM(V.TRAN_QTY) AS unid_aa,
    SUM(V.TRAN_NET_AMT) AS venta_aa,
    0 AS unid_ap,
    0 AS venta_ap
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` V
  INNER JOIN TMP_PRODUCTO P      ON V.TRAN_PRODUCT_ID = P.id_sku
  INNER JOIN TMP_LOCAL L         ON V.TRAN_STORE_ID   = L.id_localfisico
  LEFT JOIN TMP_SUBCLASES_FOCO S ON P.cod_subclase    = S.cod_subclase
  LEFT JOIN TMP_SKUS_FOCO SF     ON P.cod_sku         = SF.cod_sku
  WHERE DATE(V.TRAN_PROCESS_DTTM) BETWEEN v_fecha_ini AND v_fecha_fin
    AND (S.cod_subclase IS NOT NULL OR SF.cod_sku IS NOT NULL)
  GROUP BY 1, 2, 3, 4, 5, 6

  UNION ALL

  SELECT
    DATE_ADD(DATE(V.TRAN_PROCESS_DTTM), INTERVAL 1 YEAR) AS fecha,
    L.id_localfisico,
    L.bandera,
    P.cod_sku,
    P.cod_subclase,
    P.tipo_marca,
    0 AS unid_aa,
    0 AS venta_aa,
    SUM(V.TRAN_QTY) AS unid_ap,
    SUM(V.TRAN_NET_AMT) AS venta_ap
  FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` V
  INNER JOIN TMP_PRODUCTO P      ON V.TRAN_PRODUCT_ID = P.id_sku
  INNER JOIN TMP_LOCAL L         ON V.TRAN_STORE_ID   = L.id_localfisico
  LEFT JOIN TMP_SUBCLASES_FOCO S ON P.cod_subclase    = S.cod_subclase
  LEFT JOIN TMP_SKUS_FOCO SF     ON P.cod_sku         = SF.cod_sku
  WHERE DATE(V.TRAN_PROCESS_DTTM) BETWEEN v_fecha_ap_ini AND v_fecha_ap_fin
    AND (S.cod_subclase IS NOT NULL OR SF.cod_sku IS NOT NULL)
  GROUP BY 1, 2, 3, 4, 5, 6;

  -- Foto de Stock Mensual (Soporta ID_DIAINVENTARIO como DATE o INT64 YYYYMMDD)
  CREATE OR REPLACE TEMP TABLE TMP_STOCK_MENSUAL AS
  WITH inv_base AS (
    SELECT
      COALESCE(
        SAFE_CAST(CAST(I.ID_DIAINVENTARIO AS STRING) AS DATE),
        SAFE.PARSE_DATE('%Y%m%d', CAST(I.ID_DIAINVENTARIO AS STRING))
      ) AS fecha_inv,
      I.ID_LOCALFISICO AS id_localfisico,
      P.cod_sku,
      COALESCE(I.F_UNIDADESINVENTARIODISPO, 0) AS stock_dispo,
      COALESCE(I.F_UNIDADESINVENTARIOCONTA, 0) AS stock_conta
    FROM `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_INVENTARIO` I
    INNER JOIN TMP_PRODUCTO P ON I.ID_SKU = P.id_sku
    INNER JOIN (SELECT DISTINCT cod_sku FROM TMP_LANZAMIENTOS) L ON P.cod_sku = L.cod_sku
    WHERE I.ID_LOCALFISICO NOT IN (139)
  ),
  max_dia_mes AS (
    SELECT
      DATE_TRUNC(fecha_inv, MONTH) AS mes,
      MAX(fecha_inv) AS fecha_snapshot
    FROM inv_base
    WHERE fecha_inv BETWEEN v_fecha_ini AND v_fecha_fin
    GROUP BY 1
  )
  SELECT
    m.mes,
    m.fecha_snapshot,
    i.id_localfisico,
    i.cod_sku,
    SUM(i.stock_dispo) AS stock_dispo_unid,
    SUM(i.stock_conta) AS stock_conta_unid
  FROM inv_base i
  INNER JOIN max_dia_mes m ON i.fecha_inv = m.fecha_snapshot
  GROUP BY 1, 2, 3, 4;

  -- =================================================================================
  -- 5. DDL DEL DESTINO. Se ejecuta una sola vez; no altera una tabla ya existente.
  -- =================================================================================
  CREATE TABLE IF NOT EXISTS `tot-corp-comer-sbx.marca_propia.tb_reporte_lanzamientos_mp`
  (
    rol_portafolio          STRING    OPTIONS(description="Segmentador técnico del universo: '1. LANZAMIENTO_MP', '2. MMPP_CONSOLIDADA', '3. MARCA_FABRICANTE'."),
    fecha                   DATE      OPTIONS(description="Fecha representativa del registro (lunes de la semana comercial)."),
    semana                  DATE      OPTIONS(description="Fecha del lunes de inicio de la semana comercial ISO (WEEK MONDAY)."),
    mes                     DATE      OPTIONS(description="Primer día del mes comercial (YYYY-MM-01). Campo de partición de la tabla."),
    bandera                 STRING    OPTIONS(description="Formato o cadena comercial: 'TOTTUS' o 'PU' (Precio Uno)."),
    id_localfisico          INT64     OPTIONS(description="Identificador interno del local físico en el Datalake."),
    cod_local               INT64     OPTIONS(description="Código comercial del local o tienda."),
    tienda                  STRING    OPTIONS(description="Nombre comercial de la tienda, 'TOTAL CADENA' o 'SIN MOVIMIENTO EN TIENDAS'."),
    gestor                  STRING    OPTIONS(description="Nombre del Gestor de Marca Propia responsable del proyecto."),
    proyecto                STRING    OPTIONS(description="Nombre homologado del proyecto de lanzamiento."),
    fecha_lanzamiento       DATE      OPTIONS(description="Fecha oficial declarada de salida al mercado del SKU."),
    mes_lanzamiento         DATE      OPTIONS(description="Primer día del mes correspondiente a la fecha de lanzamiento."),
    tipo_lanzamiento        STRING    OPTIONS(description="Tipología: '1. INNOVACION PURA', '2. RELANZAMIENTO (MISMO SKU)', '3. REEMPLAZO DE CODIGO'."),
    macro_mundo             STRING    OPTIONS(description="Agrupación macro comercial: 'FOOD', 'PERECIBLES', 'NONFOOD'."),
    departamento            STRING    OPTIONS(description="Descripción del Departamento comercial."),
    subdepartamento         STRING    OPTIONS(description="Descripción del Subdepartamento comercial."),
    clase                   STRING    OPTIONS(description="Descripción de la Clase comercial."),
    cod_subclase            STRING    OPTIONS(description="Código único de la Subclase comercial."),
    subclase                STRING    OPTIONS(description="Descripción de la Subclase comercial."),
    cod_sku                 STRING    OPTIONS(description="Código SKU del producto nuevo de Marca Propia."),
    desc_sku                STRING    OPTIONS(description="Descripción oficial del SKU nuevo de Marca Propia."),
    marca                   STRING    OPTIONS(description="Marca comercial del lanzamiento."),
    cod_sku_old             STRING    OPTIONS(description="Código SKU del producto predecesor/antiguo."),
    desc_sku_old            STRING    OPTIONS(description="Descripción del SKU predecesor/antiguo."),
    cod_sku_bench           STRING    OPTIONS(description="Código SKU del producto Benchmark referente de mercado."),
    desc_sku_bench          STRING    OPTIONS(description="Descripción del SKU Benchmark referente de mercado."),
    marca_bench             STRING    OPTIONS(description="Marca del producto Benchmark referente."),
    venta_new_aa            FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Nuevo en el Año Actual (AA)."),
    unid_new_aa             FLOAT64   OPTIONS(description="Unidades vendidas del SKU Nuevo en el Año Actual (AA)."),
    venta_new_ap            FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Nuevo en el Año Pasado (AP)."),
    unid_new_ap             FLOAT64   OPTIONS(description="Unidades vendidas del SKU Nuevo en el Año Pasado (AP)."),
    venta_old_aa            FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Predecesor en el Año Actual."),
    unid_old_aa             FLOAT64   OPTIONS(description="Unidades vendidas del SKU Predecesor en el Año Actual."),
    venta_old_ap            FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Predecesor en el Año Pasado."),
    unid_old_ap             FLOAT64   OPTIONS(description="Unidades vendidas del SKU Predecesor en el Año Pasado."),
    venta_familia_aa        FLOAT64   OPTIONS(description="Venta neta total de la Familia (Nuevo + Predecesor) en el Año Actual (S/.)."),
    unid_familia_aa         FLOAT64   OPTIONS(description="Unidades totales de la Familia (Nuevo + Predecesor) en el Año Actual."),
    venta_familia_ap        FLOAT64   OPTIONS(description="Venta neta total de la Familia (Nuevo + Predecesor) en el Año Pasado (S/.)."),
    unid_familia_ap         FLOAT64   OPTIONS(description="Unidades totales de la Familia (Nuevo + Predecesor) en el Año Pasado."),
    venta_bench_aa          FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Benchmark en el Año Actual."),
    unid_bench_aa           FLOAT64   OPTIONS(description="Unidades vendidas del SKU Benchmark en el Año Actual."),
    venta_bench_ap          FLOAT64   OPTIONS(description="Venta neta sin IGV (S/.) del SKU Benchmark en el Año Pasado."),
    unid_bench_ap           FLOAT64   OPTIONS(description="Unidades vendidas del SKU Benchmark en el Año Pasado."),
    factor_bench_compartido INT64     OPTIONS(description="Factor de SKUs que comparten el mismo Benchmark en la bandera."),
    venta_mmpp_cat_aa       FLOAT64   OPTIONS(description="Venta neta (S/.) de toda la Marca Propia en la subclase - Año Actual."),
    unid_mmpp_cat_aa        FLOAT64   OPTIONS(description="Unidades de toda la Marca Propia en la subclase - Año Actual."),
    venta_mmpp_cat_ap       FLOAT64   OPTIONS(description="Venta neta (S/.) de toda la Marca Propia en la subclase - Año Pasado."),
    unid_mmpp_cat_ap        FLOAT64   OPTIONS(description="Unidades de toda la Marca Propia en la subclase - Año Pasado."),
    venta_total_cat_aa      FLOAT64   OPTIONS(description="Venta neta total de la Subclase (MMPP + MDF) - Año Actual (S/.)."),
    unid_total_cat_aa       FLOAT64   OPTIONS(description="Unidades totales de la Subclase (MMPP + MDF) - Año Actual."),
    venta_total_cat_ap      FLOAT64   OPTIONS(description="Venta neta total de la Subclase (MMPP + MDF) - Año Pasado (S/.)."),
    unid_total_cat_ap       FLOAT64   OPTIONS(description="Unidades totales de la Subclase (MMPP + MDF) - Año Pasado."),
    stock_dispo_unid        FLOAT64   OPTIONS(description="Unidades de stock disponible para la venta al cierre del mes."),
    stock_conta_unid        FLOAT64   OPTIONS(description="Unidades de stock contable al cierre del mes."),
    fecha_corte_datos       DATE      OPTIONS(description="Fecha de corte comercial hasta la cual se extrajo la venta (por defecto Ayer: D-1)."),
    fch_hora_actualizacion  DATETIME  OPTIONS(description="Fecha y hora exacta de ejecución del proceso en zona horaria America/Lima."),
    version_proceso         STRING    OPTIONS(description="Versión vigente del Stored Procedure que generó los datos."),
    venta_cat_proy_aa       FLOAT64   OPTIONS(description="Venta neta total (S/.) de la Subclase (MMPP + MDF) prorrateada dentro de cada Proyecto para medir mercado y Share por Proyecto sin duplicar."),
    unid_cat_proy_aa        FLOAT64   OPTIONS(description="Unidades totales de la Subclase (MMPP + MDF) prorrateadas dentro de cada Proyecto para medir volumen y Share por Proyecto."),
    venta_cat_proy_ap       FLOAT64   OPTIONS(description="Venta neta total (S/.) de la Subclase (MMPP + MDF) en Año Pasado prorrateada dentro de cada Proyecto."),
    unid_cat_proy_ap        FLOAT64   OPTIONS(description="Unidades totales de la Subclase (MMPP + MDF) en Año Pasado prorrateadas dentro de cada Proyecto.")
  )
  PARTITION BY mes
  CLUSTER BY rol_portafolio, bandera, cod_subclase, cod_sku
  OPTIONS(
    description="Datamart productivo de seguimiento comercial de Lanzamientos de Marca Propia (Tottus y Precio Uno). Actualización diaria D-1.",
    labels=[("dominio", "comercial"), ("area", "marca_propia"), ("capa", "datamart"), ("estado", "productivo")]
  );

  ASSERT (
    SELECT COUNT(*) = 61
    FROM `tot-corp-comer-sbx.marca_propia.INFORMATION_SCHEMA.COLUMNS`
    WHERE table_name = 'tb_reporte_lanzamientos_mp'
  ) AS 'El esquema de destino debe conservar las 61 columnas del contrato v2.2.1.';

  -- =================================================================================
  -- 6. STAGING: resultado completo únicamente para las particiones que se reemplazarán.
  -- =================================================================================
  CREATE OR REPLACE TEMP TABLE TMP_STG_REPORTE AS

  WITH
  v_sem_tienda_sku AS (
    SELECT
      DATE_TRUNC(fecha, WEEK(MONDAY)) AS semana,
      DATE_TRUNC(fecha, MONTH) AS mes,
      id_localfisico,
      bandera,
      cod_sku,
      cod_subclase,
      tipo_marca,
      COUNT(DISTINCT CASE WHEN unid_aa > 0 THEN fecha END) AS dias_con_venta,
      SUM(unid_aa) AS unid_aa,
      SUM(venta_aa) AS venta_aa,
      SUM(unid_ap) AS unid_ap,
      SUM(venta_ap) AS venta_ap
    FROM TMP_VENTAS_ALINEADAS
    GROUP BY 1, 2, 3, 4, 5, 6, 7
  ),

  -- Total real de la Subclase (MMPP + MDF) por Semana x Mes x Bandera
  tot_subclase_sem AS (
    SELECT
      semana,
      mes,
      bandera,
      cod_subclase,
      SUM(venta_aa) AS sub_venta_total_aa,
      SUM(unid_aa)  AS sub_unid_total_aa,
      SUM(venta_ap) AS sub_venta_total_ap,
      SUM(unid_ap)  AS sub_unid_total_ap
    FROM v_sem_tienda_sku
    GROUP BY 1, 2, 3, 4
  ),

  periodos_activos AS (
    SELECT DISTINCT semana, mes FROM v_sem_tienda_sku
    UNION DISTINCT
    SELECT DISTINCT DATE_TRUNC(fecha_snapshot, WEEK(MONDAY)) AS semana, mes FROM TMP_STOCK_MENSUAL
  ),

  ultima_semana_mes AS (
    SELECT mes, MAX(semana) AS max_semana
    FROM periodos_activos
    GROUP BY 1
  ),

  skus_en_familia_lanz AS (
    SELECT DISTINCT bandera, cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku IS NOT NULL
    UNION DISTINCT
    SELECT DISTINCT bandera, cod_sku_old AS cod_sku FROM TMP_LANZAMIENTOS WHERE cod_sku_old IS NOT NULL
  ),

  cardinalidad_bench AS (
    SELECT
      bandera,
      cod_sku_bench,
      COUNT(DISTINCT cod_sku) AS cant_lanz_comparten_bench
    FROM TMP_LANZAMIENTOS
    WHERE cod_sku_bench IS NOT NULL
    GROUP BY 1, 2
  ),

  -- PRE-BASE BLOQUE 1A: Cuenta las filas activas POR PROYECTO dentro de cada Subclase
  base_lanzamientos_mov AS (
    SELECT
      '1. LANZAMIENTO_MP' AS rol_portafolio,
      cal.semana AS fecha,
      cal.semana,
      cal.mes,
      cat.bandera,
      loc.id_localfisico,
      loc.cod_local,
      loc.desc_local AS tienda,

      cat.gestor,
      cat.proyecto,
      cat.fecha_lanzamiento,
      cat.mes_lanzamiento,
      cat.tipo_lanzamiento,

      COALESCE(m_new.macro_mundo, m_old.macro_mundo, m_bench.macro_mundo) AS macro_mundo,
      COALESCE(m_new.departamento, m_old.departamento, m_bench.departamento) AS departamento,
      COALESCE(m_new.subdepartamento, m_old.subdepartamento, m_bench.subdepartamento) AS subdepartamento,
      COALESCE(m_new.clase, m_old.clase, m_bench.clase) AS clase,
      COALESCE(m_new.cod_subclase, m_old.cod_subclase, m_bench.cod_subclase) AS cod_subclase,
      COALESCE(m_new.subclase, m_old.subclase, m_bench.subclase) AS subclase,

      cat.cod_sku,
      COALESCE(m_new.desc_sku, cat.desc_sku_fallback) AS desc_sku,
      cat.marca_input AS marca,
      cat.cod_sku_old,
      CASE WHEN cat.cod_sku_old IS NOT NULL THEN COALESCE(m_old.desc_sku, cat.desc_sku_old_fallback) END AS desc_sku_old,
      cat.cod_sku_bench,
      CASE WHEN cat.cod_sku_bench IS NOT NULL THEN COALESCE(m_bench.desc_sku, cat.desc_sku_bench_fallback) END AS desc_sku_bench,
      cat.marca_bench_fallback AS marca_bench,

      CAST(COALESCE(vn.venta_aa, 0) AS FLOAT64) AS venta_new_aa,
      CAST(COALESCE(vn.unid_aa, 0)  AS FLOAT64) AS unid_new_aa,
      CAST(COALESCE(vn.venta_ap, 0) AS FLOAT64) AS venta_new_ap,
      CAST(COALESCE(vn.unid_ap, 0)  AS FLOAT64) AS unid_new_ap,

      CAST(CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_aa, 0) ELSE 0 END AS FLOAT64) AS venta_old_aa,
      CAST(CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_aa, 0)  ELSE 0 END AS FLOAT64) AS unid_old_aa,
      CAST(CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_ap, 0) ELSE 0 END AS FLOAT64) AS venta_old_ap,
      CAST(CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_ap, 0)  ELSE 0 END AS FLOAT64) AS unid_old_ap,

      CAST(COALESCE(vn.venta_aa, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_aa, 0) ELSE 0 END AS FLOAT64) AS venta_familia_aa,
      CAST(COALESCE(vn.unid_aa, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_aa, 0)  ELSE 0 END AS FLOAT64) AS unid_familia_aa,
      CAST(COALESCE(vn.venta_ap, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_ap, 0) ELSE 0 END AS FLOAT64) AS venta_familia_ap,
      CAST(COALESCE(vn.unid_ap, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_ap, 0)  ELSE 0 END AS FLOAT64) AS unid_familia_ap,

      CAST(COALESCE(vb.venta_aa, 0) AS FLOAT64) AS venta_bench_aa,
      CAST(COALESCE(vb.unid_aa, 0)  AS FLOAT64) AS unid_bench_aa,
      CAST(COALESCE(vb.venta_ap, 0) AS FLOAT64) AS venta_bench_ap,
      CAST(COALESCE(vb.unid_ap, 0)  AS FLOAT64) AS unid_bench_ap,
      COALESCE(cb.cant_lanz_comparten_bench, 1) AS factor_bench_compartido,

      CAST(COALESCE(vn.venta_aa, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_aa, 0) ELSE 0 END AS FLOAT64) AS venta_mmpp_cat_aa,
      CAST(COALESCE(vn.unid_aa, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_aa, 0)  ELSE 0 END AS FLOAT64) AS unid_mmpp_cat_aa,
      CAST(COALESCE(vn.venta_ap, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_ap, 0) ELSE 0 END AS FLOAT64) AS venta_mmpp_cat_ap,
      CAST(COALESCE(vn.unid_ap, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_ap, 0)  ELSE 0 END AS FLOAT64) AS unid_mmpp_cat_ap,

      CAST(COALESCE(vn.venta_aa, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_aa, 0) ELSE 0 END AS FLOAT64) AS venta_total_cat_aa,
      CAST(COALESCE(vn.unid_aa, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_aa, 0)  ELSE 0 END AS FLOAT64) AS unid_total_cat_aa,
      CAST(COALESCE(vn.venta_ap, 0) + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.venta_ap, 0) ELSE 0 END AS FLOAT64) AS venta_total_cat_ap,
      CAST(COALESCE(vn.unid_ap, 0)  + CASE WHEN cat.cod_sku != COALESCE(cat.cod_sku_old, '') THEN COALESCE(vo.unid_ap, 0)  ELSE 0 END AS FLOAT64) AS unid_total_cat_ap,

      CAST(CASE WHEN cal.semana = usm.max_semana THEN COALESCE(stk.stock_dispo_unid, 0) ELSE 0 END AS FLOAT64) AS stock_dispo_unid,
      CAST(CASE WHEN cal.semana = usm.max_semana THEN COALESCE(stk.stock_conta_unid, 0) ELSE 0 END AS FLOAT64) AS stock_conta_unid,

      v_fecha_fin    AS fecha_corte_datos,
      v_fch_hora_act AS fch_hora_actualizacion,
      v_version_sp   AS version_proceso,

      -- CORRECCIÓN v2.2.1: Particionado por PROYECTO para que cada proyecto reciba el 100% de su subclase influyente
      COUNT(*) OVER (
        PARTITION BY cal.semana, cal.mes, cat.bandera, COALESCE(m_new.cod_subclase, m_old.cod_subclase, m_bench.cod_subclase), cat.proyecto
      ) AS cant_filas_lanz_subclase

    FROM TMP_LANZAMIENTOS cat
    INNER JOIN TMP_LOCAL loc        ON cat.bandera = loc.bandera
    CROSS JOIN periodos_activos cal
    LEFT JOIN ultima_semana_mes usm ON cal.mes = usm.mes
    LEFT JOIN TMP_PRODUCTO m_new    ON cat.cod_sku       = m_new.cod_sku
    LEFT JOIN TMP_PRODUCTO m_old    ON cat.cod_sku_old   = m_old.cod_sku
    LEFT JOIN TMP_PRODUCTO m_bench  ON cat.cod_sku_bench = m_bench.cod_sku
    LEFT JOIN cardinalidad_bench cb ON cat.bandera = cb.bandera AND cat.cod_sku_bench = cb.cod_sku_bench
    LEFT JOIN v_sem_tienda_sku vn   ON cat.cod_sku       = vn.cod_sku AND loc.id_localfisico = vn.id_localfisico AND cal.semana = vn.semana AND cal.mes = vn.mes
    LEFT JOIN v_sem_tienda_sku vo   ON cat.cod_sku_old   = vo.cod_sku AND loc.id_localfisico = vo.id_localfisico AND cal.semana = vo.semana AND cal.mes = vo.mes
    LEFT JOIN v_sem_tienda_sku vb   ON cat.cod_sku_bench = vb.cod_sku AND loc.id_localfisico = vb.id_localfisico AND cal.semana = vb.semana AND cal.mes = vb.mes
    LEFT JOIN TMP_STOCK_MENSUAL stk ON cat.cod_sku       = stk.cod_sku AND loc.id_localfisico = stk.id_localfisico AND cal.mes = stk.mes

    WHERE COALESCE(vn.venta_aa, 0) <> 0 OR COALESCE(vn.unid_aa, 0) <> 0
       OR COALESCE(vn.venta_ap, 0) <> 0 OR COALESCE(vn.unid_ap, 0) <> 0
       OR COALESCE(vo.venta_aa, 0) <> 0 OR COALESCE(vo.unid_aa, 0) <> 0
       OR COALESCE(vo.venta_ap, 0) <> 0 OR COALESCE(vo.unid_ap, 0) <> 0
       OR COALESCE(vb.venta_aa, 0) <> 0 OR COALESCE(vb.unid_aa, 0) <> 0
       OR COALESCE(vb.venta_ap, 0) <> 0 OR COALESCE(vb.unid_ap, 0) <> 0
       OR (cal.semana = usm.max_semana AND (COALESCE(stk.stock_dispo_unid, 0) <> 0 OR COALESCE(stk.stock_conta_unid, 0) <> 0))
  ),

  -- BLOQUE 1A FINAL: Asigna las 4 columnas prorrateadas de Categoría Influyente por Proyecto
  bloque_lanzamientos_mov AS (
    SELECT
      b.* EXCEPT(cant_filas_lanz_subclase),
      CAST(SAFE_DIVIDE(COALESCE(ts.sub_venta_total_aa, 0), b.cant_filas_lanz_subclase) AS FLOAT64) AS venta_cat_proy_aa,
      CAST(SAFE_DIVIDE(COALESCE(ts.sub_unid_total_aa, 0),  b.cant_filas_lanz_subclase) AS FLOAT64) AS unid_cat_proy_aa,
      CAST(SAFE_DIVIDE(COALESCE(ts.sub_venta_total_ap, 0), b.cant_filas_lanz_subclase) AS FLOAT64) AS venta_cat_proy_ap,
      CAST(SAFE_DIVIDE(COALESCE(ts.sub_unid_total_ap, 0),  b.cant_filas_lanz_subclase) AS FLOAT64) AS unid_cat_proy_ap
    FROM base_lanzamientos_mov b
    LEFT JOIN tot_subclase_sem ts
      ON b.semana = ts.semana
     AND b.mes = ts.mes
     AND b.bandera = ts.bandera
     AND b.cod_subclase = ts.cod_subclase
  ),

  -- BLOQUE 1B: SKUS DE LANZAMIENTO SIN VENTA NI STOCK AÚN
  bloque_lanzamientos_sin_mov AS (
    SELECT
      '1. LANZAMIENTO_MP' AS rol_portafolio,
      COALESCE(cat.mes_lanzamiento, DATE_TRUNC(v_fecha_fin, MONTH)) AS fecha,
      DATE_TRUNC(COALESCE(cat.fecha_lanzamiento, v_fecha_fin), WEEK(MONDAY)) AS semana,
      COALESCE(cat.mes_lanzamiento, DATE_TRUNC(v_fecha_fin, MONTH)) AS mes,
      cat.bandera,
      CAST(NULL AS INT64) AS id_localfisico,
      CAST(NULL AS INT64) AS cod_local,
      'SIN MOVIMIENTO EN TIENDAS' AS tienda,

      cat.gestor,
      cat.proyecto,
      cat.fecha_lanzamiento,
      cat.mes_lanzamiento,
      cat.tipo_lanzamiento,

      COALESCE(m_new.macro_mundo, m_old.macro_mundo, m_bench.macro_mundo) AS macro_mundo,
      COALESCE(m_new.departamento, m_old.departamento, m_bench.departamento) AS departamento,
      COALESCE(m_new.subdepartamento, m_old.subdepartamento, m_bench.subdepartamento) AS subdepartamento,
      COALESCE(m_new.clase, m_old.clase, m_bench.clase) AS clase,
      COALESCE(m_new.cod_subclase, m_old.cod_subclase, m_bench.cod_subclase) AS cod_subclase,
      COALESCE(m_new.subclase, m_old.subclase, m_bench.subclase) AS subclase,

      cat.cod_sku,
      COALESCE(m_new.desc_sku, cat.desc_sku_fallback) AS desc_sku,
      cat.marca_input AS marca,
      cat.cod_sku_old,
      CASE WHEN cat.cod_sku_old IS NOT NULL THEN COALESCE(m_old.desc_sku, cat.desc_sku_old_fallback) END AS desc_sku_old,
      cat.cod_sku_bench,
      CASE WHEN cat.cod_sku_bench IS NOT NULL THEN COALESCE(m_bench.desc_sku, cat.desc_sku_bench_fallback) END AS desc_sku_bench,
      cat.marca_bench_fallback AS marca_bench,

      CAST(0 AS FLOAT64) AS venta_new_aa, CAST(0 AS FLOAT64) AS unid_new_aa, CAST(0 AS FLOAT64) AS venta_new_ap, CAST(0 AS FLOAT64) AS unid_new_ap,
      CAST(0 AS FLOAT64) AS venta_old_aa, CAST(0 AS FLOAT64) AS unid_old_aa, CAST(0 AS FLOAT64) AS venta_old_ap, CAST(0 AS FLOAT64) AS unid_old_ap,
      CAST(0 AS FLOAT64) AS venta_familia_aa, CAST(0 AS FLOAT64) AS unid_familia_aa, CAST(0 AS FLOAT64) AS venta_familia_ap, CAST(0 AS FLOAT64) AS unid_familia_ap,
      CAST(0 AS FLOAT64) AS venta_bench_aa, CAST(0 AS FLOAT64) AS unid_bench_aa, CAST(0 AS FLOAT64) AS venta_bench_ap, CAST(0 AS FLOAT64) AS unid_bench_ap,
      CAST(1 AS INT64)   AS factor_bench_compartido,
      CAST(0 AS FLOAT64) AS venta_mmpp_cat_aa, CAST(0 AS FLOAT64) AS unid_mmpp_cat_aa, CAST(0 AS FLOAT64) AS venta_mmpp_cat_ap, CAST(0 AS FLOAT64) AS unid_mmpp_cat_ap,
      CAST(0 AS FLOAT64) AS venta_total_cat_aa, CAST(0 AS FLOAT64) AS unid_total_cat_aa, CAST(0 AS FLOAT64) AS venta_total_cat_ap, CAST(0 AS FLOAT64) AS unid_total_cat_ap,
      CAST(0 AS FLOAT64) AS stock_dispo_unid, CAST(0 AS FLOAT64) AS stock_conta_unid,

      v_fecha_fin    AS fecha_corte_datos,
      v_fch_hora_act AS fch_hora_actualizacion,
      v_version_sp   AS version_proceso,

      CAST(0 AS FLOAT64) AS venta_cat_proy_aa,
      CAST(0 AS FLOAT64) AS unid_cat_proy_aa,
      CAST(0 AS FLOAT64) AS venta_cat_proy_ap,
      CAST(0 AS FLOAT64) AS unid_cat_proy_ap

    FROM TMP_LANZAMIENTOS cat
    LEFT JOIN (SELECT DISTINCT bandera, cod_sku FROM bloque_lanzamientos_mov) mov
      ON cat.bandera = mov.bandera AND cat.cod_sku = mov.cod_sku
    LEFT JOIN TMP_PRODUCTO m_new   ON cat.cod_sku       = m_new.cod_sku
    LEFT JOIN TMP_PRODUCTO m_old   ON cat.cod_sku_old   = m_old.cod_sku
    LEFT JOIN TMP_PRODUCTO m_bench ON cat.cod_sku_bench = m_bench.cod_sku
    WHERE mov.cod_sku IS NULL
  ),

  -- BLOQUE 2: MMPP CONSOLIDADA (Colapsada a nivel SEMANA x MES x BANDERA x SKU)
  bloque_mmpp_consolidada AS (
    SELECT
      '2. MMPP_CONSOLIDADA' AS rol_portafolio,
      v.semana AS fecha,
      v.semana,
      v.mes,
      v.bandera,
      CAST(NULL AS INT64)  AS id_localfisico,
      CAST(NULL AS INT64)  AS cod_local,
      'TOTAL CADENA'       AS tienda,

      CAST(NULL AS STRING) AS gestor,
      CAST(NULL AS STRING) AS proyecto,
      CAST(NULL AS DATE)   AS fecha_lanzamiento,
      CAST(NULL AS DATE)   AS mes_lanzamiento,
      '0. MMPP CONSOLIDADA' AS tipo_lanzamiento,

      p.macro_mundo,
      p.departamento,
      p.subdepartamento,
      p.clase,
      p.cod_subclase,
      p.subclase,

      v.cod_sku,
      p.desc_sku,
      CAST(NULL AS STRING) AS marca,
      CAST(NULL AS STRING) AS cod_sku_old,
      CAST(NULL AS STRING) AS desc_sku_old,
      CAST(NULL AS STRING) AS cod_sku_bench,
      CAST(NULL AS STRING) AS desc_sku_bench,
      CAST(NULL AS STRING) AS marca_bench,

      CAST(0 AS FLOAT64) AS venta_new_aa, CAST(0 AS FLOAT64) AS unid_new_aa, CAST(0 AS FLOAT64) AS venta_new_ap, CAST(0 AS FLOAT64) AS unid_new_ap,
      CAST(0 AS FLOAT64) AS venta_old_aa, CAST(0 AS FLOAT64) AS unid_old_aa, CAST(0 AS FLOAT64) AS venta_old_ap, CAST(0 AS FLOAT64) AS unid_old_ap,
      CAST(0 AS FLOAT64) AS venta_familia_aa, CAST(0 AS FLOAT64) AS unid_familia_aa, CAST(0 AS FLOAT64) AS venta_familia_ap, CAST(0 AS FLOAT64) AS unid_familia_ap,
      CAST(0 AS FLOAT64) AS venta_bench_aa, CAST(0 AS FLOAT64) AS unid_bench_aa, CAST(0 AS FLOAT64) AS venta_bench_ap, CAST(0 AS FLOAT64) AS unid_bench_ap,
      CAST(1 AS INT64)   AS factor_bench_compartido,

      CAST(SUM(v.venta_aa) AS FLOAT64) AS venta_mmpp_cat_aa,
      CAST(SUM(v.unid_aa)  AS FLOAT64) AS unid_mmpp_cat_aa,
      CAST(SUM(v.venta_ap) AS FLOAT64) AS venta_mmpp_cat_ap,
      CAST(SUM(v.unid_ap)  AS FLOAT64) AS unid_mmpp_cat_ap,

      CAST(SUM(v.venta_aa) AS FLOAT64) AS venta_total_cat_aa,
      CAST(SUM(v.unid_aa)  AS FLOAT64) AS unid_total_cat_aa,
      CAST(SUM(v.venta_ap) AS FLOAT64) AS venta_total_cat_ap,
      CAST(SUM(v.unid_ap)  AS FLOAT64) AS unid_total_cat_ap,

      CAST(0 AS FLOAT64) AS stock_dispo_unid,
      CAST(0 AS FLOAT64) AS stock_conta_unid,

      v_fecha_fin    AS fecha_corte_datos,
      v_fch_hora_act AS fch_hora_actualizacion,
      v_version_sp   AS version_proceso,

      CAST(0 AS FLOAT64) AS venta_cat_proy_aa,
      CAST(0 AS FLOAT64) AS unid_cat_proy_aa,
      CAST(0 AS FLOAT64) AS venta_cat_proy_ap,
      CAST(0 AS FLOAT64) AS unid_cat_proy_ap

    FROM v_sem_tienda_sku v
    INNER JOIN TMP_PRODUCTO p         ON v.cod_sku = p.cod_sku
    INNER JOIN TMP_SUBCLASES_FOCO sf  ON v.cod_subclase = sf.cod_subclase
    LEFT JOIN skus_en_familia_lanz fl ON v.bandera = fl.bandera AND v.cod_sku = fl.cod_sku
    WHERE fl.cod_sku IS NULL
      AND v.tipo_marca = 'MARCA_PROPIA'
    GROUP BY 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27
  ),

  -- BLOQUE 3: MARCA FABRICANTE MDF (Colapsada a nivel SEMANA x MES x BANDERA x SUBCLASE)
  bloque_mdf_subclase AS (
    SELECT
      '3. MARCA_FABRICANTE' AS rol_portafolio,
      v.semana AS fecha,
      v.semana,
      v.mes,
      v.bandera,
      CAST(NULL AS INT64)  AS id_localfisico,
      CAST(NULL AS INT64)  AS cod_local,
      'TOTAL CADENA'       AS tienda,

      CAST(NULL AS STRING) AS gestor,
      CAST(NULL AS STRING) AS proyecto,
      CAST(NULL AS DATE)   AS fecha_lanzamiento,
      CAST(NULL AS DATE)   AS mes_lanzamiento,
      '9. MARCA FABRICANTE (MDF)' AS tipo_lanzamiento,

      p.macro_mundo,
      p.departamento,
      p.subdepartamento,
      p.clase,
      p.cod_subclase,
      p.subclase,

      'MDF_SUBCLASE'       AS cod_sku,
      'TOTAL MARCA FABRICANTE EN SUBCLASE' AS desc_sku,
      CAST(NULL AS STRING) AS marca,
      CAST(NULL AS STRING) AS cod_sku_old,
      CAST(NULL AS STRING) AS desc_sku_old,
      CAST(NULL AS STRING) AS cod_sku_bench,
      CAST(NULL AS STRING) AS desc_sku_bench,
      CAST(NULL AS STRING) AS marca_bench,

      CAST(0 AS FLOAT64) AS venta_new_aa, CAST(0 AS FLOAT64) AS unid_new_aa, CAST(0 AS FLOAT64) AS venta_new_ap, CAST(0 AS FLOAT64) AS unid_new_ap,
      CAST(0 AS FLOAT64) AS venta_old_aa, CAST(0 AS FLOAT64) AS unid_old_aa, CAST(0 AS FLOAT64) AS venta_old_ap, CAST(0 AS FLOAT64) AS unid_old_ap,
      CAST(0 AS FLOAT64) AS venta_familia_aa, CAST(0 AS FLOAT64) AS unid_familia_aa, CAST(0 AS FLOAT64) AS venta_familia_ap, CAST(0 AS FLOAT64) AS unid_familia_ap,
      CAST(0 AS FLOAT64) AS venta_bench_aa, CAST(0 AS FLOAT64) AS unid_bench_aa, CAST(0 AS FLOAT64) AS venta_bench_ap, CAST(0 AS FLOAT64) AS unid_bench_ap,
      CAST(1 AS INT64)   AS factor_bench_compartido,

      CAST(0 AS FLOAT64) AS venta_mmpp_cat_aa,
      CAST(0 AS FLOAT64) AS unid_mmpp_cat_aa,
      CAST(0 AS FLOAT64) AS venta_mmpp_cat_ap,
      CAST(0 AS FLOAT64) AS unid_mmpp_cat_ap,

      CAST(SUM(v.venta_aa) AS FLOAT64) AS venta_total_cat_aa,
      CAST(SUM(v.unid_aa)  AS FLOAT64) AS unid_total_cat_aa,
      CAST(SUM(v.venta_ap) AS FLOAT64) AS venta_total_cat_ap,
      CAST(SUM(v.unid_ap)  AS FLOAT64) AS unid_total_cat_ap,

      CAST(0 AS FLOAT64) AS stock_dispo_unid,
      CAST(0 AS FLOAT64) AS stock_conta_unid,

      v_fecha_fin    AS fecha_corte_datos,
      v_fch_hora_act AS fch_hora_actualizacion,
      v_version_sp   AS version_proceso,

      CAST(0 AS FLOAT64) AS venta_cat_proy_aa,
      CAST(0 AS FLOAT64) AS unid_cat_proy_aa,
      CAST(0 AS FLOAT64) AS venta_cat_proy_ap,
      CAST(0 AS FLOAT64) AS unid_cat_proy_ap

    FROM v_sem_tienda_sku v
    INNER JOIN TMP_PRODUCTO p         ON v.cod_sku = p.cod_sku
    INNER JOIN TMP_SUBCLASES_FOCO sf  ON v.cod_subclase = sf.cod_subclase
    LEFT JOIN skus_en_familia_lanz fl ON v.bandera = fl.bandera AND v.cod_sku = fl.cod_sku
    WHERE fl.cod_sku IS NULL
      AND v.tipo_marca = 'MARCA_FABRICANTE'
    GROUP BY v.semana, v.mes, v.bandera, p.macro_mundo, p.departamento,
             p.subdepartamento, p.clase, p.cod_subclase, p.subclase,
             v_fecha_fin, v_fch_hora_act, v_version_sp
  )

  SELECT DISTINCT * FROM (
    SELECT * FROM bloque_lanzamientos_mov WHERE mes BETWEEN v_mes_ini AND v_mes_fin
    UNION ALL
    SELECT * FROM bloque_lanzamientos_sin_mov WHERE mes BETWEEN v_mes_ini AND v_mes_fin
    UNION ALL
    SELECT * FROM bloque_mmpp_consolidada WHERE mes BETWEEN v_mes_ini AND v_mes_fin
    UNION ALL
    SELECT * FROM bloque_mdf_subclase WHERE mes BETWEEN v_mes_ini AND v_mes_fin
  );

  -- 7. VALIDACIONES PREVIAS A LA ESCRITURA. El staging nunca debe escapar del rango mensual.
  ASSERT NOT EXISTS (
    SELECT 1 FROM TMP_STG_REPORTE WHERE mes NOT BETWEEN v_mes_ini AND v_mes_fin
  ) AS 'El staging contiene una partición fuera del rango solicitado.';

  -- 8. PUBLICACIÓN ATÓMICA: elimina e inserta exactamente las particiones reconstruidas.
  BEGIN TRANSACTION;
    DELETE FROM `tot-corp-comer-sbx.marca_propia.tb_reporte_lanzamientos_mp`
    WHERE mes BETWEEN v_mes_ini AND v_mes_fin;

    INSERT INTO `tot-corp-comer-sbx.marca_propia.tb_reporte_lanzamientos_mp`
    SELECT * FROM TMP_STG_REPORTE;
  COMMIT TRANSACTION;

END