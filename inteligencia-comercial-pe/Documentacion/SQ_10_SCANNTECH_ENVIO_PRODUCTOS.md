# Documentación de Proceso de Datos: SCANNTECH_ENVIO_PRODUCTOS

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `SCANNTECH_ENVIO_PRODUCTOS.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Consulta DDL/DML directa `CREATE OR REPLACE TABLE` estructurada mediante CTEs)
- **Frecuencia de Ejecución:** Diaria (Evalúa historia de ventas e inventario hasta `CURRENT_DATE('America/Lima') - 1`)
- **Proyectos/Datasets GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` (Hecho transaccional de ventas en Datalake)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_INVENTARIO` (Hecho diario de inventario físico en Datalake)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` (Maestro de atributos y jerarquía comercial de productos)
  - `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.svw_LK_PRO_SKU` (Vista autorizada del maestro de SKUs/Estilos en capa de Acceso)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.scanntech.TB_SCANNTECH_PRODUCTOS`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`SCANNTECH_ENVIO_PRODUCTOS.sql`** construye y actualiza diariamente el **Catálogo Maestro de Productos Activos (`TB_SCANNTECH_PRODUCTOS`)** que Tottus Perú sincroniza con la plataforma externa **Scanntech**.

Para asegurar la integridad del catálogo enviado al integrador externo, este pipeline resuelve cuatro necesidades críticas del negocio retail:
1. **Acotamiento al Surtido Activo (`SURTIDO_BASE`):** Evita enviar productos obsoletos filtrando únicamente aquellos SKUs que hayan tenido venta efectiva (`F_MONTOVENTA > 0`) o stock físico disponible (`F_UNIDADESINVENTARIODISPO > 0`) desde el `2024-01-01` hasta el día anterior (`T-1`).
2. **Homologación de Códigos de Barras para Estilos y Pesables (`BARCODES`):**
   - Para productos de vestuario o variaciones agrupadas bajo un código padre (donde `COD_EAN` viene vacío o en `0`), recupera todos los EANs asociados cruzando `ID_SKU = ID_ESTILO` en `svw_LK_PRO_SKU` y los agrupa en un arreglo (`ARRAY_AGG`).
   - Para productos pesables o de creación interna cuyo EAN inicia con el prefijo `'2000%'`, sustituye dicho código interno por el `COD_SKU` oficial.
3. **Normalización de Atributos Comerciales y Pesables:** Identifica los artículos de venta al peso (`ID_UNIDADMEDIDA = 12`, asignando unidad `'1kg'`), limpia caracteres especiales (`'/'` por `'|'`) en las descripciones de la jerarquía (División a Subclase y Marca) para evitar errores de parseo en APIs/archivos planos, y enriquece la descripción de marcas específicas (como `'PARAISO'`).
4. **Paginación para Integración API (`batch_id`):** Agrupa la salida en lotes exactos de **300 productos por `batch_id`** para cumplir con los límites de *payload* del servicio receptor de Scanntech.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef cte fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orquestador
    SQ["Scheduled Query:<br/>SCANNTECH_ENVIO_PRODUCTOS.sql"]:::orchestrator

    %% Fuentes de Datos
    FT_V[("trf_tot_bi_pe_prd_ent.<br/>FT_VENTA")]:::source
    FT_I[("trf_tot_bi_pe_prd_ent.<br/>FT_INVENTARIO")]:::source
    LK_PROD[("trf_tot_bi_pe_prd_ent.<br/>LK_ATR_PRODUCTO")]:::dim
    SVW_SKU[("svw_..._acc_tot_bi_pe_prd.<br/>svw_LK_PRO_SKU")]:::dim

    %% Flujo de CTEs Internos
    subgraph CTE_PIPELINE ["Pipeline de Transformación en BigQuery"]
        direction TB
        CTE_V["1. CTE VENTAS<br/>SKUs/Locales con F_MONTOVENTA > 0<br/>(2024-01-01 a Ayer | TipoTransac: 1, 30, 31)"]:::cte
        CTE_I["2. CTE INVENTARIO<br/>SKUs/Locales con Stock Dispo > 0<br/>(2024-01-01 a Ayer)"]:::cte
        CTE_SB["3. CTE SURTIDO_BASE<br/>FULL OUTER JOIN (Ventas vs Inventario)"]:::cte
        CTE_CV["4. CTE CANAL_VENTAS<br/>Agrupa por SKU y evalúa presencia en<br/>locales Digitales (114, 244) vs Presenciales"]:::cte
        CTE_CB["5. CTE CODIGO_BARRAS<br/>Para SKUs sin EAN (COALESCE = 0), recupera<br/>ARRAY_AGG de EANs hijos por ID_ESTILO"]:::cte
        CTE_BF["6. CTE BASE_FINAL<br/>Unifica SALES_CHANNELS y arreglo BARCODES<br/>(Reemplaza EAN '2000%' por COD_SKU)"]:::cte
        FINAL_SEL["7. SELECT Final + Filtros de Calidad<br/>Cruza Jerarquía, Pesables (UM=12), Marca PARAISO,<br/>Excluye SKU GENERICO y pagina cada 300 filas"]:::cte

        CTE_V & CTE_I --> CTE_SB --> CTE_CV
        CTE_CV --> CTE_CB --> CTE_BF
        CTE_CV --> CTE_BF --> FINAL_SEL
    end

    %% Tabla Destino
    TGT[("tot-corp-comer-sbx.scanntech.<br/>TB_SCANNTECH_PRODUCTOS")]:::target

    %% Conexiones
    SQ -->|Ejecuta DDL| CTE_PIPELINE
    FT_V --> CTE_V
    FT_I --> CTE_I
    LK_PROD -.->|LEFT JOIN por ID_SKU| CTE_CV
    SVW_SKU -.->|LEFT JOIN S.ID_SKU = J.ID_ESTILO| CTE_CB
    LK_PROD -.->|LEFT JOIN Atributos y Jerarquía| FINAL_SEL
    FINAL_SEL -->|CREATE OR REPLACE TABLE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.scanntech.TB_SCANNTECH_PRODUCTOS` almacena una fila única por producto con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `COD_SKU` | STRING | **Código Comercial del Producto (SKU)**: Proveniente de `J.COD_SKU` en `LK_ATR_PRODUCTO`. Actúa como identificador principal del artículo. |
