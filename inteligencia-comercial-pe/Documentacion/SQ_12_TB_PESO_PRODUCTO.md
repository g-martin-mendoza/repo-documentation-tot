# Documentación de Proceso de Datos: TB_PESO_PRODUCTO (Atributos Físicos PMM)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `TB_PESO_PRODUCTO.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Consulta DDL/DML directa `CREATE OR REPLACE TABLE` con cálculo de marca de agua temporal en variable)
- **Frecuencia de Ejecución:** Diaria / Programada (Posterior a la carga/sincronización diaria de la tabla cruda de PMM)
- **Proyecto/Dataset GCP de Origen:** `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.FAPRDEXT2E` (Tabla maestra cruda de extensión de atributos de productos en el ERP PMM)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.ic_tottus_pe.TB_PESO_PRODUCTO` (Sandbox de Inteligencia Comercial)
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`TB_PESO_PRODUCTO.sql`** extrae y pone a disposición del Sandbox de Inteligencia Comercial la foto activa más reciente de los **pesos, dimensiones y atributos físicos de empaque de los productos (SKUs)** configurados en el ERP central PMM.

En el sector retail y de supermercados, la disponibilidad de datos precisos sobre las dimensiones físicas de la mercadería tiene un impacto directo en las operaciones comerciales, logísticas y de canales digitales:
1. **Logística y Cubicaje de Distribución:** El peso bruto, altura, ancho y profundidad de cada SKU son insumos esenciales para que los sistemas de transporte calculen el cubicaje teórico de los camiones de reparto y la distribución de carga en los Centros de Distribución (CD).
2. **Operación de Despacho a Domicilio (Home Delivery / E-commerce):** Permite a los algoritmos de e-commerce estimar el peso total de un pedido de un cliente y calcular de manera automática el costo de envío o asignar el tipo de vehículo adecuado (moto, auto, camión de reparto).
3. **Auditoría de Merma y Control de Pérdidas:** Permite realizar cálculos de conversión teórica de peso a unidades en productos pesables de perecibles (Carnes, Verduras, Fiambres) para controlar diferencias de inventario y mermas operativas.
4. **Seguridad en Self-Checkouts (Cajas de Auto-atención):** La base de pesos netos y brutos alimenta las balanzas de seguridad de las cajas de auto-servicio para validar que el peso del producto colocado en la bolsa coincida teóricamente con el código de barras escaneado por el cliente.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef raw fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Origen de Datos (Raw Datalake ERP PMM)
    RAW_TAB[("raw_tot_bi_pe_pmm_prd_dms.<br/>FAPRDEXT2E")]:::raw

    %% Orquestador
    SQ["Scheduled Query:<br/>TB_PESO_PRODUCTO.sql"]:::orchestrator

    %% Transformación y Carga
    subgraph ET_LOGIC ["Pipeline de Carga por Marca de Agua"]
        direction TB
        MAX_DATE["1. Calcular última fecha disponible:<br/>SET MAX_FECHA_PROCESO = MAX(FECHA_PROCESO)"]:::process
        FILTER_MAX["2. Filtrar registros:<br/>WHERE FECHA_PROCESO = MAX_FECHA_PROCESO"]:::process
        
        MAX_DATE --> FILTER_MAX
    end

    %% Destino Final
    TGT[("tot-corp-comer-sbx.ic_tottus_pe.<br/>TB_PESO_PRODUCTO")]:::target

    %% Conexiones
    SQ --> ET_LOGIC
    RAW_TAB --> MAX_DATE
    RAW_TAB --> FILTER_MAX
    FILTER_MAX -->|CREATE OR REPLACE TABLE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.ic_tottus_pe.TB_PESO_PRODUCTO` hereda de forma íntegra el esquema físico de la tabla cruda del ERP PMM (`FAPRDEXT2E`), de la cual se destacan las siguientes columnas operacionales y métricas:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Origen |
|---|---|---|
| `FECHA_PROCESO` | DATE | **Fecha de Carga de la Foto**: Corresponde a la fecha de sincronización del registro desde PMM. Equivale a la variable calculada `MAX_FECHA_PROCESO` en la corrida. |
| `IDPRODUCTO` / `COD_SKU` | STRING / INT64 | **Código de SKU**: Identificador maestro del producto en el ERP PMM, llave de cruzamiento con `LK_ATR_PRODUCTO`. |
| `PESO_NETO` | FLOAT64 | **Peso Neto del Artículo**: Peso real del producto sin incluir el material de empaque o caja de embalaje. |
| `PESO_BRUTO` | FLOAT64 | **Peso Bruto del Artículo**: Peso del producto incluyendo su empaque, envoltura o caja protectora. |
| `ALTURA` / `ANCHO` / `PROFUNDIDAD` | FLOAT64 | **Dimensiones Físicas**: Medidas del empaque del producto utilizadas para cubicaje logístico. |
| `UNIDAD_MEDIDA_DIM` | STRING | **Unidad de Medida**: Unidad en la que están expresados los pesos y dimensiones (generalmente Kilogramos para peso, y Centímetros/Milímetros para dimensiones). |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Estrategia de Carga por Máxima Fecha Sincronizada (`MAX_FECHA_PROCESO`):**
   - El script no realiza un filtro de fecha fija ni depende de la fecha actual de ejecución del servidor GCP (que puede diferir si la recarga de datos operacionales de PMM se atrasa).
   - En su lugar, utiliza un enfoque adaptativo: busca primero el valor máximo de `FECHA_PROCESO` en la tabla origen `FAPRDEXT2E` y carga exclusivamente esa partición. Esto protege la consistencia de los datos en caso de que la ingesta del Datalake sufra un desfase temporal.
2. **Reemplazo Completo Destructivo (`CREATE OR REPLACE TABLE`):**
   - El proceso borra y recrea la tabla destino en su totalidad con la foto más reciente. Esto optimiza el almacenamiento y evita la duplicidad de registros o la acumulación de datos históricos obsoletos en el dataset de Sandbox.
3. **Mapeo Íntegro de Campos (`SELECT *`):**
   - Al utilizar la sentencia comodín `SELECT *`, cualquier cambio de esquema, agregado de columnas o eliminación de atributos físicos que se realice en el ERP central PMM de origen se reflejará de manera automática en la tabla destino `TB_PESO_PRODUCTO` sin requerir que los ingenieros de datos modifiquen el código de la Scheduled Query, garantizando la escalabilidad técnica del pipeline.
