# Documentación de Proceso de Datos: SCANNTECH_ENVIO_PRECIO

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `SCANNTECH_ENVIO_PRECIO.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Consulta DDL/DML directa `CREATE OR REPLACE TABLE` estructurada mediante CTEs)
- **Frecuencia de Ejecución:** Diaria (Consume precios del día en curso `CURRENT_DATE('America/Lima')` e historia de ventas/inventario hasta `T-1`)
- **Proyectos/Datasets GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` (Hecho transaccional de ventas en Datalake)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_INVENTARIO` (Hecho diario de inventario físico en Datalake)
  - `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO` (Tabla de precios regulares y vigentes en Sandbox de Inteligencia Comercial)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.Temporal_AC.tb_scanntech_precios`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`SCANNTECH_ENVIO_PRECIO.sql`** genera la tabla maestra diaria de **Precios Vigentes y Regulares por Tienda y Producto (`tb_scanntech_precios`)** para su integración con la plataforma externa **Scanntech**.

Para optimizar el volumen de datos transmitidos y enviar únicamente combinaciones de Producto-Tienda comercialmente activas, el proceso implementa una regla de negocio de depuración previa:
1. **Determinación de Surtido Activo Real (`SURTIDO_BASE`):** En lugar de enviar todo el catálogo histórico inactivo, el script identifica todos los pares `(ID_LOCALFISICO, ID_SKU)` que hayan registrado **al menos una venta comercial** o que hayan tenido **al menos una unidad de stock disponible (`F_UNIDADESINVENTARIODISPO > 0`)** desde el `2024-01-01` hasta el día anterior (`CURRENT_DATE - 1`).
2. **Captura del Precio del Día (`FT_PRECIO`):** Cruza el universo activo contra la foto de precios del día actual (`CURRENT_DATE('America/Lima')`), extrayendo tanto el **Precio Vigente en caja (`PRICE` / `PRECIOVIG`)** como el **Precio Regular de lista (`ORIGINAL_PRICE` / `PRECIOREG`)**, lo que permite a Scanntech identificar descuentos y profundidad promocional.
3. **Tipificación de Canal y Particionamiento por Lotes (`batch_id`):** Clasifica los registros según si pertenecen a tiendas/bodegas digitales (`114`, `244`) o tiendas físicas presenciales, fija la moneda en Soles Peruanos (ISO `604`) y divide el resultado final en `10,000` buckets (`NTILE(10000)`) para facilitar la extracción paginada hacia las APIs o SFTP de Scanntech sin saturar la red.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef sbxsource fill:#00695C,stroke:#004D40,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef cte fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orquestador
    SQ["Scheduled Query:<br/>SCANNTECH_ENVIO_PRECIO.sql"]:::orchestrator

    %% Fuentes de Datos
    FT_V[("trf_tot_bi_pe_prd_ent.<br/>FT_VENTA")]:::source
    FT_I[("trf_tot_bi_pe_prd_ent.<br/>FT_INVENTARIO")]:::source
    FT_P[("tot-corp-comer-sbx.ic_tottus_pe.<br/>FT_PRECIO")]:::sbxsource

    %% Flujo de CTEs Internos
    subgraph CTE_PIPELINE ["Pipeline de Transformación en BigQuery"]
        direction TB
        CTE_V["1. CTE VENTAS<br/>SELECT DISTINCT ID_LOCALFISICO, ID_SKU<br/>(2024-01-01 a Ayer | TipoTransac: 1, 30, 31)"]:::cte
        CTE_I["2. CTE INVENTARIO<br/>SELECT DISTINCT ID_LOCALFISICO, ID_SKU<br/>(2024-01-01 a Ayer | Stock Dispo > 0)"]:::cte
        CTE_SB["3. CTE SURTIDO_BASE<br/>FULL OUTER JOIN (Ventas vs Inventario)<br/>COALESCE de Local y SKU"]:::cte
        CTE_TF["4. CTE TABLA_FINAL<br/>INNER JOIN con FT_PRECIO (Día Actual)<br/>Cálculo de SALES_CHANNEL (Locales 114, 244)<br/>Moneda '604' y Suma de Precios"]:::cte
        BATCH["5. Paginación Final<br/>NTILE(10000) OVER (ORDER BY ID_LOCALFISICO, PRODUCT_ID)"]:::cte

        CTE_V & CTE_I --> CTE_SB
        CTE_SB --> CTE_TF --> BATCH
    end

    %% Tabla Destino
    TGT[("tot-corp-comer-sbx.Temporal_AC.<br/>tb_scanntech_precios")]:::target

    %% Conexiones
    SQ -->|Ejecuta DDL| CTE_PIPELINE
    FT_V --> CTE_V
    FT_I --> CTE_I
    FT_P -->|ID_DIAANALISIS = HOY| CTE_TF
    BATCH -->|CREATE OR REPLACE TABLE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.Temporal_AC.tb_scanntech_precios` genera la estructura exacta requerida por el conector de precios de Scanntech:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `PRODUCT_ID` | INT64 / STRING | **ID de Producto (SKU)**: Proveniente de `S.ID_SKU`. Identifica el artículo dentro del catálogo de Tottus Perú. |
| `ID_LOCALFISICO` | INT64 | **ID de Local Físico**: Proveniente de `S.ID_LOCALFISICO`. Identifica la tienda o nodo logístico donde rige el precio. |
| `SALES_CHANNEL` | INT64 | **Código de Canal de Venta**: Clasificación numérica del canal (`6` = Digital & Presencial, `2` = Digital para locales `114` y `244`, `1` = Presencial para el resto de tiendas). |
| `SALES_CHANNEL_DESCRIPTION` | STRING | **Descripción del Canal de Venta**: Etiqueta descriptiva del canal (`'DIGITAL & PRESENCIAL'`, `'DIGITAL'` o `'PRESENCIAL'`). |
| `CURRENCY_ID` | STRING | **Código de Moneda ISO**: Constante `'604'`, correspondiente al código numérico ISO 4217 para el **Sol Peruano (PEN)**. |
| `PRICE` | FLOAT64 | **Precio Vigente de Venta**: Calculado como `SUM(P.PRECIOVIG)` desde `FT_PRECIO` para el día actual. Representa el precio efectivo de cobro en caja. |
| `ORIGINAL_PRICE` | FLOAT64 | **Precio Regular / Original**: Calculado como `SUM(P.PRECIOREG)` desde `FT_PRECIO` para el día actual. Representa el precio de lista sin descuento promocional. |
| `batch_id` | INT64 | **Identificador de Lote (Partición de Envío)**: Generado mediante `NTILE(10000) OVER (ORDER BY ID_LOCALFISICO, PRODUCT_ID)`. Divide la tabla en 10,000 bloques uniformes para procesamiento por lotes. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Criterio de Pertenencia al Surtido Activo (`SURTIDO_BASE`):**
   - Un SKU en una tienda solo se envía a Scanntech si tuvo actividad comercial real (venta con `ID_TIPOTRANSACVENTA IN (1, 30, 31)`) **O** disponibilidad física en góndola/almacén (`F_UNIDADESINVENTARIODISPO > 0`) desde el `'2024-01-01'` hasta `CURRENT_DATE('America/Lima') - 1`.
   - El uso de `FULL OUTER JOIN` con `COALESCE` asegura que productos recién ingresados al inventario que aún no registran su primera venta (o viceversa, productos vendidos hoy cuyo stock cerró en cero) sean incluidos sin pérdida de cobertura.
2. **Sincronización con Precios del Día (`ID_DIAANALISIS = CURRENT_DATE`):**
   - A diferencia de las ventas e inventario que miran hasta `T-1`, el cruce con `tot-corp-comer-sbx.ic_tottus_pe.FT_PRECIO` exige estrictamente la foto del día en curso (`CURRENT_DATE('America/Lima')`). Si `FT_PRECIO` no ha cargado el día actual al momento de correr esta Scheduled Query, el `INNER JOIN` devolverá 0 registros.
3. **Identificación de Nodos Digitales (`ID_LOCALFISICO IN (114, 244)`):**
   - Los locales `114` y `244` son tratados como nodos del canal **Digital** (`SALES_CHANNEL = 2`), mientras que cualquier otro local físico recibe la clasificación **Presencial** (`SALES_CHANNEL = 1`).
4. **⚠️ Observaciones Técnicas y Oportunidades de Mejora en el SQL:**
   - **Condición inalcanzable en `SALES_CHANNEL = 6` ('DIGITAL & PRESENCIAL'):** Dado que el `GROUP BY` de `TABLA_FINAL` agrupa por `S.ID_SKU, S.ID_LOCALFISICO`, cada grupo evalúa un único `ID_LOCALFISICO` a la vez. Por ende, para una fila agrupada por local, `ID_LOCALFISICO` nunca puede estar simultáneamente dentro de `(114, 244)` y fuera de `(114, 244)`. Como resultado, la rama `WHEN ... THEN 6 ('DIGITAL & PRESENCIAL')` nunca se cumple a nivel de local individual, clasificando siempre en `2 ('DIGITAL')` o `1 ('PRESENCIAL')`.
   - **Agregación `SUM(PRECIOVIG)` y `SUM(PRECIOREG)`:** Se utiliza `SUM()` al agrupar por `ID_SKU` e `ID_LOCALFISICO`. Esto asume que `FT_PRECIO` tiene llave única por `(ID_DIAANALISIS, ID_LOCALFISICO, ID_SKU)`. Si existieran registros duplicados para un mismo SKU-Local en `FT_PRECIO`, el `SUM` duplicaría el precio unitario; usar `MAX()` o `AVG()` podría ser una salvaguarda defensiva recomendable.
   - **Ventana histórica con fecha fija (`'2024-01-01'`):** La fecha de inicio `'2024-01-01'` está hardcodeada (con la fórmula dinámica `DATE_TRUNC` comentada). Con el paso del tiempo, escanear desde 2024 en `FT_VENTA` y `FT_INVENTARIO` incrementa los bytes procesados en BigQuery.