| `DESCRIPTION` | STRING | **Descripción del Producto**: Si `UPPER(TRIM(J.DESC_MARCA)) = 'PARAISO'`, concatena `DESC_SKU + ' ' + DESC_MARCA`; en caso contrario usa `J.DESC_SKU`. |
| `PESABLE` | BOOL | **Indicador de Producto Pesable**: `TRUE` cuando `J.ID_UNIDADMEDIDA = 12` (venta por peso/kilogramo); `FALSE` en caso contrario. |
| `UNIDAD_MEDIDA` | STRING | **Unidad de Medida de Referencia**: Retorna `'1kg'` (en minúsculas) si `J.ID_UNIDADMEDIDA = 12`; `NULL` para productos unitarios. |
| `SALES_CHANNELS` | ARRAY\<INT64\> | **Arreglo de Canales de Venta**: Lista con el código de canal donde opera el SKU (`[6]` = Digital y Presencial, `[2]` = Solo Digital en locales `114`/`244`, `[1]` = Presencial). |
| `BARCODES` | ARRAY\<STRING\> | **Arreglo de Códigos de Barras (EAN)**: Contiene el EAN directo del SKU o la lista de EANs hijos si es un estilo (`ID_ESTILO`). Si el EAN inicia con `'2000%'`, asigna `COD_SKU`. |
| `DIVISION` | STRING | **División Comercial**: Concatenación `COD_DIVISION + ' ' + DESC_DIVISION`, reemplazando `'/'` por `'|'`. |
| `DEPARTAMENTO` | STRING | **Departamento Comercial**: Concatenación `COD_DEPARTAMENTO + ' ' + DESC_DEPARTAMENTO`, reemplazando `'/'` por `'|'`. |
| `SUBDEPARTAMENTO` | STRING | **Subdepartamento Comercial**: Concatenación `COD_SUBDEPARTAMENTO + ' ' + DESC_SUBDEPARTAMENTO`, reemplazando `'/'` por `'|'`. |
| `CLASE` | STRING | **Clase Comercial**: Concatenación `COD_CLASE + ' ' + DESC_CLASE`, reemplazando `'/'` por `'|'`. |
| `SUBCLASE` | STRING | **Subclase Comercial**: Concatenación `COD_SUBCLASE + ' ' + DESC_SUBCLASE`, reemplazando `'/'` por `'|'`. |
| `DESC_MARCA` | STRING | **Marca del Producto**: Nombre de la marca (`J.DESC_MARCA`) con caracteres `'/'` reemplazados por `'|'`. |
| `DESC_PROVEEDOR` | STRING | **Nombre del Proveedor**: Razón social o descripción del proveedor principal desde `LK_ATR_PRODUCTO`. |
| `DETAILED_TAXES` | STRING / NULL | **Impuestos Detallados**: Campo reservado en `NULL` para compatibilidad con el esquema de Scanntech. |
| `STATUS_PRICING` | STRING / NULL | **Estado de Pricing**: Campo reservado en `NULL` para compatibilidad con el esquema de Scanntech. |
| `REGISTRATION_DATE` | DATE / DATETIME | **Fecha de Registro / Alta**: Toma la fecha de creación `J.F_CREACION`; si es nula, usa la fecha de actualización de estado `J.FEC_ACT_ESTADO`. |
| `batch_id` | INT64 | **ID de Lote de Envío**: Calculado como `CAST(FLOOR((ROW_NUMBER() OVER (ORDER BY S.ID_SKU) - 1) / 300) + 1 AS INT64)`. Agrupa de 300 en 300 registros por lote. |
| `COD_ESTILO` | STRING | **Código de Estilo**: Identificador de agrupación textil/calzado proveniente de `J.COD_ESTILO`. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Tratamiento Especial de Códigos Internos de Balanza (`LIKE '2000%'`):**
   - En supermercados, los códigos EAN que comienzan con el prefijo `2000` son códigos internos variables impresos por las balanzas de perecibles. Para evitar enviar códigos temporales inválidos a Scanntech, la regla `IF(CAST(COD_EAN AS STRING) LIKE '2000%', COD_SKU, CAST(COD_EAN AS STRING))` fuerza el envío del `COD_SKU` maestro.
