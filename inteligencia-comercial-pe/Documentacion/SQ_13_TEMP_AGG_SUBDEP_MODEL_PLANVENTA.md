# Documentación de Proceso de Datos: TEMP_AGG_SUBDEP_MODEL_PLANVENTA

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `TEMP_AGG_SUBDEP_MODEL_PLANVENTA.sql`
- **Rutina Asociada (Stored Procedure):** No aplica (Script multi-sentencia que ejecuta 6 `CREATE OR REPLACE TABLE` secuenciales en BigQuery)
- **Frecuencia de Ejecución:** Diaria / Programada (Recrea las 6 tablas agregadas a nivel de Subdepartamento)
- **Proyectos/Datasets GCP de Origen:**
  - **Vistas Autorizadas de Capa Transformación (`tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_trf_tot_bi_pe_prd_ent`):**
    - `svw_AGG_ADJUST_INVENTORY` (Agregado de Ajustes de Inventario y Mermas por SKU)
    - `svw_AGG_COMMERCIAL_SALES` (Agregado de Ventas Comerciales por SKU)
    - `svw_AGG_PURCHASE_PROV` (Agregado de Compras y Recepciones de Proveedor por SKU)
    - `svw_AGG_REBATE_SKU` (Agregado de Rebates / Back Margin por SKU)
  - **Vistas Autorizadas de Capa Acceso (`tot-bi-corp-tottusone-prd.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd`):**
    - `svw_LK_PRO_SKU` (Maestro de Productos / SKUs para obtener `id_supdepartamento`)
    - `svw_FT_ACORTAMIENTO` (Hecho de Acortamiento Financiero/Comercial)
    - `svw_LK_PRO_CLASE` (Maestro de Clases Comerciales para obtener `id_subdepartamento`)
  - **Tablas de Sandbox Comercial (`tot-corp-comer-sbx.tot_bi_comercial_pe_prd`):**
    - `AGG_PAYMENT_METHODS_SBX` (Agregado de Ventas por Medio de Pago a nivel SKU)
