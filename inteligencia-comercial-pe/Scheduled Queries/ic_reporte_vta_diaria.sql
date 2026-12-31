DECLARE FECHA_AYER, FECHA_INICIO_ACUMULADO DATE;

SET FECHA_AYER = CURRENT_DATE('America/Lima')-1;
SET FECHA_INICIO_ACUMULADO = DATE_TRUNC(FECHA_AYER, MONTH);


TRUNCATE TABLE `Temporal.Tb_Reporte_Venta_Diaria_Comercial_Dashboard`;

CALL Temporal.sp_reporte_venta_diaria_comercial_Dashboard ('DIA',FECHA_AYER,FECHA_AYER);
CALL Temporal.sp_reporte_venta_diaria_comercial_Dashboard ('ACUMULADO',FECHA_INICIO_ACUMULADO,FECHA_AYER);
 

TRUNCATE TABLE Temporal.Tb_Reporte_Venta_Diaria_Gregoriano_Dashboard;
CALL Temporal.sp_reporte_venta_diaria_gregoriano_Dashboard ('ACUMULADO',FECHA_INICIO_ACUMULADO,FECHA_AYER);


