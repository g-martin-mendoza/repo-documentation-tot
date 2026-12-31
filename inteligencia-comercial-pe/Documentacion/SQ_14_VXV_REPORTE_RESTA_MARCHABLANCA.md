# Documentación de Proceso de Datos: VXV_REPORTE_RESTA_MARCHABLANCA

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `VXV_REPORTE_RESTA_MARCHABLANCA.sql`
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_venta_volumen_semanal_neto()` *(Definida mediante `CREATE OR REPLACE PROCEDURE` en el script)*
- **Parámetros de Entrada:** Ninguno (Calcula internamente `FECHA_INI` y `FECHA_FIN` correspondientes al lunes y domingo de la semana calendario anterior)
- **Frecuencia de Ejecución:** Semanal / Programada (Procesa la semana cerrada anterior de Lunes a Domingo)
- **Proyectos/Datasets GCP de Origen:**
  - **Vistas Autorizadas de Capa Acceso (`tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd`):**
    - `svw_FT_VENTA` (Hecho transaccional de ventas a nivel de ticket/SKU)
    - `svw_LK_ORG_LOCALFISICO` (Maestro de locales físicos para obtener `COD_LOCALFISICO`)
    - `svw_LK_PRO_SKU` (Maestro de productos para obtener `COD_SKU`)
  - **Tabla Predecesora en Sandbox (`tot-corp-comer-sbx.ic_tottus_pe`):**
    - `tb_reporte_venta_volumen_semanal` (Tabla base del Reporte Semanal generada por el SP1 previo)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal_neto`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`VXV_REPORTE_RESTA_MARCHABLANCA.sql`** (a través del procedimiento almacenado `sp_reporte_venta_volumen_semanal_neto`) tiene como objetivo depurar el reporte semanal de ventas descontando las **Ventas por Volumen (VxV) o compras mayoristas en sala**, aislando así el comportamiento de compra minorista (retail puro) por tienda y SKU.