- **Proyecto/Dataset GCP de Destino (`tot-corp-comer-sbx.tot_bi_comercial_pe_prd`):**
  1. `AGG_ADJUST_INVENTORY_SUBDEP` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
  2. `AGG_COMMERCIAL_SALES_SUBDEP` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
  3. `AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
  4. `AGG_PURCHASE_PROV_SUBDEP` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
  5. `AGG_REBATE_SKU_SUBDEP` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
  6. `AGG_CONTRIBUCION` *(Particionada por `day_id` | `require_partition_filter = TRUE`)*
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`TEMP_AGG_SUBDEP_MODEL_PLANVENTA.sql`** construye la **capa de agregación intermedia a nivel de Día (`day_id`), Tienda (`loc_id`) y Subdepartamento (`subdep_id`)** en el Sandbox Comercial (`tot_bi_comercial_pe_prd`).

Dado que las tablas transaccionales del Datalake operan a nivel de Producto (`prod_id` / `ID_SKU`), consultar múltiples años de historia directamente a nivel de SKU para reportes ejecutivos (como el proceso R300, modelos de Plan de Venta y tableros de margen) resulta costoso e ineficiente. Este script resuelve ese cuello de botella pre-agregando los **6 pilares del Estado de Resultados Comercial** a nivel de Subdepartamento:

1. **Ajustes de Inventario (`AGG_ADJUST_INVENTORY_SUBDEP`):** Consolida bajas/merma conocida, F2C, merma desconocida, revalorizaciones, bonificaciones y ajustes de inventario físico.
2. **Ventas Comerciales (`AGG_COMMERCIAL_SALES_SUBDEP`):** Consolida venta bruta, venta neta sin impuestos, impuestos, descuentos, unidades, costo de venta y costo de compra.
3. **Medios de Pago (`AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP`):** Consolida el desglose de recaudación en Efectivo (`CASH`), Tarjeta CMR (`CMR`) y Otros Medios (`OTHER`) a partir de `AGG_PAYMENT_METHODS_SBX`.
4. **Compras y Recepciones (`AGG_PURCHASE_PROV_SUBDEP`):** Consolida costos y unidades de órdenes de compra, devoluciones a proveedor, ajustes de recepción y recibos efectivos.
5. **Rebates / Back Margin (`AGG_REBATE_SKU_SUBDEP`):** Consolida los 13 conceptos de acuerdos comerciales con proveedores (Apertura, Arriendo, B2B, Cross-selling, No Devolución, Descuentos, Operaciones, Promocional, Publicidad, Rappel, Variable, Logístico y Calidad).
6. **Contribución Comercial (`AGG_CONTRIBUCION`):** Calcula directamente la **Contribución** integrando el margen bruto de venta (`TRAN_NET_AMT - TRAN_COST_AMT`), los ajustes de inventario (`F_BAJAS + F_REVAL + F_F2C`) y restando el monto de acortamiento (`f_montoacort`).

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef sbxsource fill:#00695C,stroke:#004D40,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orquestador
    SQ["Scheduled Query:<br/>TEMP_AGG_SUBDEP_MODEL_PLANVENTA.sql"]:::orchestrator

    %% Dimensiones Maestras
    LK_SKU[("svw_..._acc_tot_bi_pe_prd.<br/>svw_LK_PRO_SKU")]:::dim
    LK_CLASE[("svw_..._acc_tot_bi_pe_prd.<br/>svw_LK_PRO_CLASE")]:::dim

    %% Fuentes de Hechos / Agregados SKU
    SRC_ADJ[("svw_..._trf_tot_bi_pe_prd_ent.<br/>svw_AGG_ADJUST_INVENTORY")]:::source
    SRC_SLS[("svw_..._trf_tot_bi_pe_prd_ent.<br/>svw_AGG_COMMERCIAL_SALES")]:::source
    SRC_PAY[("tot_bi_comercial_pe_prd.<br/>AGG_PAYMENT_METHODS_SBX")]:::sbxsource
    SRC_PUR[("svw_..._trf_tot_bi_pe_prd_ent.<br/>svw_AGG_PURCHASE_PROV")]:::source
    SRC_REB[("svw_..._trf_tot_bi_pe_prd_ent.<br/>svw_AGG_REBATE_SKU")]:::source
    SRC_ACO[("svw_..._acc_tot_bi_pe_prd.<br/>svw_FT_ACORTAMIENTO")]:::source

    %% Tablas Destino (Particionadas por day_id)
    TGT_ADJ[("tot_bi_comercial_pe_prd.<br/>AGG_ADJUST_INVENTORY_SUBDEP")]:::target
    TGT_SLS[("tot_bi_comercial_pe_prd.<br/>AGG_COMMERCIAL_SALES_SUBDEP")]:::target
    TGT_PAY[("tot_bi_comercial_pe_prd.<br/>AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP")]:::target
    TGT_PUR[("tot_bi_comercial_pe_prd.<br/>AGG_PURCHASE_PROV_SUBDEP")]:::target
    TGT_REB[("tot_bi_comercial_pe_prd.<br/>AGG_REBATE_SKU_SUBDEP")]:::target
    TGT_CON[("tot_bi_comercial_pe_prd.<br/>AGG_CONTRIBUCION")]:::target

    %% Relaciones de Flujo
    SQ -->|Paso 1| TGT_ADJ
    SQ -->|Paso 2| TGT_SLS
    SQ -->|Paso 3| TGT_PAY
    SQ -->|Paso 4| TGT_PUR
    SQ -->|Paso 5| TGT_REB
    SQ -->|Paso 6| TGT_CON

    SRC_ADJ & LK_SKU -->|prod_id = id_sku| TGT_ADJ
    SRC_SLS & LK_SKU -->|prod_id = id_sku| TGT_SLS
    SRC_PAY & LK_SKU -->|TRAN_PRODUCT_ID = id_sku| TGT_PAY
    SRC_PUR & LK_SKU -->|prod_id = id_sku| TGT_PUR
    SRC_REB & LK_SKU -->|prod_id = id_sku| TGT_REB

    SRC_SLS & SRC_ADJ & LK_SKU -->|Subqueries t4 y t2| TGT_CON
    SRC_ACO & LK_CLASE -->|id_clase = id_clase (t3)| TGT_CON
```

---

## 4. Diccionario de Datos del Proceso

Todas las 6 tablas creadas comparten las mismas **3 llaves primarias de agrupación** y están particionadas físicamente por `day_id`:

| Llave Común | Tipo de Dato | Descripción y Regla de Mapeo |
|---|---|---|
| `day_id` | DATE | **Fecha del Movimiento**: Llave de partición obligatoria (`require_partition_filter = TRUE`). Proviene de `a.day_id` (o `a.TRAN_PROCESS_DTTM` en Medios de Pago / `a.id_diaacort` en Acortamiento). |
| `loc_id` | INT64 | **ID de Local Físico**: Identificador de la tienda de Tottus Perú (`a.loc_id` / `a.TRAN_STORE_ID` / `a.id_localfisico`). |
| `subdep_id` | INT64 | **ID de Subdepartamento**: Obtenido al cruzar el producto con `svw_LK_PRO_SKU` (`b.id_supdepartamento`) o la clase con `svw_LK_PRO_CLASE` (`b.id_subdepartamento`). |

