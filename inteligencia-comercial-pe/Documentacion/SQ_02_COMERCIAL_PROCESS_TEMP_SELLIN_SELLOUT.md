# Documentación de Proceso de Datos: COMERCIAL_PROCESS_TEMP_SELLIN_SELLOUT

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `COMERCIAL_PROCESS_TEMP_SELLIN_SELLOUT.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Ejecución de script SQL multi-paso directo en BigQuery)
- **Frecuencia de Ejecución:** Diaria / Ad-Hoc
- **Proyecto/Dataset GCP de Origen:** 
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` (Dimensiones de producto)
  - `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS` (Dimensión de tiempo analítico)
  - `tot-corp-comer-sbx.comercial_core` (Esquema de Sandbox de Comercial Core)
- **Proyecto/Dataset GCP de Destino:**
  - `tot-corp-comer-sbx.tot_bi_pe_r300_prd.tmp_sellin_sellout` (Tabla final unificada de Sell-In/Sell-Out)
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso de **Sell-In y Sell-Out** es crucial para el análisis de la cadena de suministro y la relación comercial con los principales socios y concesionarios de Tottus Perú. Permite monitorear el flujo completo de mercadería en dos frentes:

1. **Sell-In (Venta hacia la tienda/Ingreso):** Representa el volumen de mercadería y costo que Tottus adquiere de sus proveedores o distribuye internamente hacia sus locales físicos. Es la "entrada" de inventario disponible para comercialización.
2. **Sell-Out (Venta al cliente final/Salida):** Mapea la venta transaccional real que se realiza al consumidor final desde las góndolas o canales de e-commerce.

A nivel de negocio, consolidar estos dos conceptos en la tabla unificada `tmp_sellin_sellout` le permite al equipo de Inteligencia Comercial:
- **Analizar la rotación de stock:** Detectar de forma temprana sobre-stock (alto Sell-In con bajo Sell-Out) o quiebres potenciales de inventario (bajo Sell-In con alto Sell-Out).
- **Control de Abastecimiento de Concesionarios y Marcas Exclusivas:** Monitorear que la mercadería colocada en sala de ventas esté alineada con el ritmo de venta real del consumidor.
- **Homologar Temporalidades:** Alinear las fechas de despacho y recepción de mercadería (compras) con el día calendario en que se efectúa la venta al cliente.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef temp fill:#9C27B0,stroke:#6A1B9A,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Fuentes de Datos (Datalake y Sandbox)
    F_VENTAS[(tot-corp-comer-sbx.comercial_core.sp_fact_ventas)]:::source
    F_COMPRAS[(tot-corp-comer-sbx.comercial_core.sp_fact_compras)]:::source
    F_INVENT[(tot-corp-comer-sbx.comercial_core.sp_fact_inventarios)]:::source
    
    %% Dimensiones
    LK_PROD[(trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO)]:::dim
    LK_TIME[(acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS)]:::dim

    %% Procesamiento Intermedio (Temporales)
    subgraph PROCESS_LOGIC ["Lógica de Procesamiento Sell-In / Sell-Out"]
        direction TB
        TMP_IN["1. Agregación de Sell-In<br/>(Filtros de fechas móviles de compra)"]:::temp
        TMP_OUT["2. Agregación de Sell-Out<br/>(Filtros de fechas móviles de venta)"]:::temp
        UNIFICACION["3. FULL OUTER JOIN por Día, Local y SKU<br/>(COALESCE de llaves físicas)"]:::temp
    end

    %% Tabla de Destino
    TGT[(tot-corp-comer-sbx.tot_bi_pe_r300_prd.tmp_sellin_sellout)]:::target

    %% Relaciones de Flujo
    F_COMPRAS --> TMP_IN
    F_VENTAS --> TMP_OUT
    F_INVENT --> TMP_IN
    
    LK_PROD -.-> TMP_IN
    LK_PROD -.-> TMP_OUT
    LK_TIME -.-> TMP_IN
    LK_TIME -.-> TMP_OUT

    TMP_IN --> UNIFICACION
    TMP_OUT --> UNIFICACION
    
    UNIFICACION -->|INSERT OVERWRITE / TRUNCATE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tmp_sellin_sellout` almacena la granularidad diaria combinada de ingresos y salidas con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `FECHA_PROCESO` | DATE | **Fecha del Análisis**: Fecha correspondiente a la transacción o movimiento de inventario. |
| `ID_LOCAL` | INT64 | **ID de Local**: Identificador único de la tienda de Tottus Perú que registra el movimiento. |
| `ID_SKU` | STRING | **Código de SKU**: Clave del producto transaccionado, alineado al maestro `LK_ATR_PRODUCTO`. |
| `CANTIDAD_SELLIN` | FLOAT64 | **Cantidad de Sell-In (Unidades)**: Sumatoria de piezas o kilogramos de mercadería ingresada a tienda (compras/recepción). |
| `MONTO_SELLIN_SI` | FLOAT64 | **Monto de Sell-In Sin Impuesto**: Valorización comercial del ingreso de mercadería neto de IGV. |
| `COSTO_SELLIN` | FLOAT64 | **Costo de Sell-In**: Costo total de adquisición de la mercadería que ingresó al local. |
| `CANTIDAD_SELLOUT` | FLOAT64 | **Cantidad de Sell-Out (Unidades)**: Sumatoria de piezas de mercadería vendida al cliente final. |
| `MONTO_SELLOUT_SI` | FLOAT64 | **Monto de Sell-Out Sin Impuesto**: Venta neta registrada en cajas registradoras (sin IGV) para el consumidor final. |
| `COSTO_SELLOUT` | FLOAT64 | **Costo de Sell-Out**: Costo de venta real asociado a los artículos despachados en cajas. |

---

## 5. Reglas de Negocio y Filtros Críticos

1. **Agrupación y Sincronización de Llaves (`COALESCE`):**
   - El proceso utiliza un `FULL OUTER JOIN` para combinar los flujos de Sell-In y Sell-Out. 
   - Se utiliza la función `COALESCE(I.FECHA, O.FECHA) AS FECHA_PROCESO`, `COALESCE(I.ID_LOCAL, O.ID_LOCAL) AS ID_LOCAL`, y `COALESCE(I.ID_SKU, O.ID_SKU) AS ID_SKU` para garantizar que no se pierdan transacciones de ingresos de inventario que no registraron ventas ese día, o viceversa.
2. **Exclusión de Tiendas Administrativas o de Prueba:**
   - Al igual que en otros flujos comerciales de Tottus Perú, se excluyen del análisis los locales de prueba o bodegas virtuales que no corresponden a salas de venta al público activas.
3. **Mapeo de Atributos del Producto:**
   - Se realiza un cruzamiento preventivo con `LK_ATR_PRODUCTO` para asegurar que todo SKU tenga asignada una jerarquía (Subclase, Clase, Departamento) válida. Aquellos SKUs huérfanos o sin clasificación comercial se marcan en categoría especial o se reportan para auditoría del equipo de Data Management.
