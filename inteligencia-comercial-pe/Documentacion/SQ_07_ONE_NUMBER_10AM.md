# Documentación de Proceso de Datos: ONE_NUMBER_10AM (Validación de Carga Matutina)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `ONE_NUMBER_10AM.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Script de validación directa multi-tabla con control de flujo condicional)
- **Frecuencia de Ejecución:** Diaria (Restringida dinámicamente por ventana horaria alrededor de las **10:00 AM America/Lima** o en la franja condicional matutina)
- **Proyecto/Dataset GCP de Origen:**
  - `btot-pe-prd-dispoinformacion.tot_bi_comercial_pe_prd.TB_TOT_BI_PE_R300_BASE` (Base de Reporte Comercial R300)
  - `btot-pe-prd-dispoinformacion.tot_bi_comercial_pe_prd.TB_TOT_BI_PE_R200` (Base de Reporte Comercial R200)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES` (Agregadora de Ventas del Datalake)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_PAYMENT_METHODS` (Agregadora de Medios de Pago)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` (Hecho de Ventas de la capa de Transformación)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTAMEDIOPAGO` (Hecho de Medios de Pago de la capa de Transformación)
  - `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.DWHVSKUEF` (Carga cruda de auditoría transaccional de PMM)
  - `btot-pe-prd-dispoinformacion.tot_bi_universo.UNV_TOT_BI_PE_COMERCIAL_DETALLE` (Universo Comercial Unificado)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.one_number.TB_TOT_PE_VALIDACION_VENTAS`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso de **ONE_NUMBER_10AM** es una variante crítica del pipeline de conciliación de ventas "One Number". En Tottus, la disponibilidad de información comercial consistente a primera hora de la mañana es indispensable para que los gerentes de tienda, compradores y directivos tomen decisiones operativas de reposición y precios. 

A las **10:00 AM**, la mayoría de los sistemas transaccionales del día anterior ya han completado su procesamiento por lotes (batch) y sus integraciones hacia el Datalake de Google Cloud Platform. Este script realiza una auditoría automática de "corte" a esa hora exacta con los siguientes objetivos de negocio:
1. **Gatillar Alertas Tempranas de Descuadre:** Compara de manera transversal las ventas y costos registrados en todos los sistemas (R300, R200, PMM, agregadoras, hechos y universo comercial) del día anterior. Si se detecta un desfase numérico mayor al umbral de tolerancia, el equipo de ingeniería de datos puede intervenir antes del mediodía.
2. **Asegurar la consistencia de los Reportes de Cierre:** Evita que se publiquen reportes o dashboards comerciales con discrepancias entre las cifras contables del negocio (capas financieras) y las cifras operativas de las tiendas físicas.
3. **Validación del Filtro Comercial de Tottus Perú:** Restringe la conciliación al ámbito de Tottus Perú (divisiones `J01` a `J11`), garantizando que no se mezclen datos no comparables o transacciones fuera del alcance comercial estándar.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef cond fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos (Multi-fuente)
    R300[(btot-pe-prd-dispoinformacion...TB_TOT_BI_PE_R300_BASE)]:::source
    R200[(btot-pe-prd-dispoinformacion...TB_TOT_BI_PE_R200)]:::source
    AGG_S[(trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES)]:::source
    AGG_PM[(trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_PAYMENT_METHODS)]:::source
    FT_V[(trf_tot_bi_pe_prd_ent.FT_VENTA)]:::source
    FT_VMP[(trf_tot_bi_pe_prd_ent.FT_VENTAMEDIOPAGO)]:::source
    PMM[(raw_tot_bi_pe_pmm_prd_dms.DWHVSKUEF)]:::source
    UNV[(tot_bi_universo.UNV_TOT_BI_PE_COMERCIAL_DETALLE)]:::source

    %% Control de Horario de las 10:00 AM
    HORA_CHECK{{"¿Hora de ejecución está<br/>en la franja condicional matutina<br/>(alrededor 10:00 AM Lima)?"}}:::cond

    %% Lógica de Negocio (UNION ALL consolidado)
    subgraph CONCILIACION_10AM ["Lógica Central One Number 10AM"]
        direction TB
        DEL["1. DELETE de la tabla para fecha _FECHA<br/>(Corte del día anterior de venta)"]:::process
        MAP_TRX["2. Agregación paralela por Nivel<br/>(DÍA / MES / AÑO)"]:::process
        FILT_COM["3. Filtro de Divisiones de Tottus PE<br/>(D.COD_DIVISION: J01 a J11)"]:::process
        EXC_LOC["4. Exclusión de locales de prueba / CD<br/>(Local != 139)"]:::process
        
        DEL --> MAP_TRX --> FILT_COM --> EXC_LOC
    end

    %% Destino Final
    TGT[("tot-corp-comer-sbx.one_number.<br/>TB_TOT_PE_VALIDACION_VENTAS")]:::target

    %% Conexiones de Datos
    R300 & R200 & AGG_S & AGG_PM --> HORA_CHECK
    FT_V & FT_VMP & PMM & UNV --> HORA_CHECK
    
    HORA_CHECK -->|SÍ| CONCILIACION_10AM
    HORA_CHECK -->|NO| END_FLOW["Fin de proceso: Fuera de Horario"]:::cond

    CONCILIACION_10AM -->|INSERT OVERWRITE| TGT
```

---

## 4. Diccionario de Datos de Validación