### 4.1. Métricas por Tabla de Destino

#### Tabla 1: `AGG_ADJUST_INVENTORY_SUBDEP`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `F_BAJAS` | FLOAT64 | `SUM(F_BAJAS)` — Costo valorizado de bajas / merma conocida. |
| `F_F2C` | FLOAT64 | `SUM(F_F2C)` — Monto de ajustes por F2C. |
| `F_MERMA_DESCONOCIDA` | FLOAT64 | `SUM(F_MERMA_DESCONOCIDA)` — Costo valorizado de merma desconocida. |
| `F_REVAL` | FLOAT64 | `SUM(F_REVAL)` — Monto por revalorización de inventario. |
| `F_UNIDADESBAJAS` | FLOAT64 | `SUM(F_UNIDADESBAJAS)` — Cantidad de unidades dadas de baja. |
| `F_UNIDAD_DESCONOCIDA` | FLOAT64 | `SUM(F_UNIDAD_DESCONOCIDA)` — Unidades de merma desconocida. |
| `F_BONIF` | FLOAT64 | `SUM(F_BONIF)` — Monto de ajustes por bonificaciones. |
| `F_AJUSTEINVFISICO` | FLOAT64 | `SUM(F_AJUSTEINVFISICO)` — Monto de ajustes por toma de inventario físico. |

#### Tabla 2: `AGG_COMMERCIAL_SALES_SUBDEP`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `TRAN_TOTAL_AMT` | FLOAT64 | `SUM(TRAN_TOTAL_AMT)` — Venta total bruta (con impuestos). |
| `TRAN_QTY` | FLOAT64 | `SUM(TRAN_QTY)` — Cantidad de unidades/kilos vendidos. |
| `TRAN_DISC_AMT` | FLOAT64 | `SUM(TRAN_DISC_AMT)` — Monto total de descuentos aplicados. |
| `TRAN_TOTAL_TAX_AMT` | FLOAT64 | `SUM(TRAN_TOTAL_TAX_AMT)` — Monto total de impuestos (IGV). |
| `TRAN_NET_AMT` | FLOAT64 | `SUM(TRAN_NET_AMT)` — Venta neta (sin impuestos). |
| `TRAN_COST_AMT` | FLOAT64 | `SUM(TRAN_COST_AMT)` — Costo de venta comercial. |
| `TRAN_COST_PURCH_AMT` | FLOAT64 | `SUM(TRAN_COST_PURCH_AMT)` — Costo de compra asociado a la venta. |

#### Tabla 3: `AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `TRAN_CASH_PYMT_AMT` / `_NET_AMT` / `_QTY` / `_DISC_AMT` / `_TAX_AMT` / `_COST_AMT` | FLOAT64 | Sumatorias de Venta Bruta, Venta Neta, Unidades, Descuento, Impuesto y Costo pagados en **Efectivo (`CASH`)** desde `AGG_PAYMENT_METHODS_SBX`. |
| `TRAN_CMR_PYMT_AMT` / `TRAN_CMR_PYMT_NET_AMT` / `_QTY` / `_DISC_AMT` / `_TAX_AMT` | FLOAT64 | Sumatorias de Venta Bruta, Venta Neta (`SUM(TRAN_CMR_NET_AMT)`), Unidades, Descuento e Impuesto pagados con **Tarjeta CMR**. |
| `TRAN_OTHER_PYMT_AMT` / `TRAN_OTHER_PYMT_NET_AMT` / `_QTY` / `_DISC_AMT` / `_TAX_AMT` | FLOAT64 | Sumatorias mapeadas desde los campos `TRAN_OTHER_PNT_*` de `AGG_PAYMENT_METHODS_SBX` (Otros medios de pago). |

#### Tabla 4: `AGG_PURCHASE_PROV_SUBDEP`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `F_COSTOCOMPRA` / `F_UNIDADESCOMPRA` | FLOAT64 | `SUM()` del costo y unidades de compra a proveedores. |
| `F_COSTODEVOLUCION` / `F_UNIDADESVOLUCION` | FLOAT64 | `SUM()` del costo y unidades devueltas a proveedores. |
| `F_COSTOAJUSTERECEPCION` / `F_UNIDADESAJUSTERECEPCION` | FLOAT64 | `SUM()` del costo y unidades por ajustes en recepción. |
| `F_COSTORECIBO` / `F_UNIDADESRECIBO` / `F_MONTORECIBO` | FLOAT64 | `SUM()` del costo, unidades y monto valorizado de recibos de mercadería. |