2. **Desglose de Estilos Padre a SKUs Hijos (`CODIGO_BARRAS`):**
   - Cuando un artículo en `LK_ATR_PRODUCTO` no posee código EAN (`COALESCE(S.COD_EAN, 0) = 0`), el proceso cruza su `ID_SKU` contra el campo `ID_ESTILO` de la vista `svw_LK_PRO_SKU`, empaquetando todos los códigos de barras asociados mediante `ARRAY_AGG`.
3. **Filtros de Exclusión de Basura / Genéricos:**
   - Se excluyen explícitamente registros dummy o de ajuste interno mediante las tres condiciones del `WHERE` final:
     - `S.ID_SKU <> 0`
     - `J.COD_SKU IS NOT NULL`
     - `UPPER(J.DESC_SKU) NOT LIKE '%SKU GENERICO%'`
4. **Regla Particular de Marca (`PARAISO`):**
   - Para los productos cuya marca es `'PARAISO'`, se concatena explícitamente el nombre de la marca al final de la descripción del SKU (`CONCAT(J.DESC_SKU, ' ', J.DESC_MARCA)`) para facilitar su identificación por parte del motor de homologación de Scanntech.
5. **⚠️ Observaciones Técnicas y Oportunidades de Mejora en el SQL:**
   - **Condición de Canal `SALES_CHANNELS = [6]` ('Digital y Presencial'):** En el CTE `CANAL_VENTAS`, al agrupar a nivel de producto (`GROUP BY 1, 2, 3`), un mismo SKU suele venderse en múltiples tiendas físicas (ej. 50 locales fuera de `114, 244`). La condición `AND COUNTIF(ID_LOCALFISICO NOT IN (114, 244)) = 1` exige que el producto se haya vendido exactamente en **una sola** tienda presencial para asignarle el canal `6`. Si se vendió en 2 o más tiendas presenciales y además en digital (`114` o `244`), cae en el `ELSE 1` (solo Presencial). Cambiar `= 1` por `>= 1` corregiría la detección omnicanal para productos vendidos en múltiples tiendas físicas y digitales.
   - **Uso de `SELECT DISTINCT` con columnas `ARRAY` (`SALES_CHANNELS`, `BARCODES`):** En BigQuery, ejecutar `SELECT DISTINCT` sobre columnas de tipo `ARRAY` puede arrojar error de ejecución (`Grouping by expressions of type ARRAY is not allowed`) si no se convierten o si el optimizador intenta agrupar por ellas, además de que `ROW_NUMBER() OVER (ORDER BY S.ID_SKU)` ya hace que cada fila tenga un número secuencial antes del `DISTINCT`.