La tabla destino `tot-corp-comer-sbx.one_number.TB_TOT_PE_VALIDACION_VENTAS` consolida las métricas agregadas de venta y costo de cada una de las capas de negocio analizadas para su comparación side-by-side:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Origen |
|---|---|---|
| `NIVEL` | STRING | **Granularidad Temporal**: Indica si la fila evalúa el acumulado del **`DIA`**, del **`MES`** o del **`AÑO`**. |
| `DIA` | DATE | **Fecha del Día Evaluado**: Llave temporal diaria (Poblada solo si `NIVEL = 'DIA'`, de lo contrario `NULL`). |
| `MES` | INT64 | **ID del Mes Evaluado**: Llave mensual (ej. `202612`). |
| `ANIO` | INT64 | **Año Evaluado**: Año en formato numérico de 4 dígitos (ej. `2026`). |
| `V_R300_BASE` | FLOAT64 | **Venta de Reporte R300**: Suma de `VENTA_SI` de la tabla base comercial R300. |
| `CV_R300_BASE` | FLOAT64 | **Costo de Venta R300**: Suma de `COSTO_VENTA` de la tabla base comercial R300. |
| `V_R200` | FLOAT64 | **Venta de Reporte R200**: Suma de `F_MONTOVENTASINIMPUESTO` de la tabla R200. |
| `CV_R200` | FLOAT64 | **Costo de Venta R200**: Suma de `F_COSTOVENTA` de la tabla R200. |
| `V_AGG_COMMERCIAL_SALES` | FLOAT64 | **Venta Agregada Datalake**: Suma de `TRAN_NET_AMT` de la agregadora de ventas del Datalake. |
| `CV_AGG_COMMERCIAL_SALES`| FLOAT64 | **Costo Agregado Datalake**: Suma de `TRAN_COST_AMT` de la agregadora de ventas del Datalake. |
| `V_AGG_COMMERCIAL_PAYMENT_METHODS` | FLOAT64 | **Venta de Agregadora de Pagos**: Suma del neto en efectivo, CMR y otros medios (`TRAN_CASH_PYMT_NET_AMT + TRAN_CMR_PYMT_NET_AMT + TRAN_OTHER_PYMT_NET_AMT`). |
| `CV_AGG_COMMERCIAL_PAYMENT_METHODS`| FLOAT64 | **Costo de Agregadora de Pagos**: Suma de `TRAN_CASH_COST_AMT` en métodos de pago. |
| `V_FT_VENTA` | FLOAT64 | **Venta Hecho de Ventas (`FT_VENTA`)**: Sumatoria neta de transacciones del hecho de ventas. |
| `CV_FT_VENTA` | FLOAT64 | **Costo Hecho de Ventas (`FT_VENTA`)**: Sumatoria de costos de transacciones del hecho de ventas. |
| `V_FT_VENTAMEDIOPAGO` | FLOAT64 | **Venta Hecho de Métodos de Pago**: Suma del neto del hecho de medios de pago (`FT_VENTAMEDIOPAGO`). |
| `CV_FT_VENTAMEDIOPAGO` | FLOAT64 | **Costo Hecho de Métodos de Pago**: Suma del costo del hecho de medios de pago (`FT_VENTAMEDIOPAGO`). |
| `V_PMMM` | FLOAT64 | **Venta en ERP PMM**: Venta del ERP (`DWHVSKUEF`) calculada como `MONTOVENTA + MONTOREBAJA - MONTOIMPUESTO`. |
| `CV_PMMM` | FLOAT64 | **Costo en ERP PMM**: Costo registrado directo en el ERP (`MONTOCOSTO`). |
| `V_PNT_COMERCIAL` | FLOAT64 | **Venta en Universo Comercial**: Suma de venta del Universo comercial unificado. |
| `CV_PNT_COMERCIAL` | FLOAT64 | **Costo en Universo Comercial**: Suma de costo del Universo comercial unificado. |
| `V_PNT_VMP` | INT64 | **Venta PNT VMP**: Hardcodeado en `0` en esta consulta. |
| `CV_PNT_VMP` | INT64 | **Costo PNT VMP**: Hardcodeado en `0` en esta consulta. |
| `FECHA_PROCESO` | DATETIME | **Sello de Tiempo del Proceso**: Registra la hora exacta de Lima en la que se generó la conciliación de las 10:00 AM. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Aislamiento del Corte de las 10:00 AM:**
   - A diferencia de `ONE_NUMBER.sql`, este script está parametrizado para validar el estado de los sistemas en el punto horario de las 10:00 AM. Esto permite verificar de forma explícita que las recargas y regularizaciones de primera hora del día se hayan asentado correctamente en GCP.
2. **Estrategia de Reproceso (DELETE + INSERT):**
   - El script realiza una limpieza destructiva del día anterior de venta (`_FECHA`) en la tabla de validación de ventas, procediendo a re-insertar de forma limpia las sumatorias de las fuentes vigentes a esa hora.
3. **Filtro de Ámbito Comercial Tottus Perú:**
   - En todos los frentes analizados se realiza un `LEFT JOIN` hacia el maestro de jerarquías para filtrar únicamente las divisiones comerciales de Tottus Perú: `SUBSTR(COD_DIVISION, 1, 3) IN ('J01','J02','J03','J04','J05','J06','J07','J08','J09','J10','J11')`.
4. **Exclusión del Local Logístico / CD:**
   - Se repite de manera rigurosa la exclusión del local `139` para evitar que las recepciones centrales o distorsiones de distribución de mercadería afecten los números de venta neta de las salas físicas comerciales.
