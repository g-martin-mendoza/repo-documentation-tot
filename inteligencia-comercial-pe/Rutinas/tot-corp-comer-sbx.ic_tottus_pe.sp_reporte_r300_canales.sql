BEGIN


TRUNCATE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_dashboard_r300_canales` ;

INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_dashboard_r300_canales`

WITH DIARIO AS (
    SELECT 
    'Día'   AS TIEMPO,
    ID_DIAVENTA     AS DAY_ID,
    0       AS ID_SEMANACANALISIS,
    0       AS MONTH,
    0       AS YEAR,
    CANAL,
    SUBCANAL,
    COD_LOCALFISICO,
    ID_SUBCLASE,
    SUM(UNIDADES) AS UNIDADES,
    SUM(UNIDADES_AP) AS UNIDADES_AP,
    SUM(VENTAS) AS VENTAS,
    SUM(VENTAS_AP) AS VENTAS_AP,
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales`
    WHERE ID_DIAVENTA BETWEEN DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 30 DAY) AND LAST_DAY(CURRENT_DATE('America/Lima'))
    GROUP BY ALL
),

SEMANA AS (
    SELECT 
    'Semana'   AS TIEMPO,
    CAST(null AS DATE) AS ID_DIAVENTA,
    CAST(T2.ID_SEMANACANALISIS AS INT) AS ID_SEMANACANALISIS,
    0       AS MONTH,
    0       AS YEAR,
    CANAL,
    SUBCANAL,
    COD_LOCALFISICO,
    ID_SUBCLASE,
    SUM(UNIDADES) AS UNIDADES,
    SUM(UNIDADES_AP) AS UNIDADES_AP,
    SUM(VENTAS) AS VENTAS,
    SUM(VENTAS_AP) AS VENTAS_AP
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` T1
    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` T2
        ON T1.ID_DIAVENTA = T2.ID_DIAANALISIS
    WHERE T2.ID_SEMANACANALISIS IN (
        SELECT ID_SEMANACANALISIS
        FROM (
            SELECT ID_SEMANACANALISIS,
            ROW_NUMBER() OVER (ORDER BY ID_SEMANACANALISIS DESC) ORDEN
            FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` t
            WHERE T.ID_DIAANALISIS BETWEEN DATE_TRUNC(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 YEAR), YEAR) 
                AND DATE_ADD(CURRENT_DATE('America/Lima'), INTERVAL +28 DAY)
            GROUP BY ID_SEMANACANALISIS
        )
        WHERE ORDEN <= 57
    )
    AND (
        T1.ID_DIAVENTA BETWEEN DATE_TRUNC(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 YEAR), YEAR) 
                AND DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
        OR T1.ID_DIAVENTA BETWEEN DATE_TRUNC(DATE_ADD(CURRENT_DATE('America/Lima'), INTERVAL 6 DAY), WEEK(MONDAY)) 
                AND DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
    )
    /*AND T1.ID_SUBCLASE IS NOT NULL*/
    GROUP BY ALL
),

MES_COMERCIAL AS (
    /*ATRIBUTOS*/
    SELECT 
   'Mes Comercial' AS TIEMPO,
    CAST(NULL AS DATE) AS ID_DIAVENTA,
    0 AS ID_SEMANACANALISIS,
    CAST(T2.ID_MESCANALISIS AS INT) AS MONTH,
    CAST(T2.ID_ANOCANALISIS AS INT) AS YEAR,
    CANAL,
    SUBCANAL,
    COD_LOCALFISICO,
    ID_SUBCLASE,
    SUM(UNIDADES) AS UNIDADES,
    SUM(UNIDADES_AP) AS UNIDADES_AP,
    SUM(VENTAS) AS VENTAS,
    SUM(VENTAS_AP) AS VENTAS_AP
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` T1
    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` T2
        ON T1.ID_DIAVENTA = T2.ID_DIAANALISIS
    WHERE T1.ID_DIAVENTA >= (
                        SELECT MIN(ID_DIAANALISIS)
                        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                        WHERE ID_MESCANALISIS = (
                            SELECT ID_MESCANALISIS
                            FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                            WHERE ID_DIAANALISIS = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 12 MONTH)
                        )
                    )

    AND T1.ID_DIAVENTA <= (
                        SELECT MAX(ID_DIAANALISIS)
                        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                        WHERE ID_MESCANALISIS = (
                            SELECT ID_MESCANALISIS
                            FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                            WHERE ID_DIAANALISIS = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                        )
                    )
    AND T1.ID_DIAVENTA <= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
    /*AND T1.ID_SUBCLASE IS NOT NULL*/
    GROUP BY ALL
),


