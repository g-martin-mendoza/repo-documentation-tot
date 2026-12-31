# Documentación de Proceso de Datos: SCANNTECH_ENVIO_DIARIO_VENTAS

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `SCANNTECH_ENVIO_DIARIO_VENTAS.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Script de exportación directa ejecutado de manera automatizada en BigQuery)
- **Frecuencia de Ejecución:** Diaria (Nocturna, posterior al cierre operativo de cajas de las salas de venta)
- **Proyecto/Dataset GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.FT_VENTA` (Hecho de ventas de la capa de transformación)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` (Maestro dimensional de productos/SKUs)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ORGANIZACION` (Maestro dimensional de tiendas y locales físicos)
- **Proyecto/Dataset GCP de Destino (Staging):** `tot-corp-comer-sbx.scanntech_staging.tmp_envio_diario_ventas` (Exportada posteriormente en formato plano CSV/JSON a servidor SFTP de Scanntech)
- **Responsable del Proceso:** Equipo de Inteligencia Comercial & Tecnología - Falabella / Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`SCANNTECH_ENVIO_DIARIO_VENTAS.sql`** tiene como objetivo principal consolidar las ventas diarias realizadas en las tiendas físicas de la cadena en Perú y estructurarlas bajo los estándares de integración exigidos por la plataforma **Scanntech**. 

Scanntech es una plataforma de *Retail Intelligence* que analiza transacciones a nivel de ticket. Al enviar de manera automatizada e íntegra el reporte diario de ventas, el negocio obtiene los siguientes beneficios estratégicos:
1. **Inteligencia y Mapeo de Shopper:** Permite analizar detalladamente las cestas de compra (compras cruzadas, tickets promedio, elasticidad de precios) en tiempo real.
2. **Homologación de Catálogo Maestro:** Scanntech cruza nuestro catálogo de ventas con su base de productos maestros a nivel nacional, facilitando estudios de participación de mercado (*Market Share*) frente a competidores del sector retail y consumo masivo.
3. **Optimización de Promociones:** Sirve como el insumo transaccional base para evaluar la efectividad de las mecánicas promocionales ejecutadas en sala frente a la respuesta directa del consumidor final.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

El siguiente diagrama muestra el flujo que toma la información transaccional diaria para ser unificada, filtrada y finalmente dispuesta en la capa de staging lista para su transferencia externa:

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos (Datalake)
    FT_V[("trf_tot_bi_pe_prd_ent.FT_VENTA")]:::source
    LK_PROD[("trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO")]:::dim
    LK_ORG[("trf_tot_bi_pe_prd_ent.LK_ORGANIZACION")]:::dim

    %% Scheduled Query / Orquestador
    SQ["Scheduled Query:<br/>SCANNTECH_ENVIO_DIARIO_VENTAS.sql"]:::orchestrator

    %% Transformación de Datos
    subgraph ET_LOGIC ["Pipeline de Homologación de Ventas"]
        direction TB
        FILTER_FECHA["1. Filtrar Transacciones del Día Anterior<br/>(FECHA_PROCESO = CURRENT_DATE - 1)"]:::process
        JOIN_DIM["2. Cruzar con Maestros de SKU y Local<br/>(Exclusión de Local 139 / locales de prueba)"]:::process
        FORMAT_EXPORT["3. Formatear y Calcular Columnas requeridas<br/>(Monto Sin IGV, Unidades, Códigos EAN)"]:::process
        
        FILTER_FECHA --> JOIN_DIM --> FORMAT_EXPORT
    end

    %% Destino Final (Staging antes de SFTP Externo)
    TGT[("scanntech_staging.<br/>tmp_envio_diario_ventas")]:::target

    %% Conexiones
    SQ --> ET_LOGIC
    FT_V --> FILTER_FECHA
    LK_PROD -.-> JOIN_DIM
    LK_ORG -.-> JOIN_DIM
    FORMAT_EXPORT -->|INSERT OVERWRITE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla de staging `tmp_envio_diario_ventas` (que mapea la estructura final del archivo plano enviado a Scanntech) contiene las siguientes columnas clave:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `FECHA` | DATE | **Fecha de la Transacción**: Corresponde al día calendario de la venta (generalmente `T-1`). |
| `ID_LOCAL` | INT64 | **Código de Tienda**: Identificador único de la tienda/local físico que generó el ticket, alineado con `LK_ORGANIZACION`. |
| `NRO_TICKET` | STRING / INT64| **Número de Comprobante**: Identificador del ticket de venta o boleta física emitida por el POS. |
| `ID_SKU` | STRING | **Código de SKU del Producto**: Código único de identificación interna del artículo. |
| `COD_EAN` | STRING | **Código de Barra (EAN/GTIN)**: Identificador comercial estándar internacional que usa Scanntech para la homologación. |
| `CANTIDAD` | FLOAT64 | **Unidades de Venta**: Cantidad física de artículos o peso (en KG para productos pesables) vendidos. |
| `VENTA_SIN_IGV` | FLOAT64 | **Monto Neto de Venta**: Valor monetario transaccionado neto del Impuesto General a las Ventas (IGV). |
| `IMPUESTO` | FLOAT64 | **Monto de Impuesto**: Valorización del IGV correspondiente a la venta de la línea de ticket. |
| `COSTO` | FLOAT64 | **Costo de Venta**: Valorización del costo de adquisición de la mercadería vendida (para cálculo de margen Scanntech). |

---

## 5. Reglas de Negocio y Filtros Críticos

1. **Filtro Temporal de Carga (`T-1`):**
   - El proceso está parametrizado para ejecutarse sobre el cierre transaccional del día anterior. Utiliza de manera estándar la condición `FECHA_PROCESO = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)` para garantizar la consistencia en caso de reprocesos automáticos.
2. **Exclusión de Transacciones No Comerciales y Locales de Prueba:**
   - Se excluyen transacciones internas, donaciones no autorizadas y anulaciones de prueba.
   - De manera rigurosa, se omite el local de distribución/prueba `139` para evitar contaminación en el volumen de venta real de las salas comerciales.
3. **Homologación obligatoria de Códigos EAN:**
   - Para que el proceso sea exitoso frente a Scanntech, se requiere que el cruce con el maestro `LK_ATR_PRODUCTO` filtre o priorice aquellos SKUs que posean un código de barras (`COD_EAN` / `GTIN`) válido, debido a que Scanntech utiliza este identificador como su llave de mapeo inter-compañías.
