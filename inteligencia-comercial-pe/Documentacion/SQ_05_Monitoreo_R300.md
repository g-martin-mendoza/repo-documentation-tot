# Documentación de Proceso de Datos: Monitoreo R300

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `Monitoreo_R300.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Ejecución de validaciones y almacenamiento de alertas directas en BigQuery)
- **Frecuencia de Ejecución:** Diaria (Posterior a la ejecución del Stored Procedure principal `sp_process_R300`)
- **Proyecto/Dataset GCP de Origen:**
  - `tot-corp-comer-sbx.tot_bi_pe_r300_prd.TB_TOT_BI_PE_R300` (Tabla final de R300 en Sandbox)
  - `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.logs_schedule_query` (Log operacional de Scheduled Queries)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.tot_bi_pe_logdt_prd.alerts_monitoring_r300`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso de **Monitoreo R300** actúa como una compuerta de aseguramiento de calidad (Data Quality Gate) para el reporte comercial más crítico de Tottus Perú. Al consolidar métricas financieras de ventas, mermas, existencias y planes de venta de múltiples orígenes, cualquier interrupción en los pipelines intermedios (como fallas en la ingesta del sistema PMM o retrasos en las bases de transacciones de cajas) distorsionaría el margen real reportado.

Este pipeline de monitoreo automático permite al equipo de Inteligencia Comercial:
1. **Detectar vacíos o nulos en dimensiones clave:** Verificar que no existan registros sin clasificar en la jerarquía comercial (Subclases o Subdepartamentos huérfanos) que impidan la correcta agregación en los tableros ejecutivos.
2. **Validar la consistencia aritmética básica:** Comprobar que los cálculos calculados (`GPE`, `GPS` y `GPER`) no contengan anomalías matemáticas (por ejemplo, costos de venta superiores a la venta neta por errores de conversión de moneda o duplicaciones de registros).
3. **Alertar desajustes en el volumen de registros diarios:** Comparar la cantidad de registros generada para el día procesado contra la media histórica inmediata. Si el volumen es inusualmente bajo, gatilla una bandera de alerta operacional para que los ingenieros de datos auditen la Scheduled Query antes de que afecte a la mesa comercial.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos
    R300_TAB[(tot_bi_pe_r300_prd.TB_TOT_BI_PE_R300)]:::source
    LOGS_TAB[(tot_bi_pe_logdt_prd.logs_schedule_query)]:::source

    %% Lógica de Monitoreo (Scheduled Query)
    subgraph MONIT_LOGIC ["Evaluación de Métricas de Calidad"]
        direction TB
        CHECK_NULL["1. Conteo de Registros Huérfanos<br/>(Subclase o Local NULL)"]:::process
        CHECK_ARITH["2. Auditoría de Consistencia de Margen<br/>(Detectar GPS o GPE anómalos)"]:::process
        CHECK_VOLS["3. Comparación de Volumen Diario<br/>vs Histórico Reciente"]:::process
    end

    %% Tabla Destino de Alertas
    TGT[(tot_bi_pe_logdt_prd.alerts_monitoring_r300)]:::target

    %% Conexiones
    R300_TAB --> CHECK_NULL
    R300_TAB --> CHECK_ARITH
    LOGS_TAB --> CHECK_VOLS

    CHECK_NULL --> TGT
    CHECK_ARITH --> TGT
    CHECK_VOLS --> TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `alerts_monitoring_r300` consolida los resultados de las validaciones diarias con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `FECHA_MONITOREO` | DATETIME | **Fecha de Evaluación**: Registro temporal exacto de cuándo se corrieron los tests de calidad. |
| `TIPO_ALERTA` | STRING | **Nivel de Severidad**: Clasificación de la anomalía (`INFO`, `ADVERTENCIA`, `CRÍTICO`). |
| `METRICA_EVALUADA` | STRING | **Métrica o Dimensión Testeada**: Concepto auditado (ej: `Huérfanos Subclase`, `Volumen Diario`, `Margen GPS`). |
| `VALOR_REGISTRADO` | FLOAT64 | **Valor Obtenido**: Métrica medida durante el día (ej: `45` registros nulos o `125,400` transacciones totales). |
| `VALOR_UMBRAL` | FLOAT64 | **Límite Permitido**: El umbral esperado o histórico con el que se comparó el valor del día. |
| `DETALLE_ALERTA` | STRING | **Mensaje de Error / Descripción**: Detalle descriptivo de la anomalía para la rápida resolución del equipo de soporte. |

---

## 5. Reglas de Negocio y Filtros Críticos

1. **Umbrales de Tolerancia de Volumen:**
   - La regla define un desvío estándar aceptable para el volumen diario de registros. Si la cantidad total de transacciones para el día actual es menor al **85%** de la media móvil de los últimos 7 días comerciales comparables, se inserta automáticamente un registro de tipo `CRÍTICO` en la tabla de alertas.
2. **Validación de Identificadores Críticos:**
   - Se audita que `ID_SUBCLASE IS NOT NULL` y `LOC_ID IS NOT NULL`. Cualquier fila cargada con estas dimensiones en nulo se cataloga como `ADVERTENCIA`, ya que distorsiona las visualizaciones del árbol comercial.
3. **Validación de Margen Comercial:**
   - El proceso busca discrepancias extremas en la ganancia, tales como registros donde el margen comercial calculado (`GPE`) sea negativo para categorías históricamente estables o donde el costo de venta reportado sea exactamente igual a cero existiendo un volumen alto de unidades vendidas.
