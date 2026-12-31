DECLARE run_date STRING;
DECLARE target_table STRING;
DECLARE FL_EJECUCION BOOL;

-- Para pruebas manuales:
DECLARE input_date DATE DEFAULT @run_date;

SET run_date = FORMAT_DATE('%Y%m%d', DATE_SUB(input_date, INTERVAL 1 DAY));

SET target_table = FORMAT(
  "`tot-corp-comer-sbx.scanntech.TMP_PE_ENVIO_DIARIO_VENTAS_%s`",
  run_date
);

SET FL_EJECUCION = (
  SELECT COUNT(*) > 0
  FROM `tot-corp-comer-sbx.scanntech.__TABLES__`
  WHERE TABLE_ID = FORMAT('TMP_PE_ENVIO_DIARIO_VENTAS_%s',run_date)
);


IF FL_EJECUCION = FALSE THEN
     -- Creamos la tabla con datos de ejemplo (ajusta la query a tu caso)
     EXECUTE IMMEDIATE FORMAT("""
          CREATE OR REPLACE TABLE %s 
          -- PARTITION BY RANGE_BUCKET(ID_LOCALFISICO, GENERATE_ARRAY(1, 1000, 1))
          -- OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(), INTERVAL 3 MONTH))
          AS
          WITH FUENTE_BASE AS (
               SELECT
               ID_LOCALFISICO,
               COD_LOCALFISICO,
               NTERMINAL,
               TRN_TECH_KEY,
               PRD_LVL_CHILD,
               DESC_SKU,
               SUM(IMPORTEUNITARIO * CANTIDAD - DESCUENTO) OVER (PARTITION BY TRN_TECH_KEY) AS TOTAL,
               CODIGOMONEDA,
               COTIZACION,
               FECHA,
               DOCUMENTOCLIENTE,
               SUM(DESCUENTO) OVER (PARTITION BY TRN_TECH_KEY) AS DESCUENTOTOTAL,
               RECARGOTOTAL,
               CANCELACION,
               NUMERO,
               CODIGOCANALVENTA,
               DESCRIPCIONCANALVENTA,
               IMPORTE,
               RECARGO,
               CLASIFICACIONDESCUENTO,
               DESCUENTO,
               CODIGOARTICULO,
               CANTIDAD,
               IMPORTEUNITARIO,
               CODIGOBARRAS,
               DESCRIPCIONARTICULO,
               FROM (
                    SELECT
                    V.ID_LOCALFISICO,
                    O.COD_LOCALFISICO,
                    V.ID_TERMINAL AS NTERMINAL,
                    V.NUM_TRANSACVENTA AS TRN_TECH_KEY,
                    V.ID_SKU AS PRD_LVL_CHILD,
                    P.DESC_SKU,
                    /*ROUND(SUM(V.F_MONTOVENTA) OVER (PARTITION BY NUM_TRANSACVENTA),6) AS TOTAL,*/
                    '604' AS CODIGOMONEDA,
                    1.00 AS COTIZACION,
                    CONCAT(SUBSTR(CAST(V.FECHA_PROCESO AS STRING),1,10), 'T', SUBSTR(LPAD(CAST(V.ID_HHVENTA AS STRING),4,'0'), 1,2), ':', SUBSTR(LPAD(CAST(V.ID_HHVENTA AS STRING),4,'0'), 3,4) ,':00.000-0500') AS FECHA,
                    NULL AS DOCUMENTOCLIENTE,
                    /*ROUND((SUM(ABS(V.F_MONTOREBAJA)) OVER (PARTITION BY NUM_TRANSACVENTA)),6) AS DESCUENTOTOTAL,*/
                    0.00 AS RECARGOTOTAL,
                    FALSE AS CANCELACION,
                    V.NUM_COMPROBANTE AS NUMERO,
                    CASE WHEN O.COD_LOCALFISICO IN (930, 912) THEN 2 ELSE 1 END AS CODIGOCANALVENTA,
                    CASE WHEN O.COD_LOCALFISICO IN (930, 912) THEN "E-COMMERCE" ELSE "VENTA EN EL LOCAL" END AS DESCRIPCIONCANALVENTA,
                    ROUND(SUM(V.F_MONTOVENTA),6) AS IMPORTE,
                    0.00 AS RECARGO,
                    NULL AS CLASIFICACIONDESCUENTO,
                    SUM(ABS(V.F_MONTOREBAJA)) AS DESCUENTO,
                    P.COD_SKU AS CODIGOARTICULO,
                    ROUND(SUM(V.F_UNIDADESVENTA),6) AS CANTIDAD,
                    ROUND(SAFE_DIVIDE(ROUND(SUM(V.F_MONTOVENTA + ABS(V.F_MONTOREBAJA)),6),ROUND(SUM(V.F_UNIDADESVENTA),6)),6) AS IMPORTEUNITARIO,
                    P.COD_EAN AS CODIGOBARRAS,
                    CASE WHEN UPPER(TRIM(P.DESC_MARCA)) = 'PARAISO' THEN CONCAT(P.DESC_SKU, ' ', P.DESC_MARCA) ELSE P.DESC_SKU END AS DESCRIPCIONARTICULO,
                    FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` V
                    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO` O
                    ON V.ID_LOCALFISICO = O.ID_LOCALFISICO
                    LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` P
                    ON V.ID_SKU = P.ID_SKU
                    WHERE V.FECHA_PROCESO >= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 150 DAY)
                    -- AND V.FECHA_PROCESO <= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                    AND V.ID_DIAPROCVENTA = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                    AND V.ID_TIPOTRANSACVENTA = 1
                    AND V.ID_LOCALFISICO NOT IN (139)
                    AND V.ID_SKU IS NOT NULL
                    AND V.ID_SKU <> 0
                    AND UPPER(P.DESC_SKU) <> 'SKU GENERICO'
                    GROUP BY
                    V.ID_LOCALFISICO,
                    O.COD_LOCALFISICO,
                    V.ID_TERMINAL,
                    V.NUM_TRANSACVENTA,
                    V.ID_SKU,
                    P.DESC_SKU,
                    V.FECHA_PROCESO,
                    V.ID_HHVENTA,
                    V.NUM_COMPROBANTE,
                    P.COD_SKU,
                    P.COD_EAN,
                    P.DESC_MARCA


                    UNION ALL


                    SELECT
                    V.ID_LOCALFISICO,
                    O.COD_LOCALFISICO,
                    V.ID_TERMINAL AS NTERMINAL,
                    V.NUM_TRANSACVENTA AS TRN_TECH_KEY,
                    V.ID_SKU AS PRD_LVL_CHILD,
                    P.DESC_SKU,
                    /*ROUND(SUM(V.F_MONTOVENTA) OVER (PARTITION BY NUM_TRANSACVENTA),6) AS TOTAL,*/
                    '604' AS CODIGOMONEDA,
                    1.00 AS COTIZACION,
                    CONCAT(SUBSTR(CAST(V.FECHA_PROCESO AS STRING),1,10), 'T', SUBSTR(LPAD(CAST(V.ID_HHVENTA AS STRING),4,'0'), 1,2), ':', SUBSTR(LPAD(CAST(V.ID_HHVENTA AS STRING),4,'0'), 3,4) ,':00.000-0500') AS FECHA,
                    NULL AS DOCUMENTOCLIENTE,
                    /*ROUND((SUM(ABS(V.F_MONTOREBAJA)) OVER (PARTITION BY NUM_TRANSACVENTA)),6) AS DESCUENTOTOTAL,*/
                    0.00 AS RECARGOTOTAL,
                    TRUE AS CANCELACION,
                    V.NUM_COMPROBANTE AS NUMERO,
                    CASE WHEN O.COD_LOCALFISICO IN (930, 912) THEN 2 ELSE 1 END AS CODIGOCANALVENTA,
                    CASE WHEN O.COD_LOCALFISICO IN (930, 912) THEN "E-COMMERCE" ELSE "VENTA EN EL LOCAL" END AS DESCRIPCIONCANALVENTA,
                    ROUND(SUM(ABS(V.F_MONTOVENTA)), 6) AS IMPORTE,
                    0.00 AS RECARGO,
                    NULL AS CLASIFICACIONDESCUENTO,
                    SUM(V.F_MONTOREBAJA) DESCUENTO,
                    P.COD_SKU AS CODIGOARTICULO,
                    ROUND(SUM(ABS(V.F_UNIDADESVENTA)), 6) AS CANTIDAD,
                    ROUND(SAFE_DIVIDE(ROUND(SUM(ABS(V.F_MONTOVENTA) + V.F_MONTOREBAJA),6),ROUND(SUM(ABS(V.F_UNIDADESVENTA)),6)),6) AS IMPORTEUNITARIO,
                    P.COD_EAN AS CODIGOBARRAS,
                    CASE WHEN UPPER(TRIM(P.DESC_MARCA)) = 'PARAISO' THEN CONCAT(P.DESC_SKU, ' ', P.DESC_MARCA) ELSE P.DESC_SKU END AS DESCRIPCIONARTICULO,
                    FROM `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` V
                    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO` O
                    ON V.ID_LOCALFISICO = O.ID_LOCALFISICO
                    LEFT JOIN `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` P
                    ON V.ID_SKU = P.ID_SKU
                    WHERE V.FECHA_PROCESO >= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 150 DAY)
                    -- AND V.FECHA_PROCESO <= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                    AND V.ID_DIAPROCVENTA = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                    AND ID_TIPOTRANSACVENTA IN (30, 31)
                    AND V.ID_LOCALFISICO NOT IN (139)
                    AND (F_UNIDADESVENTA < 0
                         AND F_MONTOVENTA < 0
                         AND F_MONTOREBAJA >= 0)
                    AND V.ID_SKU IS NOT NULL
                    AND V.ID_SKU <> 0
                    AND UPPER(P.DESC_SKU) <> 'SKU GENERICO'
                    GROUP BY
                    V.ID_LOCALFISICO,
                    O.COD_LOCALFISICO,
                    V.ID_TERMINAL,
                    V.NUM_TRANSACVENTA,
                    V.ID_SKU,
                    P.DESC_SKU,
                    V.FECHA_PROCESO,
                    V.ID_HHVENTA,
                    V.NUM_COMPROBANTE,
                    P.COD_SKU,
                    P.COD_EAN,
                    P.DESC_MARCA
               )
               WHERE CANTIDAD > 0.002
          ),

          NUMERADOS AS (
               SELECT DENSE_RANK() OVER (PARTITION BY COD_LOCALFISICO, NTERMINAL ORDER BY TRN_TECH_KEY) CONT_TRX,
                    a.*
               FROM FUENTE_BASE a
               ORDER BY COD_LOCALFISICO, NTERMINAL, TRN_TECH_KEY 
          )
          SELECT
          * EXCEPT (CONT_TRX),
          FLOOR((CONT_TRX - 1) / 20 + 1) AS CHUNK
          FROM NUMERADOS
          ORDER BY COD_LOCALFISICO, NTERMINAL, TRN_TECH_KEY
          
     """, target_table);

END IF;

