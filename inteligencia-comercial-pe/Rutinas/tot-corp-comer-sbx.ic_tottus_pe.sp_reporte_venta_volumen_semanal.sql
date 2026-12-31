BEGIN

    DECLARE FECHA_INI DATE;
    DECLARE FECHA_FIN DATE;

    SET FECHA_INI = DATE_TRUNC(DATE_SUB(CURRENT_DATE(), INTERVAL 1 WEEK), WEEK(MONDAY));
    SET FECHA_FIN = DATE_ADD(FECHA_INI, INTERVAL 6 DAY);

    --CREATE OR REPLACE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal` AS

    --DELETE FROM `tot-corp-comer-sbx.TEMPORAL_JF.Tb_Reporte_Venta_Volumen_Semanal`
    --WHERE FECHAPROCESO BETWEEN FECHA_INI AND FECHA_FIN;

    /*
    INSERT INTO `tot-corp-comer-sbx.TEMPORAL_JF.Tb_Reporte_Venta_Volumen_Semanal`
    (
        FECHAPROCESO,
        FECHA_INICIO,
        FECHA_FIN_SEMANA,
        BANDERA,
        COD_LOCALFISICO,
        DESC_LOCALFISICO,
        COD_DIVISION,
        DESC_DIVISION,
        COD_SKU,
        DESC_SKU,
        F_MONTOVENTA,
        F_MONTOVENTASINIMPUESTO,
        F_UNIDADESVENTA
    )
    */

    TRUNCATE TABLE `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal`;

    INSERT INTO `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal`

    WITH VENTA_VOLUMEN AS (
        SELECT A.NUM_TRANSACVENTA
        FROM `tot-corp-comer-sbx.ic_dataentry.de_base_historica_venta_volumen` V
        LEFT JOIN `tot-corp-comer-sbx`.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO L
            ON CAST(V.COD_LOCAL AS INT64) = L.COD_LOCALFISICO
        LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA A
            ON A.ID_DIAVENTA = V.FECHA_VENTA
            AND L.ID_LOCALFISICO = A.ID_LOCALFISICO
            AND A.ID_TERMINAL = CAST(V.ID_TERMINAL AS INT64)
            AND A.TRX = CAST(V.COD_TRANSACCION AS INT64)
        WHERE A.ID_DIAVENTA BETWEEN FECHA_INI AND FECHA_FIN
        GROUP BY 1
    )

    SELECT
        FECHA_FIN AS FECHAPROCESO,
        FECHA_INI AS FECHA_INICIO,
        FECHA_FIN AS FECHA_FIN_SEMANA,
        CASE
            WHEN L.COD_LOCALFISICO IN (912,930,932,935,959) THEN 'DVD'
            WHEN UPPER(L.DESC_LOCALFISICO) LIKE 'HB%' OR UPPER(L.DESC_LOCALFISICO) LIKE 'SB%' THEN 'PRECIO UNO'
            ELSE 'TOTTUS'
        END BANDERA,
        CAST(L.COD_LOCALFISICO AS STRING) AS COD_LOCALFISICO,
        L.DESC_LOCALFISICO,
        D.COD_DIVISION,
        D.DESC_DIVISION,
        S.COD_SKU,
        S.DESC_SKU,
        CAST(SUM(F_MONTOVENTA) AS NUMERIC) F_MONTOVENTA,
        CAST(SUM(F_MONTOVENTASINIMPUESTO) AS NUMERIC) F_MONTOVENTASINIMPUESTO,
        CAST(SUM(F_UNIDADESVENTA) AS NUMERIC) F_UNIDADESVENTA

    FROM tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_FT_VENTA V
    LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU S ON V.ID_SKU = S.ID_SKU
    LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_DIVISION D ON S.ID_DIVISION = D.ID_DIVISION
    LEFT JOIN tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_ORG_LOCALFISICO L ON V.ID_LOCALFISICO = L.ID_LOCALFISICO
    LEFT JOIN svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_CLASE C ON S.ID_CLASE = C.ID_CLASE
    LEFT JOIN svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SUBDEPARTAMENTO M ON S.ID_SUPDEPARTAMENTO = M.ID_SUPDEPARTAMENTO
    LEFT JOIN svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SUBCLASE A ON S.ID_SUBCLASE = A.ID_SUBCLASE

    WHERE V.ID_DIAVENTA BETWEEN FECHA_INI AND FECHA_FIN
      AND V.ID_TIPOTRANSACVENTA IN (1,30,31)
      AND V.ID_LOCALFISICO NOT IN (139)
      AND V.NUM_TRANSACVENTA NOT IN (SELECT DISTINCT NUM_TRANSACVENTA FROM VENTA_VOLUMEN)
      AND D.COD_DIVISION IN ('J01','J02','J03','J04','J05','J06','J07','J08','J09','J10','J11')

    GROUP BY ALL;

END