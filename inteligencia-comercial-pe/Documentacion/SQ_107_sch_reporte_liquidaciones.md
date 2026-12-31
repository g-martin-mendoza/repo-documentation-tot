# Documentación de Proceso de Datos: sch_reporte_liquidaciones (Orquestador Secuencial)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `sch_reporte_liquidaciones.sql` (Orquestador)
- **Rutinas Asociadas (Stored Procedures en Cadena):**
  1. `tot-corp-comer-sbx.ic_tottus_pe.sp_base_consolidado_liquidaciones(DATE_INI)`
  2. `tot-corp-comer-sbx.ic_tottus_pe.sp_reporte_consolidado_liquidaciones(DATE_INI)`
- **Parámetro de Entrada:** `DATE_INI` (Fecha de inicio para la ventana de reproceso dinámico)
- **Frecuencia de Ejecución:** Diaria / Programada
- **Proyecto/Dataset GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent` (Datalake - Capa de Transformación)
  - `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd` (Datalake - Capa de Acceso)
- **Proyecto/Dataset GCP Intermedio y Destino:**
  - *Intermedio:* `tot-corp-comer-sbx.ic_tottus_pe.base_consolidado_liquidaciones`
  - *Final / Consumo:* `tot-corp-comer-sbx.ic_tottus_pe.reporte_consolidado_liquidaciones`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

Esta Scheduled Query es el orquestador maestro encargado de ejecutar la cadena de procesamiento completa del **Reporte Consolidado de Liquidaciones**. En el retail de Tottus Perú, la gestión de remates y liquidaciones es esencial para monetizar inventario antes de su obsolescencia y controlar las pérdidas por mermas conocidas.

El flujo se divide en dos fases funcionales:
1. **Fase 1 - Consolidación de Base Operativa (`sp_base_consolidado_liquidaciones`):**  
   Extrae y homogeniza las transacciones de venta bajo códigos de liquidación y los movimientos de bajas/mermas desde el Datalake (`AGG_COMMERCIAL_SALES`, `AGG_ADJUST_INVENTORY`) a partir de la fecha de inicio (`DATE_INI`), depositándolas en una tabla base detallada.
2. **Fase 2 - Modelado de Reporte Ejecutivo (`sp_reporte_consolidado_liquidaciones`):**  
   Consume la tabla base generada en el Paso 1, enriqueciéndola con la jerarquía comercial (`LK_ATR_PRODUCTO`), métricas de recuperación de costo, porcentajes de merma y agregaciones temporales para alimentar de manera directa los dashboards de seguimiento comercial.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef step1 fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef step2 fill:#9C27B0,stroke:#6A1B9A,stroke-width:2px,color:#fff;
    classDef interm fill:#009688,stroke:#004D40,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Scheduled Query Orquestador
    SQ["Scheduled Query:<br/>sch_reporte_liquidaciones.sql"]:::orchestrator

    %% Fuentes Datalake
    F_SALES[(trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES)]:::source
    F_ADJ[(trf_tot_bi_pe_prd_ent.AGG_ADJUST_INVENTORY)]:::source
    LK_PROD[(trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO)]:::dim
    LK_TIME[(acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS)]:::dim

    %% Subgraph Rutina 1
    subgraph RUTINA_1 ["1. CALL sp_base_consolidado_liquidaciones(DATE_INI)"]
        direction TB
        EXTRACT["Extraer transacciones promocionales<br/>y mermas valorizadas desde DATE_INI"]:::step1
        CLEAN["Filtrar locales comparables<br/>(Excluir prueba / logísticos)"]:::step1
        INS_BASE["Generar consolidado transaccional"]:::step1
        EXTRACT --> CLEAN --> INS_BASE
    end

    %% Tabla Intermedia
    T_BASE[("ic_tottus_pe.<br/>base_consolidado_liquidaciones")]:::interm

    %% Subgraph Rutina 2
    subgraph RUTINA_2 ["2. CALL sp_reporte_consolidado_liquidaciones(DATE_INI)"]
        direction TB
        READ_BASE["Leer tabla base_consolidado_liquidaciones"]:::step2
        JOIN_HIER["Cruzar con jerarquía comercial<br/>(División, Departamento, Clase)"]:::step2
        CALC_KPIS["Calcular ratios de recuperación<br/>y porcentajes de merma"]:::step2
        READ_BASE --> JOIN_HIER --> CALC_KPIS
    end

    %% Destino Final
    T_FINAL[("ic_tottus_pe.<br/>reporte_consolidado_liquidaciones")]:::target

    %% Orquestación y Conexiones
    SQ -->|Paso 1: CALL| RUTINA_1
    F_SALES & F_ADJ --> EXTRACT
    INS_BASE -->|INSERT / TRUNCATE| T_BASE

    T_BASE -->|Paso 2: CALL| RUTINA_2
    LK_PROD -.-> JOIN_HIER
    LK_TIME -.-> JOIN_HIER
    CALC_KPIS -->|INSERT OVERWRITE| T_FINAL
```

