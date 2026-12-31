BEGIN

              DECLARE FECHA_INI DATE;
              DECLARE FECHA_FIN DATE;
              DECLARE PERIODO_ STRING;

              SET FECHA_INI = FECHAI;
              SET FECHA_FIN = FECHAF;
              SET PERIODO_ = PERIODO;


              --CREATE OR REPLACE TABLE tot-corp-comer-sbx.Temporal.Tb_Reporte_Venta_Diaria_Comercial_Dashboard AS
     
               
              DELETE FROM tot-corp-comer-sbx.`Temporal.Tb_Reporte_Venta_Diaria_Comercial_Dashboard` 
              WHERE FECHAPROCESO = FECHA_FIN AND PERIODO = PERIODO_;
              INSERT INTO tot-corp-comer-sbx.`Temporal.Tb_Reporte_Venta_Diaria_Comercial_Dashboard`
    
               
                WITH 
               
               
               VENTAS_ACTUAL AS (

                   SELECT 
                   V.ID_DIAVENTA,
                   V.ID_LOCALFISICO,
                   V.ID_SKU,
                   SUM(F_MONTOVENTA) F_MONTOVENTA,
                   SUM(F_MONTOVENTASINIMPUESTO) F_MONTOVENTASINIMPUESTO,
                   SUM(V.F_COSTOVENTA) AS F_COSTOVENTA,
                   SUM(V.F_UNIDADESVENTA) AS F_UNIDADESVENTA
                   FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA V
                   WHERE V.ID_DIAVENTA BETWEEN FECHA_INI AND FECHA_FIN
                   AND V.ID_TIPOTRANSACVENTA IN (1, 30, 31)
                   AND V.ID_LOCALFISICO NOT IN (139)
                   GROUP BY 1,2,3

               ),


                VENTAS_DEPARTAMENTO AS (

                   SELECT
                   V.ID_DIAVENTA,
                   V.ID_LOCALFISICO,
                   J.ID_SUPDEPARTAMENTO AS ID_SUBDEPARTAMENTO,
                   SUM(V.F_MONTOVENTA) AS F_MONTOVENTA,
                   SUM(V.F_MONTOVENTASINIMPUESTO) AS F_MONTOVENTASINIMPUESTO,
                   SUM(V.F_COSTOVENTA) AS F_COSTOVENTA,
                   SUM(V.F_UNIDADESVENTA) AS F_UNIDADESVENTA
                   FROM VENTAS_ACTUAL AS V
                   LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU J
                   ON V.ID_SKU = J.ID_SKU
                   GROUP BY 1,2,3

               ),

                STOCK_ACTUAL AS (

                   SELECT V.ID_DIAINVENTARIO,
                   V.ID_LOCALFISICO,
                   V.ID_SKU,
                   SUM(F_MONTOINVENTARIODISPO) AS F_MONTOINVENTARIODISPO,
                   SUM(F_MONTOINVENTARIOCONTA) AS F_MONTOINVENTARIOCONTA,
                   SUM(F_UNIDADESINVENTARIODISPO) AS F_UNIDADESINVENTARIODISPO
                   FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_INVENTARIO V
                   WHERE V.ID_DIAINVENTARIO = FECHA_FIN
                   AND V.ID_LOCALFISICO NOT IN (139)
                   GROUP BY 1,2,3

               ),

                  STOCK_DEPARTAMENTO AS (
                   SELECT
                   V.ID_DIAINVENTARIO,
                   V.ID_LOCALFISICO,
                   J.ID_SUPDEPARTAMENTO AS ID_SUBDEPARTAMENTO,
                   SUM(V.F_MONTOINVENTARIODISPO) AS F_MONTOINVENTARIODISPO,
                   SUM(V.F_MONTOINVENTARIOCONTA) AS F_MONTOINVENTARIOCONTA,
                   SUM(V.F_UNIDADESINVENTARIODISPO) AS F_UNIDADESINVENTARIODISPO
                   FROM STOCK_ACTUAL AS V
                   LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU J
                   ON V.ID_SKU = J.ID_SKU
                   GROUP BY 1,2,3

               ),   


               REPORTE_ACTUAL AS (

                    SELECT 

                    V.ID_DIAVENTA, 
                    V.ID_LOCALFISICO,
                    V.ID_SUBDEPARTAMENTO,
                    V.F_MONTOVENTA,
                    V.F_MONTOVENTASINIMPUESTO,
                    V.F_MONTOINVENTARIOCONTA,
                    V.F_COSTOVENTA,
                    V.F_UNIDADESVENTA,
                    V.F_MONTOINVENTARIODISPO,
                    V.F_UNIDADESINVENTARIODISPO

                    FROM (

                        SELECT
                                COALESCE(VA.ID_DIAVENTA, DEP.ID_DIAINVENTARIO) AS ID_DIAVENTA,
                                COALESCE(VA.ID_LOCALFISICO, DEP.ID_LOCALFISICO) AS ID_LOCALFISICO,
                                COALESCE(VA.ID_SUBDEPARTAMENTO, DEP.ID_SUBDEPARTAMENTO) AS ID_SUBDEPARTAMENTO,
                                COALESCE(VA.F_MONTOVENTA,0) F_MONTOVENTA,
                                COALESCE(VA.F_MONTOVENTASINIMPUESTO, 0) AS F_MONTOVENTASINIMPUESTO,
                                COALESCE(VA.F_COSTOVENTA,0) AS F_COSTOVENTA,
                                COALESCE(VA.F_UNIDADESVENTA,0) AS F_UNIDADESVENTA,     
                                COALESCE(DEP.F_MONTOINVENTARIODISPO, 0) AS F_MONTOINVENTARIODISPO,
                                COALESCE(DEP.F_MONTOINVENTARIOCONTA,0) AS F_MONTOINVENTARIOCONTA,
                                COALESCE(DEP.F_UNIDADESINVENTARIODISPO,0) AS F_UNIDADESINVENTARIODISPO
                                FROM VENTAS_DEPARTAMENTO AS VA
                                FULL OUTER JOIN STOCK_DEPARTAMENTO AS DEP ON VA.ID_DIAVENTA = DEP.ID_DIAINVENTARIO AND VA.ID_LOCALFISICO = DEP.ID_LOCALFISICO AND VA.ID_SUBDEPARTAMENTO = DEP.ID_SUBDEPARTAMENTO

                    ) V 


               ),

               VENTA_AP AS (

                   SELECT
                   V.*,
                   D.ID_DIAANALISIS
                   FROM  (
                       SELECT
                       V.ID_DIAVENTA,
                       V.ID_LOCALFISICO,
                       V.ID_SKU,
                                  SUM(F_MONTOVENTA) F_MONTOVENTA,
                                  SUM(F_MONTOVENTASINIMPUESTO) F_MONTOVENTASINIMPUESTO,
                                  SUM(F_COSTOVENTA) F_COSTOVENTA,
                                  SUM(F_UNIDADESVENTA) F_UNIDADESVENTA       
                                  FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA V
                       WHERE ID_DIAVENTA BETWEEN DATE_SUB(FECHA_INI, INTERVAL 1 YEAR) AND DATE_SUB(DATE_ADD(FECHA_FIN, INTERVAL 1 DAY), INTERVAL 1 YEAR)
                       AND V.ID_TIPOTRANSACVENTA IN (1, 30, 31)
                       AND V.ID_LOCALFISICO NOT IN (139)
                       GROUP BY 1,2,3
                   ) V

                    INNER JOIN (

                       SELECT
                       ID_APADIAANALISIS,
                       ID_DIAANALISIS
                       FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS
                       WHERE ID_DIAANALISIS BETWEEN FECHA_INI AND FECHA_FIN
                   ) D ON V.ID_DIAVENTA = D.ID_APADIAANALISIS

                 ),

                VENTAS_DEPARTAMENTO_AP AS (

                        SELECT
                       
                        V.ID_DIAANALISIS,
                        V.ID_DIAVENTA,
                        V.ID_LOCALFISICO,
                        J.ID_SUPDEPARTAMENTO AS ID_SUBDEPARTAMENTO,
                        SUM(V.F_MONTOVENTA) AS F_MONTOVENTA_AP,
                        SUM(V.F_MONTOVENTASINIMPUESTO) AS F_MONTOVENTASINIMPUESTO_AP,
                        SUM(V.F_COSTOVENTA) AS F_COSTOVENTA_AP,
                        SUM(V.F_UNIDADESVENTA) AS F_UNIDADESVENTA_AP
                        FROM VENTA_AP AS V
                        LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` J ON V.ID_SKU = J.ID_SKU
                        GROUP BY 1,2,3,4


                ),

                
               STOCK_AP AS (

                   SELECT
                   V.*,
                   D.ID_DIAANALISIS
                   FROM  (

                                  SELECT V.ID_DIAINVENTARIO,
                                  V.ID_LOCALFISICO,
                                  V.ID_SKU,
                                  SUM(F_MONTOINVENTARIODISPO) F_MONTOINVENTARIODISPO,
                                  SUM(F_MONTOINVENTARIOCONTA) AS F_MONTOINVENTARIOCONTA,
                                  SUM(F_UNIDADESINVENTARIODISPO) F_UNIDADESINVENTARIODISPO
                                  FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_INVENTARIO V
                       WHERE V.ID_DIAINVENTARIO = DATE_SUB(DATE_ADD(FECHA_FIN, INTERVAL 1 DAY), INTERVAL 1 YEAR)
                       AND V.ID_LOCALFISICO NOT IN (139)
                       GROUP BY 1,2,3

                   ) V
             
                   INNER JOIN (

                       SELECT
                       ID_APADIAANALISIS,
                       ID_DIAANALISIS
                       FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_TIM_DIAANALISIS
                       WHERE ID_DIAANALISIS BETWEEN FECHA_INI AND FECHA_FIN
                   ) D ON V.ID_DIAINVENTARIO = D.ID_APADIAANALISIS

               ),


                STOCK_DEPARTAMENTO_AP AS (

                    SELECT
                    V.ID_DIAANALISIS,
                    V.ID_DIAINVENTARIO,
                    V.ID_LOCALFISICO,
                    J.ID_SUPDEPARTAMENTO AS ID_SUBDEPARTAMENTO,
                    SUM(V.F_MONTOINVENTARIODISPO) AS F_MONTOINVENTARIODISPO,
                    SUM(V.F_MONTOINVENTARIOCONTA) AS F_MONTOINVENTARIOCONTA,
                    SUM(V.F_UNIDADESINVENTARIODISPO) AS F_UNIDADESINVENTARIODISPO
                    FROM STOCK_AP AS V
                    LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` J ON V.ID_SKU = J.ID_SKU
                    GROUP BY 1,2,3,4
                
                 ),

                REPORTE_AP AS (

                    SELECT

                    V.ID_DIAVENTA,
                    V.ID_DIAANALISIS,
                    V.ID_LOCALFISICO,
                    V.ID_SUBDEPARTAMENTO,
                    V.F_MONTOVENTA AS F_MONTOVENTA_AP,
                    V.F_MONTOVENTASINIMPUESTO AS F_MONTOVENTASINIMPUESTO_AP,
                    V.F_COSTOVENTA_AP AS F_COSTOVENTA_AP,
                    V.F_UNIDADESVENTA_AP AS F_UNIDADESVENTA_AP,
                    V.F_MONTOINVENTARIODISPO AS F_MONTOINVENTARIODISPO_AP,
                    V.F_MONTOINVENTARIOCONTA AS F_MONTOINVENTARIOCONTA_AP,
                    V.F_UNIDADESINVENTARIODISPO AS F_UNIDADESINVENTARIODISPO_AP

                    FROM (


                            SELECT
                            COALESCE (V.ID_DIAANALISIS,DEP.ID_DIAANALISIS) AS ID_DIAANALISIS,
                            COALESCE (V.ID_DIAVENTA, DEP.ID_DIAINVENTARIO) AS ID_DIAVENTA,
                            COALESCE (V.ID_LOCALFISICO, DEP.ID_LOCALFISICO) AS ID_LOCALFISICO,
                            COALESCE (V.ID_SUBDEPARTAMENTO, DEP.ID_SUBDEPARTAMENTO) AS ID_SUBDEPARTAMENTO,
                            COALESCE (V.F_MONTOVENTA_AP,0) AS F_MONTOVENTA,
                            COALESCE (V.F_MONTOVENTASINIMPUESTO_AP,0) AS F_MONTOVENTASINIMPUESTO,
                            COALESCE (V.F_COSTOVENTA_AP,0) AS F_COSTOVENTA_AP,
                            COALESCE (V.F_UNIDADESVENTA_AP,0) AS F_UNIDADESVENTA_AP,
                            COALESCE (DEP.F_MONTOINVENTARIODISPO,0) AS F_MONTOINVENTARIODISPO,
                            COALESCE (DEP.F_MONTOINVENTARIOCONTA,0) AS F_MONTOINVENTARIOCONTA,
                            COALESCE (DEP.F_UNIDADESINVENTARIODISPO,0) AS F_UNIDADESINVENTARIODISPO
                            FROM VENTAS_DEPARTAMENTO_AP AS V 
                            FULL OUTER JOIN STOCK_DEPARTAMENTO_AP AS DEP ON V.ID_DIAVENTA = DEP.ID_DIAINVENTARIO AND V.ID_LOCALFISICO = DEP.ID_LOCALFISICO AND V.ID_SUBDEPARTAMENTO = DEP.ID_SUBDEPARTAMENTO
                

                        ) V

                    ),

                    PLAN_VENTA AS (

                        SELECT

                        ID_DIAPROCVENTA,
                        ID_LOCALFISICO,
                        ID_SUBDEPARTAMENTO,
                        SUM(F_MONTOPLANVENTA) AS F_MONTOPLANVENTA
                        FROM `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_PLAN_VENTA` V 
                        WHERE V.ID_DIAPROCVENTA BETWEEN FECHA_INI AND FECHA_FIN
                        AND V.ID_LOCALFISICO NOT IN (139)
                        GROUP BY 1,2,3

                    )
                   


                    SELECT

                    FECHA_FIN AS FECHAPROCESO,
                    PERIODO_ AS PERIODO,
                    L.COD_LOCALFISICO,
                    L.DESC_LOCALFISICO,
                    CASE 
                            WHEN L.COD_LOCALFISICO = 139 THEN 'NS'
                            ELSE 'SS'

                    END SSS,

                    CASE 

                            WHEN L.COD_LOCALFISICO IN (912,930,932,935,959) THEN 'DVD'
                            WHEN UPPER(L.DESC_LOCALFISICO) LIKE "HB%" OR UPPER(L.DESC_LOCALFISICO) LIKE "SB%" THEN 'PRECIO UNO'
                            ELSE 'TOTTUS'

                    END BANDERA,

                    CASE 

                            WHEN L.COD_LOCALFISICO = 912 THEN '.FCOM'
                            WHEN L.COD_LOCALFISICO = 930 THEN 'FAZIL'
                            WHEN L.COD_LOCALFISICO = 935 THEN 'LINIO'
                            WHEN L.COD_LOCALFISICO = 932 THEN 'LM'
                            WHEN L.COD_LOCALFISICO = 959 THEN 'LM'
                            WHEN UPPER(L.DESC_LOCALFISICO) LIKE 'HB%' THEN 'HB'
                            WHEN UPPER(L.DESC_LOCALFISICO) LIKE 'SB%' THEN 'SB'
                            ELSE 'TOTTUS'

                    END SUB_BANDERA,

                    /*PRODUCTO*/                          
                    DIVI.COD_DIVISION,
                    DIVI.DESC_DIVISION,
                    D.COD_DEPARTAMENTO,
                    D.DESC_DEPARTAMENTO,
                    SD.COD_SUBDEPARTAMENTO,
                    SD.ID_SUPDEPARTAMENTO,
                    SD.DESC_SUBDEPARTAMENTO,

                    /*METRICAS*/

                    F_MONTOVENTA,
                    F_MONTOVENTA_AP,
                    F_MONTOVENTASINIMPUESTO,
                    F_MONTOVENTASINIMPUESTO_AP,
                    (F_MONTOVENTASINIMPUESTO - F_COSTOVENTA) AS GPE,
                    (F_MONTOVENTASINIMPUESTO_AP - F_COSTOVENTA_AP) AS GPE_AP,
                    F_MONTOINVENTARIODISPO,
                    F_MONTOINVENTARIODISPO_AP,
                    F_MONTOINVENTARIOCONTA,
                    F_MONTOINVENTARIOCONTA_AP,
                    F_UNIDADESINVENTARIODISPO,
                    F_UNIDADESINVENTARIODISPO_AP,
                    F_UNIDADESVENTA,
                    F_UNIDADESVENTA_AP,
                    F_COSTOVENTA,
                    F_COSTOVENTA_AP,
                    F_MONTOPLANVENTA,

                    CASE 
                        WHEN DIVI.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07') THEN 'FOOD'
                        WHEN DIVI.COD_DIVISION IN ('J08','J09','J10','J11') THEN 'NON FOOD'
                        ELSE 'INSTITUCIONAL'
                    END NEGOCIO

                        FROM (

                                SELECT
                                COALESCE(A.ID_DIAVENTA,B.ID_DIAANALISIS,P.ID_DIAPROCVENTA) AS ID_DIAVENTA,
                                COALESCE(A.ID_LOCALFISICO,B.ID_LOCALFISICO,P.ID_LOCALFISICO) AS ID_LOCALFISICO,
                                COALESCE(A.ID_SUBDEPARTAMENTO,B.ID_SUBDEPARTAMENTO,P.ID_SUBDEPARTAMENTO) AS ID_SUBDEPARTAMENTO,
                                COALESCE(A.F_MONTOVENTA,0) AS F_MONTOVENTA,    
                                COALESCE(A.F_MONTOVENTASINIMPUESTO,0) AS F_MONTOVENTASINIMPUESTO,
                                COALESCE(A.F_COSTOVENTA,0) AS F_COSTOVENTA,
                                COALESCE(A.F_UNIDADESVENTA,0) AS F_UNIDADESVENTA,
                                COALESCE(A.F_MONTOINVENTARIODISPO,0) AS F_MONTOINVENTARIODISPO,
                                COALESCE(A.F_UNIDADESINVENTARIODISPO,0) AS F_UNIDADESINVENTARIODISPO,
                                COALESCE(B.F_MONTOVENTA_AP,0) AS F_MONTOVENTA_AP,
                                COALESCE(B.F_MONTOVENTASINIMPUESTO_AP,0) AS F_MONTOVENTASINIMPUESTO_AP,
                                COALESCE(B.F_COSTOVENTA_AP,0) AS F_COSTOVENTA_AP,
                                COALESCE(B.F_UNIDADESVENTA_AP,0) AS F_UNIDADESVENTA_AP,
                                COALESCE(B.F_MONTOINVENTARIODISPO_AP,0) AS F_MONTOINVENTARIODISPO_AP,
                                COALESCE(B.F_UNIDADESINVENTARIODISPO_AP,0) AS F_UNIDADESINVENTARIODISPO_AP,
                                COALESCE(P.F_MONTOPLANVENTA,0) AS F_MONTOPLANVENTA,
                                COALESCE(A.F_MONTOINVENTARIOCONTA,0) AS F_MONTOINVENTARIOCONTA,
                                COALESCE(B.F_MONTOINVENTARIOCONTA_AP,0) AS F_MONTOINVENTARIOCONTA_AP
                                FROM REPORTE_ACTUAL AS A
                                FULL OUTER JOIN REPORTE_AP AS B ON A.ID_DIAVENTA = B.ID_DIAANALISIS AND A.ID_LOCALFISICO = B.ID_LOCALFISICO AND A.ID_SUBDEPARTAMENTO = B.ID_SUBDEPARTAMENTO
                                FULL OUTER JOIN PLAN_VENTA AS P ON A.ID_DIAVENTA = P.ID_DIAPROCVENTA AND A.ID_LOCALFISICO = P.ID_LOCALFISICO AND A.ID_SUBDEPARTAMENTO = P.ID_SUBDEPARTAMENTO


                        ) V

                        LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO` L ON V.ID_LOCALFISICO = L.ID_LOCALFISICO
                        LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SUBDEPARTAMENTO` SD ON V.ID_SUBDEPARTAMENTO = SD.ID_SUPDEPARTAMENTO
                        LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_DEPARTAMENTO` D ON SD.ID_DEPARTAMENTO = D.ID_DEPARTAMENTO
                        LEFT JOIN `svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_DIVISION` DIVI ON D.ID_DIVISION = DIVI.ID_DIVISION 
                        WHERE V.ID_LOCALFISICO IS NOT NULL
                        AND DIVI.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07','J08','J09','J10','J11','J12');
                        
                              

    END