En la operación de supermercados e hipermercados de Tottus Perú, las compras masivas en un solo ticket distorsionan las métricas regulares de reposición y demanda. Este proceso aplica una regla de negocio específica:
1. **Identificación de Tickets de Venta por Volumen (`>= 50 unidades`):** Analiza todas las transacciones de la semana cerrada anterior (lunes a domingo) en `svw_FT_VENTA` y filtra aquellos tickets individuales (`NUM_TRANSACVENTA`) donde se hayan vendido **50 o más unidades de un mismo SKU** (`HAVING SUM(V.F_UNIDADESVENTA) >= 50`).
2. **Cálculo de la Venta Neta de Volumen ("Resta"):** Toma la tabla semanal base (`tb_reporte_venta_volumen_semanal`) y le resta los montos brutos, montos sin impuesto y unidades correspondientes a esos tickets mayoristas (`>= 50` unidades), depositando tanto la venta total como la venta descontada (`RESTA_*`) en `tb_reporte_venta_volumen_semanal_neto`.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef sbxsource fill:#00695C,stroke:#004D40,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orquestador
    SQ["Scheduled Query:<br/>VXV_REPORTE_RESTA_MARCHABLANCA.sql"]:::orchestrator

    %% Fuentes Datalake (Vistas Autorizadas)
    FT_V[("svw_..._acc_tot_bi_pe_prd.<br/>svw_FT_VENTA")]:::source
    LK_LOC[("svw_..._acc_tot_bi_pe_prd.<br/>svw_LK_ORG_LOCALFISICO")]:::dim
    LK_SKU[("svw_..._acc_tot_bi_pe_prd.<br/>svw_LK_PRO_SKU")]:::dim

    %% Fuente Sandbox (Tabla Base SP1)
    TB_BASE[("ic_tottus_pe.<br/>tb_reporte_venta_volumen_semanal")]:::sbxsource

    %% Lógica del Stored Procedure
    subgraph SP_VXV ["Rutina: sp_reporte_venta_volumen_semanal_neto()"]
        direction TB
        VARS["1. Calcular Semana Pasada (Lunes a Domingo)<br/>FECHA_INI = DATE_TRUNC(CURRENT_DATE - 1 WEEK, WEEK(MONDAY))<br/>FECHA_FIN = FECHA_INI + 6 DAY"]:::process
        TRUNC["2. TRUNCATE TABLE<br/>tb_reporte_venta_volumen_semanal_neto"]:::process
        CTE1["3. CTE VOLUMEN_TICKETS<br/>Agrupa por Local, SKU, Día y NUM_TRANSACVENTA<br/>Filtro: ID_TIPOTRANSACVENTA IN (1, 30, 31)<br/>HAVING SUM(F_UNIDADESVENTA) >= 50"]:::process
        CTE2["4. CTE VOLUMEN_LOCAL_SKU<br/>Suma Unidades y Montos de tickets >= 50<br/>por COD_LOCALFISICO y COD_SKU"]:::process
        JOIN_RESTA["5. LEFT JOIN tb_reporte_venta_volumen_semanal (R)<br/>con VOLUMEN_LOCAL_SKU (V)<br/>Calcula RESTA = Total R - Volumen V"]:::process

        VARS --> TRUNC --> CTE1 --> CTE2 --> JOIN_RESTA
    end

    %% Tabla Destino
    TGT[("tot-corp-comer-sbx.ic_tottus_pe.<br/>tb_reporte_venta_volumen_semanal_neto")]:::target

    %% Conexiones
    SQ -->|CREATE OR REPLACE PROCEDURE| SP_VXV
    FT_V --> CTE1
    LK_LOC & LK_SKU -.->|INNER JOIN| CTE1
    TB_BASE --> JOIN_RESTA
    JOIN_RESTA -->|INSERT INTO| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal_neto` se trunca y recarga en cada ejecución con las siguientes 16 columnas:

| Campo Técnico | Tipo de Dato | Tabla Origen | Descripción de Negocio y Regla de Transformación |
|---|---|---|---|
| `FECHAPROCESO` | DATE / DATETIME | `tb_reporte_venta_volumen_semanal (R)` | **Fecha de Proceso**: Sello de tiempo heredado del reporte semanal base (`R.FECHAPROCESO`). |
| `FECHA_INICIO` | DATE | `tb_reporte_venta_volumen_semanal (R)` | **Fecha de Inicio de Semana**: Lunes de la semana analizada (`R.FECHA_INICIO`). |
| `FECHA_FIN_SEMANA` | DATE | `tb_reporte_venta_volumen_semanal (R)` | **Fecha de Fin de Semana**: Domingo de la semana analizada (`R.FECHA_FIN_SEMANA`). |
| `BANDERA` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Formato / Bandera Comercial**: Identificador de la bandera o formato de tienda (`R.BANDERA`). |
| `COD_LOCALFISICO` | STRING / INT64 | `tb_reporte_venta_volumen_semanal (R)` | **Código de Tienda / Local**: Código operativo del local físico (`R.COD_LOCALFISICO`). |
| `DESC_LOCALFISICO` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Nombre de la Tienda**: Descripción comercial del local (`R.DESC_LOCALFISICO`). |
| `COD_DIVISION` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Código de División Comercial**: Código de la división del producto (`R.COD_DIVISION`). |
| `DESC_DIVISION` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Descripción de División**: Nombre de la división comercial (`R.DESC_DIVISION`). |
| `COD_SKU` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Código Comercial del Producto (SKU)**: Código del artículo (`R.COD_SKU`). |
| `DESC_SKU` | STRING | `tb_reporte_venta_volumen_semanal (R)` | **Descripción del Producto**: Nombre del artículo (`R.DESC_SKU`). |
| `F_MONTOVENTA` | FLOAT64 | `tb_reporte_venta_volumen_semanal (R)` | **Venta Total Bruta Semanal**: Monto total de venta con impuestos antes de descontar volumen (`R.F_MONTOVENTA`). |
| `F_MONTOVENTASINIMPUESTO` | FLOAT64 | `tb_reporte_venta_volumen_semanal (R)` | **Venta Total Neta Semanal (Sin IGV)**: Monto total sin impuestos antes de descontar volumen (`R.F_MONTOVENTASINIMPUESTO`). |
| `F_UNIDADESVENTA` | FLOAT64 | `tb_reporte_venta_volumen_semanal (R)` | **Unidades Totales Vendidas**: Unidades totales vendidas en la semana antes de descontar volumen (`R.F_UNIDADESVENTA`). |
| `RESTA_MONTOVENTA` | FLOAT64 | Calculado | **Venta Bruta sin Venta por Volumen**: `R.F_MONTOVENTA - IFNULL(V.VOL_MONTOVENTA, 0)`. Descuenta los tickets con `>= 50` unidades. |
| `RESTA_MONTOVENTASINIMPUESTO` | FLOAT64 | Calculado | **Venta Neta (Sin IGV) sin Venta por Volumen**: `R.F_MONTOVENTASINIMPUESTO - IFNULL(V.VOL_MONTOVENTASINIMPUESTO, 0)`. |
| `RESTA_UNIDADESVENTA` | FLOAT64 | Calculado | **Unidades Vendidas sin Venta por Volumen**: `R.F_UNIDADESVENTA - IFNULL(V.VOL_UNIDADESVENTA, 0)`. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Umbral de Definición de "Venta por Volumen" (`HAVING SUM(V.F_UNIDADESVENTA) >= 50`):**
   - La regla de negocio considera que una transacción individual (`ID_DIAVENTA` + `NUM_TRANSACVENTA`) constituye una compra por volumen (mayorista) cuando la suma de unidades de un mismo SKU dentro de ese ticket es **mayor o igual a 50 unidades**.
2. **Dependencia Secuencial del "SP1" (`tb_reporte_venta_volumen_semanal`):**
   - Como indica el comentario interno del código (`-- Mismo rango que SP1: semana pasada, lunes a domingo`), este procedimiento depende de que la tabla `tot-corp-comer-sbx.ic_tottus_pe.tb_reporte_venta_volumen_semanal` haya sido poblada previamente con el mismo rango semanal.
3. **Filtro de Transacciones Comerciales Válidas:**
   - Solo se evalúan transacciones con `V.ID_TIPOTRANSACVENTA IN (1, 30, 31)`.
4. **Casteo Defensivo de Llaves en el Join (`CAST AS STRING`):**
   - Al cruzar la tabla base `R` con el CTE `VOLUMEN_LOCAL_SKU (V)`, se aplica `ON CAST(R.COD_LOCALFISICO AS STRING) = CAST(V.COD_LOCALFISICO AS STRING) AND R.COD_SKU = V.COD_SKU` para prevenir errores o pérdidas de cruce por diferencias de tipo de dato (`INT64` vs `STRING`) en el código de local.
5. **⚠️ Observaciones Técnicas en el SQL:**
   - **Definición DDL vs Ejecución (`CALL`):** El script proporcionado contiene la sentencia `CREATE OR REPLACE PROCEDURE tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_venta_volumen_semanal_neto() BEGIN ... END;`. Si esta Scheduled Query solo ejecuta el `CREATE OR REPLACE PROCEDURE` sin incluir al final la sentencia `CALL tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_venta_volumen_semanal_neto();` (o si el `CALL` se ejecuta desde otra Scheduled Query como el Ítem 40 `sch_reporte_venta_volumen_semanal.sql`), este script únicamente recompila la rutina en BigQuery sin actualizar los datos por sí solo.
   - **Uso de `CURRENT_DATE()` sin zona horaria explícita:** La declaración `DEFAULT DATE_TRUNC(DATE_SUB(CURRENT_DATE(), INTERVAL 1 WEEK), WEEK(MONDAY))` usa `CURRENT_DATE()` en UTC. Si el proceso corre un domingo entre las 19:00 y las 23:59 hora Lima (que ya es lunes en UTC), calculará la semana en curso en lugar de la anterior. Se recomienda usar `CURRENT_DATE('America/Lima')`.