#### Tabla 5: `AGG_REBATE_SKU_SUBDEP`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `F_MONTO_APERTURA`, `F_MONTO_ARRIENDO`, `F_MONTO_B2BCOMERCIAL`, `F_MONTO_CROSSSELLING`, `F_MONTO_DESCUENTONODEVOLUCION`, `F_MONTO_DESCUENTOS`, `F_MONTO_OPERACIONES`, `F_MONTO_PROMOCIONAL`, `F_MONTO_PUBLICIDAD`, `F_MONTO_RAPPEL`, `F_MONTO_VARIABLE`, `F_MONTO_LOGISTICO`, `F_MONTO_CALIDAD` | FLOAT64 | `SUM()` de cada uno de los 13 conceptos de Rebates / Acuerdos Comerciales registrados en `svw_AGG_REBATE_SKU`. |

#### Tabla 6: `AGG_CONTRIBUCION`
| Campo Técnico | Tipo | Regla de Transformación y Descripción |
|---|---|---|
| `f_montoacort` | FLOAT64 | `SUM(IFNULL(t3.f_montoacort, 0))` — Monto de acortamiento proveniente de `svw_FT_ACORTAMIENTO`. |
| `contribucion` | FLOAT64 | `SUM((IFNULL(TRAN_NET_AMT,0) - IFNULL(TRAN_COST_AMT,0)) + IFNULL(F_BAJAS,0) + IFNULL(F_REVAL,0) + IFNULL(F_F2C,0) - IFNULL(f_montoacort,0))` — **Contribución Comercial Neta** antes de rebates. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Política de Gobernanza de Costos en BigQuery (`require_partition_filter = TRUE`):**
   - Las 6 tablas se crean con la opción `PARTITION BY day_id OPTIONS (require_partition_filter = TRUE)`. Esto obliga a que cualquier consulta o proceso aguas abajo (como `sp_process_R300`) incluya obligatoriamente un filtro `WHERE day_id ...`, impidiendo escaneos completos accidentales (*full table scans*).
2. **Transición de Fuente en Medios de Pago (`AGG_COMMERCIAL_PAYMENT_METHODS_SUBDEP`):**
   - El script mantiene comentado el código antiguo que leía de `svw_AGG_COMMERCIAL_PAYMENT_METHODS` y en su lugar consume la tabla de Sandbox `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PAYMENT_METHODS_SBX` (generada por el Ítem 1), filtrando `a.TRAN_PROCESS_DTTM IS NOT NULL` y omitiendo las columnas de costo de CMR y Otros (`TRAN_CMR_COST_AMT`, `TRAN_OTHER_COST_AMT`).
3. **⚠️ Observaciones Técnicas y Oportunidades de Mejora en el SQL:**
   - **Condición del segundo `FULL OUTER JOIN` en `AGG_CONTRIBUCION`:** En la construcción de `AGG_CONTRIBUCION`, el segundo `FULL OUTER JOIN` contra la subconsulta `t3` (`svw_FT_ACORTAMIENTO`) se realiza con la condición `ON t4.day_id = t3.day_id AND t4.loc_id = t3.loc_id AND t4.subdep_id = t3.subdep_id`. Si para un día/local/subdepartamento determinado no hubo ventas (`t4` es `NULL`) pero sí hubo Ajuste de Inventario (`t2`) y también Acortamiento (`t3`), `t3` no hará match con `t2` porque el `ON` solo evalúa `t4 = t3`, generando dos filas separadas antes del `GROUP BY 1, 2, 3`. El `GROUP BY 1, 2, 3` final sobre los `COALESCE(t4, t2, t3)` mitiga la duplicidad y consolida las filas correctamente, pero usar `COALESCE(t4.day_id, t2.day_id) = t3.day_id` en el `ON` evitaría trabajo intermedio innecesario en el join.
   - **Reuso de Tablas Recién Creadas:** En el Paso 6 (`AGG_CONTRIBUCION`), las subconsultas `t4` y `t2` vuelven a leer y agrupar desde cero las vistas `svw_AGG_COMMERCIAL_SALES` y `svw_AGG_ADJUST_INVENTORY` cruzadas con `svw_LK_PRO_SKU`, cuando esos mismos agregados exactos acaban de ser materializados en los Pasos 1 y 2 (`AGG_ADJUST_INVENTORY_SUBDEP` y `AGG_COMMERCIAL_SALES_SUBDEP`). Leer directamente de las tablas creadas en los pasos 1 y 2 reduciría el tiempo de ejecución y los bytes facturados a la mitad en ese paso.
