# Documentación de Proceso de Datos: Fuentes de Liquidación

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `Fuentes_de_Liquidación.sql` (Representado internamente con caracteres decodificados de UTF-8 como `Fuentes_de_Liquidación.sql` o `sch_reporte_liquidaciones.sql` en llamadas automáticas)
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.ic_tottus_pe.sp_base_consolidado_liquidaciones`
- **Frecuencia de Ejecución:** Diaria / Nocturna
- **Proyecto/Dataset GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent` (Capa de transformación del Datalake)
  - `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd` (Capa de acceso del Datalake)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.ic_tottus_pe.base_consolidado_liquidaciones`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso de **Fuentes de Liquidación** tiene un impacto directo en el control financiero y la rentabilidad del negocio de Tottus Perú. En el sector de retail, los productos perecederos o de baja rotación comercial pasan por un ciclo de rebaja de precios acelerada (liquidación) o descarte (merma conocida/bajas) para recuperar parte del costo de adquisición y liberar espacio en góndola.

Este pipeline consolida toda la información transaccional y de inventario asociada a las liquidaciones de productos en tiendas físicas, permitiendo al equipo de Inteligencia Comercial:
1. **Auditar la eficiencia de las liquidaciones:** Monitorear el volumen de piezas vendidas a precios de liquidación y evaluar el porcentaje de recuperación sobre el costo del SKU.
2. **Controlar el impacto de la merma valorizada:** Analizar la merma conocida derivada de productos que no lograron venderse en su fase de liquidación y tuvieron que ser dados de baja (`F_BAJAS`).
3. **Mapear la rotación del surtido:** Proveer visibilidad sobre qué categorías de productos (Divisiones, Departamentos) sufren las mayores pérdidas por falta de rotación, sirviendo como insumo para el ajuste del maestro de surtido de las tiendas.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos (Datalake)
    SALES[(trf_tot_bi_pe_prd_ent.AGG_COMMERCIAL_SALES)]:::source
    ADJ[(trf_tot_bi_pe_prd_ent.AGG_ADJUST_INVENTORY)]:::source
    
    %% Dimensiones y Maestros
    PROD[(trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO)]:::dim
    TIME[(acc_tot_bi_pe_prd.LK_TIM_DIAANALISIS)]:::dim

    %% Scheduled Query / Stored Procedure
    subgraph SP_LIQ_LOGIC ["Rutina: sp_base_consolidado_liquidaciones"]
        direction TB
        TRUNC["1. TRUNCATE base_consolidado_liquidaciones"]:::process
        MAP_TRX["2. Filtrado de Ventas e Inventario de Liquidación<br/>(Filtros de temporalidad y locales comparables)"]:::process
        AGGR["3. Agrupación por SKU, Local, Temporalidad y Tipo de Liquidación"]:::process
        
        TRUNC --> MAP_TRX --> AGGR
    end

    %% Destino Final
    TGT[(ic_tottus_pe.base_consolidado_liquidaciones)]:::target

    %% Conexiones
    SALES --> MAP_TRX
    ADJ --> MAP_TRX
    PROD -.-> MAP_TRX
    TIME -.-> MAP_TRX
    
    AGGR -->|INSERT INTO| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla consolidada `base_consolidado_liquidaciones` almacena las métricas agrupadas de liquidación con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `FECHA_MOVIMIENTO` | DATE | **Fecha del Registro**: Fecha de venta o de ajuste físico de liquidación. |
| `ID_LOCAL` | INT64 | **ID del Local**: Identificador único de la tienda de Tottus Perú que procesa la liquidación. |
| `ID_SKU` | STRING | **Código de SKU**: Clave del producto bajo el esquema de `LK_ATR_PRODUCTO`. |
| `CANTIDAD_LIQUIDADA` | FLOAT64 | **Cantidad Liquidada (Unidades)**: Sumatoria de piezas vendidas bajo el concepto promocional o de saldo de liquidación. |
| `MONTO_VENTA_LIQ_SI` | FLOAT64 | **Monto Venta Liquidación Sin IGV**: Ingreso neto recibido en cajas por la venta de productos en liquidación. |
| `COSTO_MERCADERIA_LIQ` | FLOAT64 | **Costo de Mercadería Liquidada**: Costo total de adquisición del volumen liquidado. |
| `MONTO_BAJAS_LIQ` | FLOAT64 | **Monto de Bajas de Liquidación**: Costo de mermas físicas de aquellos productos en liquidación que no pudieron venderse. |
| `ID_TIPO_LIQUIDACION` | INT64 | **Código de Tipo de Liquidación**: Identificador del tipo de remate o saldo (ej: vencimiento corto, merma recuperable, fin de temporada). |

---

## 5. Reglas de Negocio y Filtros Críticos

1. **Filtro de Productos en Liquidación:**
   - Solo se extraen transacciones de la tabla `AGG_COMMERCIAL_SALES` que tengan aplicados códigos o bines promocionales específicos clasificados en el maestro de promociones como "Liquidación", "Saldos" o "Remates de Surtido".
2. **Exclusión de Locales Especiales:**
   - El proceso omite tiendas virtuales inactivas y locales logísticos que no ejecutan liquidación directa en sala de ventas física para evitar distorsiones en los porcentajes de pérdida.
3. **Consolidación de Merma Directa (`F_BAJAS`):**
   - El proceso lee de `AGG_ADJUST_INVENTORY` los ajustes valorizados asociados a mermas físicas directas de SKUs que contaban con planes de liquidación activa, para cuantificar la pérdida real no recuperada.