---

## 4. Diccionario de Datos del Proceso

### A. Tabla Intermedia: `base_consolidado_liquidaciones` (Generada por Rutina 1)
Consolida el detalle transaccional de liquidaciones por fecha, local y SKU:

| Campo Técnico | Tipo de Dato | Descripción de Negocio |
|---|---|---|
| `FECHA_MOVIMIENTO` | DATE | Fecha del movimiento de venta o ajuste físico. |
| `ID_LOCAL` | INT64 | Identificador único de la tienda de Tottus Perú. |
| `ID_SKU` | STRING | Código único del producto. |
| `CANTIDAD_LIQUIDADA` | FLOAT64 | Volumen de unidades vendidas a precio de remate/saldo. |
| `MONTO_VENTA_LIQ_SI` | FLOAT64 | Ingreso neto en cajas (sin IGV) por liquidaciones. |
| `COSTO_MERCADERIA_LIQ` | FLOAT64 | Costo total de adquisición de la mercadería liquidada. |
| `MONTO_BAJAS_LIQ` | FLOAT64 | Costo de las piezas mermadas no recuperadas. |
| `ID_TIPO_LIQUIDACION` | INT64 | Código de clasificación de la liquidación. |

### B. Tabla Final: `reporte_consolidado_liquidaciones` (Generada por Rutina 2)
Almacena la vista analítica para reportes comerciales y tableros en Looker:

| Campo Técnico | Tipo de Dato | Descripción de Negocio |
|---|---|---|
| `PERIODO_ANALISIS` | DATE / STRING | Llave temporal agregada (Día / Mes). |
| `ID_LOCAL` | INT64 | Identificador de la tienda física. |
| `COD_DIVISION` | STRING | Código de la división comercial (ej: `J01`, `J02`). |
| `COD_DEPARTAMENTO` | STRING | Clasificación departamental del producto. |
| `VENTA_LIQ_NETA` | FLOAT64 | Venta neta consolidada en liquidación. |
| `COSTO_LIQ` | FLOAT64 | Costo consolidado de los artículos liquidados. |
| `MARGEN_LIQ_PCT` | FLOAT64 | Margen comercial obtenido sobre los saldos. |
| `VALORIZACION_MERMA` | FLOAT64 | Pérdida monetaria acumulada por mermas en liquidación. |
| `PCT_RECUPERACION_COSTO` | FLOAT64 | Ratio de costo recuperado vs merma total. |

---

## 5. Reglas de Negocio, Filtros Críticos y Dependencias

1. **Dependencia Fuerte Secuencial:**  
   La rutina `sp_reporte_consolidado_liquidaciones` depende estrictamente del éxito de `sp_base_consolidado_liquidaciones`. Si la primera rutina falla o se interrumpe, el reporte final no se procesa, protegiendo la consistencia de los tableros.
2. **Ventana de Reproceso con `DATE_INI`:**  
   Ambos procedimientos reciben como parámetro la variable `DATE_INI`. Esto permite que la Scheduled Query reprocese días anteriores para absorber actualizaciones retroactivas de ajustes contables de inventario o devoluciones en cajas.
3. **Filtro de Locales y Transacciones:**  
   Se excluyen locales no comerciales (locales de prueba o centros de distribución) y solo se computan transacciones con flags comerciales autorizados de liquidación.