MES_GREGORIANO AS (
    SELECT
    /*ATRIBUTOS*/
    'Mes Gregoriano' AS TIEMPO,
    CAST(null AS DATE) AS ID_DIAVENTA,
    0 AS ID_SEMANACANALISIS,
    CAST(T2.ID_MESGANALISIS AS INT) AS MONTH,
    CAST(T2.ID_ANOGANALISIS AS INT) AS YEAR,
    CANAL,
    SUBCANAL,
    COD_LOCALFISICO,
    ID_SUBCLASE,
    SUM(UNIDADES) AS UNIDADES,
    SUM(UNIDADES_AP) AS UNIDADES_AP,
    SUM(VENTAS) AS VENTAS,
    SUM(VENTAS_AP) AS VENTAS_AP
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` T1
    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` T2
        ON T1.ID_DIAVENTA = T2.ID_DIAANALISIS
    WHERE T1.ID_DIAVENTA >= (
                        SELECT MIN(ID_DIAANALISIS)
                        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                        WHERE ID_MESGANALISIS = (
                            SELECT ID_MESGANALISIS
                            FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                            WHERE ID_DIAANALISIS = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 12 MONTH)
                        )
                    )
    AND T1.ID_DIAVENTA <= (
                        SELECT MAX(ID_DIAANALISIS)
                        FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                        WHERE ID_MESGANALISIS = (
                            SELECT ID_MESGANALISIS
                            FROM `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS`
                            WHERE ID_DIAANALISIS = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
                        )
                    )
    AND T1.ID_DIAVENTA <= DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
    /*AND T1.ID_SUBCLASE IS NOT NULL*/
    GROUP BY ALL
),

ANIO AS (
    SELECT
    'Año' AS TIEMPO,
    CAST(null AS DATE) AS ID_DIAVENTA,
    0 AS ID_SEMANACANALISIS,
    0 AS MONTH,
    CAST(T2.ID_ANOGANALISIS AS INT) AS YEAR,
    CANAL,
    SUBCANAL,
    COD_LOCALFISICO,
    ID_SUBCLASE,
    SUM(UNIDADES) AS UNIDADES,
    SUM(UNIDADES_AP) AS UNIDADES_AP,
    SUM(VENTAS) AS VENTAS,
    SUM(VENTAS_AP) AS VENTAS_AP
    FROM `tot-corp-comer-sbx.ic_tottus_pe.tb_base_r300_canales` T1
    LEFT JOIN `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` T2
        ON T1.ID_DIAVENTA = T2.ID_DIAANALISIS
    WHERE T1.ID_DIAVENTA BETWEEN DATE_TRUNC(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 YEAR), YEAR) 
                AND DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)
    /*AND T1.ID_SUBCLASE IS NOT NULL*/
    GROUP BY ALL
),

R300 AS (
  SELECT * FROM DIARIO
  UNION ALL
  SELECT * FROM SEMANA
  UNION ALL
  SELECT * FROM MES_GREGORIANO
  UNION ALL
  SELECT * FROM MES_COMERCIAL
  UNION ALL
  SELECT * FROM ANIO
)


SELECT
  T1.*
    --LF.DESC_LOCALFISICO,
    --LF.REGION_B AS DEPARTAMENTO_REGION,
    --LF.DESC_PROVINCIA,
    --LF.DESC_FORMATO,
    --P.COD_DIVISION,
    --P.DESC_DIVISION,
    --P.COD_DEPARTAMENTO,
    --P.DESC_DEPARTAMENTO,
    --P.COD_SUBDEPARTAMENTO,
    --P.DESC_SUBDEPARTAMENTO,
    --P.COD_CLASE,
   -- P.DESC_CLASE,
   -- P.COD_SUBCLASE,
  --  P.DESC_SUBCLASE,
FROM R300 T1;
--LEFT JOIN `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` LF
  --  ON T1.COD_LOCALFISICO = CAST(LF.COD_LOCALFISICO AS STRING)
--LEFT JOIN `tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` P
 --   ON T1.ID_SUBCLASE = P.ID_SUBCLASE
--WHERE NOT(P.COD_DIVISION IS NULL OR P.COD_DIVISION = 'JSJ');

END