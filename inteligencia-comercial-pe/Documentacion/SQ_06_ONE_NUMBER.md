# Documentación de Proceso de Datos: ONE_NUMBER (Conciliación de Ventas)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `ONE_NUMBER.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Script de validación multi-tabla directo con control de flujo condicional)
- **Frecuencia de Ejecución:** Diaria (Restringida dinámicamente por ventana horaria entre las **06:00 y las 13:59 horas**, huso horario `America/Lima`)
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

En operaciones de retail de gran escala como Tottus, es común que distintos sistemas reporten métricas de ventas con desfases o variaciones debido a la naturaleza de sus procesos (ej. diferencias en redondeos, filtros de locales, exclusiones transaccionales o tiempos de carga). El término **"One Number"** hace referencia al principio de gobierno de datos que busca consolidar **una única verdad financiera y comercial** para la toma de decisiones.

Este proceso ejecuta una auditoría de datos en tres niveles de granularidad temporal (**Día anterior, Mes actual acumulado y Año en curso**) para calcular sumatorias paralelas de Ventas (sin IGV) y Costos de Venta. 

Este pipeline permite al equipo de Customer & Data:
1. **Verificar la consistencia del Datalake vs ERP PMM:** Valida que lo cargado en el Datalake (`FT_VENTA`, `AGG_COMMERCIAL_SALES`) coincida con las fuentes del core operacional (`DWHVSKUEF` de PMM).
2. **Garantizar la integridad de los reportes estrella (R300 vs R200):** Asegura que el reporte de rentabilidad y margen R300 no se desvíe numéricamente respecto a la contabilidad del R200.
3. **Monitoreo de Medios de Pago:** Compara la venta reportada comercialmente frente a lo recaudado por transacciones de pago (`AGG_COMMERCIAL_PAYMENT_METHODS`).
4. **Acotamiento Comercial Estricto:** Aplica un filtro geográfico y comercial homogéneo a todas las fuentes, asegurando que solo se comparen divisiones de Tottus Perú (`J01` a `J11`) y excluyendo locales logísticos (`139`), permitiendo una validación comparable (manzanas con manzanas).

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

    %% Control de Horario (Gatekeeper)
    HORA_CHECK{{"¿Hora de ejecución está<br/>entre las 06:00 y 13:59 LIMA?"}}:::cond

    %% Lógica de Negocio (UNION ALL consolidado)
    subgraph CONCILIACION ["Lógica Central One Number"]
        direction TB
        DEL["1. DELETE de la tabla para fecha _FECHA<br/>(Día anterior de venta)"]:::process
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
    
    HORA_CHECK -->|SÍ| CONCILIACION
    HORA_CHECK -->|NO| END_FLOW["Fin de proceso: Fuera de Horario"]:::cond

    CONCILIACION -->|INSERT OVERWRITE| TGT
```

---

## 4. Diccionario de Datos de Validación

La tabla `tot-corp-comer-sbx.one_number.TB_TOT_PE_VALIDACION_VENTAS` almacena los acumulados de venta y costo calculados de forma idéntica en cada una de las capas para permitir cruces directos en tableros de control de calidad de datos:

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
| `FECHA_PROCESO` | DATETIME | **Sello de Tiempo del Proceso**: Registra la hora exacta de Lima en la que se generó la conciliación. |

---

## 5. Reglas de Negocio, Filtros Críticos y Ventana Horaria

1. **Gatekeeper Horario de Ejecución:**
   - Para optimizar recursos y evitar consultas innecesarias fuera de las horas críticas de reportabilidad matutina, el script cuenta con un bloque condicional: `IF current_hour BETWEEN 6 AND 13 THEN ...`. 
   - El proceso solo modificará la tabla de validación de ventas si se ejecuta dentro de esa ventana de tiempo (6:00 AM a 1:59 PM). De lo contrario, retorna un mensaje inofensivo `'Fuera de horario'` sin consumir cómputo.
2. **Filtro de Ámbito Comercial Tottus Perú:**
   - En todas las consultas y orígenes se realiza un `LEFT JOIN` hacia el maestro de jerarquías para filtrar únicamente las divisiones comerciales de Tottus Perú: `SUBSTR(COD_DIVISION, 1, 3) IN ('J01','J02','J03','J04','J05','J06','J07','J08','J09','J10','J11')` (Corresponde a Alimentos, No Alimentos, Perecederos, etc.).
3. **Exclusión Estándar de Canal de Prueba/Logístico:**
   - Se repite de manera rigurosa la exclusión del local `139` para evitar que las recepciones centrales o distorsiones de distribución afecten los números de venta neta de las salas físicas comerciales.
4. **Acumulación de Fechas Dinámicas (`_FECHA`):**
   - El script evalúa el día anterior de venta (`DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)`).
   - Para el nivel `MES`, calcula acumulados desde el primer día del mes actual hasta ayer (`DATE_TRUNC(_FECHA, MONTH) AND _FECHA`).
   - Para el nivel `AÑO`, calcula acumulados desde el primer día del año actual hasta ayer (`DATE_TRUNC(_FECHA, YEAR) AND _FECHA`).
