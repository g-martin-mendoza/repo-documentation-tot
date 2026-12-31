# Documentación de Proceso de Datos: AGG_PAYMENT_METHODS_SBX

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `AGG_PAYMENT_METHODS_SBX.sql` (y versión orquestada `sch_agg_payment_methods_sbx.sql`)
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.SP_AGG_PAYMENT_METHODS_SBX`
- **Frecuencia de Ejecución:** Diaria (Ventana de reproceso de 6 meses en SP / Fecha fija desde `2026-01-01` en SQ directa)
- **Proyecto/Dataset GCP de Origen:**
  - `tot-corp-comer-sbx.svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd` (Vista autorizada hacia capa de Acceso Datalake)
  - `tot-corp-comer-sbx.ic_tottus_pe` (Maestro de Bines en Sandbox de Inteligencia Comercial)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PAYMENT_METHODS_SBX`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

Este flujo construye la tabla agregada de **Ventas por Medio de Pago** a nivel de **Día, Tienda (`ID_LOCALFISICO`) y Producto (`ID_SKU`)** en el entorno de Inteligencia Comercial Perú. Su propósito principal es desglosar la recaudación transaccional de los puntos de venta (POS) y canales digitales según el instrumento financiero utilizado por el cliente.

El proceso permite a las áreas comerciales y de control financiero:
1. **Medir la penetración de medios de pago del ecosistema Falabella:** Separa mediante cruce de BINes bancarios cuánto de la venta con tarjeta interna corresponde a **Tarjeta de Crédito CMR** vs. **Tarjeta de Débito Banco Falabella (DBF)**, así como el canje o pago mediante **CMR Puntos**.
2. **Conciliar medios de pago externos y efectivo:** Cuantifica las ventas realizadas en **Efectivo**, **Tarjetas de Crédito de otros bancos (Externas)**, **Tarjetas de Débito Externas** y **Otros medios de pago**.
3. **Insumo para Reportabilidad Ejecutiva (R300 y Dashboards de Medios de Pago):** Actúa como fuente homologada en el Sandbox (`tot_bi_comercial_pe_prd`) para alimentar reportes aguas abajo que evalúan campañas promocionales exclusivas con CMR, descuentos por medio de pago (`DISC_AMT`), unidades vendidas (`QTY`) e impuestos (`TAX_AMT`).

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos
    V_FT[("svw_tot_bi_corp_datalake_prd_acc_tot_bi_pe_prd.<br/>svw_FT_VENTAMEDIOPAGO")]:::source
    LK_BIN[("tot-corp-comer-sbx.ic_tottus_pe.<br/>LK_MPA_MEDIOPAGO_BINES")]:::dim

    %% Scheduled Queries
    SQ_DIRECT["Scheduled Query:<br/>AGG_PAYMENT_METHODS_SBX.sql<br/>(Reproceso >= '2026-01-01')"]:::orchestrator
    SQ_CALL["Scheduled Query:<br/>sch_agg_payment_methods_sbx.sql"]:::orchestrator

    %% Stored Procedure y Transformación
    subgraph SP_LOGIC ["Rutina: SP_AGG_PAYMENT_METHODS_SBX"]
        direction TB
        DEL["1. DELETE ventana móvil<br/>(Últimos 6 meses: CURRENT_DATE - 6M)"]:::process
        JOIN_FILT["2. LEFT JOIN por COD_BIN<br/>Filtros: ID_TIPOTRANSACVENTA IN (1,30,31)<br/>y ID_LOCALFISICO NOT IN (139)"]:::process
        PIVOT["3. Pivoteo Condicional (CASE WHEN)<br/>Agrupación por Día, Local y SKU"]:::process
        
        DEL --> JOIN_FILT --> PIVOT
    end

    %% Tabla Destino
    TGT[("tot-corp-comer-sbx.tot_bi_comercial_pe_prd.<br/>AGG_PAYMENT_METHODS_SBX")]:::target

    %% Conexiones
    SQ_CALL -->|CALL| SP_LOGIC
    SQ_DIRECT -->|Ejecución SQL Directa| JOIN_FILT
    V_FT --> JOIN_FILT
    LK_BIN -.->|LEFT JOIN COD_BIN| JOIN_FILT
    PIVOT -->|INSERT INTO| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.tot_bi_comercial_pe_prd.AGG_PAYMENT_METHODS_SBX` almacena la granularidad transaccional resumida por día, local y SKU con las siguientes columnas:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `TRAN_PROCESS_DTTM` | DATE | **Fecha de Venta**: Proveniente de `V.ID_DIAVENTA`. Llave de partición/filtro temporal del proceso. |
| `TRAN_STORE_ID` | INT64 | **ID de Tienda Física / Local**: Proveniente de `V.ID_LOCALFISICO`. Identifica el local de Tottus PE donde ocurrió la venta. |
| `TRAN_PRODUCT_ID` | INT64 / STRING | **ID de Producto (SKU)**: Proveniente de `V.ID_SKU`. Identificador único del artículo vendido. |
| `F_MONTOVENTASINIMPUESTOMP` | FLOAT64 | **Venta Total Sin Impuestos (Todos los Medios)**: Sumatoria total de `F_MONTOVENTASINIMPUESTOMP` sin distinción de medio de pago. |
| `TRAN_CASH_PYMT_AMT` | FLOAT64 | **Venta Bruta en Efectivo**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CASH_PYMT_NET_AMT` | FLOAT64 | **Venta Neta (Sin Impuestos) en Efectivo**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CASH_PYMT_QTY` | FLOAT64 | **Unidades Vendidas en Efectivo**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CASH_PYMT_DISC_AMT` | FLOAT64 | **Descuentos Aplicados en Efectivo**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CASH_PYMT_TAX_AMT` | FLOAT64 | **Impuestos (IGV) en Efectivo**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CASH_COST_AMT` | FLOAT64 | **Costo de Venta en Efectivo**: Suma de `F_COSTOVENTAMP` cuando `ID_MEDIOPAGO = 1`. |
| `TRAN_CMR_PYMT_AMT` | FLOAT64 | **Venta Bruta con Tarjeta CMR Crédito**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 2` y el BIN es `TIPO = 'CREDIT'`. |
| `TRAN_CMR_NET_AMT` | FLOAT64 | **Venta Neta (Sin Impuestos) CMR Crédito**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'CREDIT'`. Insumo directo para el Reporte R300 (`VENTA_SI_CMR`). |
| `TRAN_CMR_PYMT_QTY` | FLOAT64 | **Unidades Vendidas con CMR Crédito**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'CREDIT'`. |
| `TRAN_CMR_PYMT_DISC_AMT` | FLOAT64 | **Rebajas/Descuentos con CMR Crédito**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'CREDIT'`. |
| `TRAN_CMR_PYMT_TAX_AMT` | FLOAT64 | **Impuestos con CMR Crédito**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'CREDIT'`. |
| `TRAN_DBF_PYMT_AMT` | FLOAT64 | **Venta Bruta Débito Banco Falabella (DBF)**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'DEBIT'`. |
| `TRAN_DBF_NET_AMT` | FLOAT64 | **Venta Neta (Sin Impuestos) Débito Banco Falabella**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'DEBIT'`. |
| `TRAN_DBF_PYMT_QTY` | FLOAT64 | **Unidades Vendidas Débito Banco Falabella**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'DEBIT'`. |
| `TRAN_DBF_PYMT_DISC_AMT` | FLOAT64 | **Descuentos Débito Banco Falabella**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'DEBIT'`. |
| `TRAN_DBF_PYMT_TAX_AMT` | FLOAT64 | **Impuestos Débito Banco Falabella**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 2` y `TIPO = 'DEDIT'` *(Ver nota de observación en sección 5)*. |
| `TRAN_EXT_CDT_PYMT_AMT` | FLOAT64 | **Venta Bruta Tarjeta Crédito Externa**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'CREDIT'`. |
| `TRAN_EXT_CDT_NET_AMT` | FLOAT64 | **Venta Neta Tarjeta Crédito Externa**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'CREDIT'`. |
| `TRAN_EXT_CDT_PYMT_QTY` | FLOAT64 | **Unidades Tarjeta Crédito Externa**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'CREDIT'`. |
| `TRAN_EXT_CDT_PYMT_DISC_AMT` | FLOAT64 | **Descuentos Tarjeta Crédito Externa**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'CREDIT'`. |
| `TRAN_EXT_CDT_PYMT_TAX_AMT` | FLOAT64 | **Impuestos Tarjeta Crédito Externa**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'CREDIT'`. |
| `TRAN_EXT_DBT_PYMT_AMT` | FLOAT64 | **Venta Bruta Tarjeta Débito Externa**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'DEBIT'`. |
| `TRAN_EXT_DBT_NET_AMT` | FLOAT64 | **Venta Neta Tarjeta Débito Externa**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'DEBIT'`. |
| `TRAN_EXT_DBT_PYMT_QTY` | FLOAT64 | **Unidades Tarjeta Débito Externa**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'DEBIT'`. |
| `TRAN_EXT_DBT_PYMT_DISC_AMT` | FLOAT64 | **Descuentos Tarjeta Débito Externa**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'DEBIT'`. |
| `TRAN_EXT_DBT_PYMT_TAX_AMT` | FLOAT64 | **Impuestos Tarjeta Débito Externa**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 3` y `TIPO = 'DEDIT'` *(Ver nota de observación en sección 5)*. |
| `TRAN_CMR_PNT_PYMT_AMT` | FLOAT64 | **Venta Bruta CMR Puntos**: Suma de `F_MONTOVENTAMP` cuando `ID_MEDIOPAGO = 24`. |
| `TRAN_CMR_PNT_NET_AMT` | FLOAT64 | **Venta Neta CMR Puntos**: Suma de `F_MONTOVENTASINIMPUESTOMP` cuando `ID_MEDIOPAGO = 24`. |
| `TRAN_CMR_PNT_PYMT_QTY` | FLOAT64 | **Unidades Vendidas CMR Puntos**: Suma de `F_UNIDADESVENTAMP` cuando `ID_MEDIOPAGO = 24`. |
| `TRAN_CMR_PNT_PYMT_DISC_AMT` | FLOAT64 | **Descuentos CMR Puntos**: Suma de `F_MONTOREBAJAMP` cuando `ID_MEDIOPAGO = 24`. |
| `TRAN_CMR_PNT_PYMT_TAX_AMT` | FLOAT64 | **Impuestos CMR Puntos**: Suma de `F_MONTOIMPUESTOMP` cuando `ID_MEDIOPAGO = 24`. |
| `TRAN_OTHER_PNT_PYMT_AMT` | FLOAT64 | **Venta Bruta Otros Medios de Pago**: Suma de `F_MONTOVENTAMP` para cualquier `ID_MEDIOPAGO NOT IN (2, 3, 24)` (Incluye Efectivo `1` y otros medios alternativos como vales, giftcards o billeteras). |
| `TRAN_OTHER_PNT_NET_AMT` | FLOAT64 | **Venta Neta Otros Medios de Pago**: Suma de `F_MONTOVENTASINIMPUESTOMP` para `ID_MEDIOPAGO NOT IN (2, 3, 24)`. |
| `TRAN_OTHER_PNT_PYMT_QTY` | FLOAT64 | **Unidades Otros Medios de Pago**: Suma de `F_UNIDADESVENTAMP` para `ID_MEDIOPAGO NOT IN (2, 3, 24)`. |
| `TRAN_OTHER_PNT_PYMT_DISC_AMT`| FLOAT64 | **Descuentos Otros Medios de Pago**: Suma de `F_MONTOREBAJAMP` para `ID_MEDIOPAGO NOT IN (2, 3, 24)`. |
| `TRAN_OTHER_PNT_PYMT_TAX_AMT` | FLOAT64 | **Impuestos Otros Medios de Pago**: Suma de `F_MONTOIMPUESTOMP` para `ID_MEDIOPAGO NOT IN (2, 3, 24)`. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Clasificación de Tarjetas por BIN Bancario (`LK_MPA_MEDIOPAGO_BINES`):**
   - En el sistema transaccional, tanto la tarjeta de crédito CMR como la de débito del Banco Falabella viajan bajo el mismo código `ID_MEDIOPAGO = 2`. De igual forma, las tarjetas de otros bancos viajan bajo `ID_MEDIOPAGO = 3`.
   - Para separarlas en **Crédito (`CREDIT`)** y **Débito (`DEBIT`)**, el proceso realiza un `LEFT JOIN` contra el maestro `tot-corp-comer-sbx.ic_tottus_pe.LK_MPA_MEDIOPAGO_BINES` a través del campo `COD_BIN` (los primeros dígitos de la tarjeta).
2. **Filtro de Transacciones Comerciales Válidas (`ID_TIPOTRANSACVENTA`):**
   - Solo se consideran registros con `V.ID_TIPOTRANSACVENTA IN (1, 30, 31)`, lo que garantiza que únicamente se contabilicen ventas comerciales reales y notas de crédito/ajustes válidos del giro de negocio, excluyendo anulaciones técnicas o recaudaciones no comerciales.
3. **Exclusión de Local Específico (`ID_LOCALFISICO NOT IN (139)`):**
   - Se excluye explícitamente el local `139` para evitar distorsiones operativas (local administrativo / centro de distribución o tienda no comparable en este modelo).
4. **Estrategia de Reproceso (DELETE + INSERT):**
   - En la rutina `SP_AGG_PAYMENT_METHODS_SBX`, el proceso calcula dinámicamente `DATE_INI = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 6 MONTH)`, borra los últimos 6 meses de la tabla destino y los vuelve a insertar para absorber posibles reprocesos retroactivos o actualizaciones del maestro de BINes.
   - En el script directo `AGG_PAYMENT_METHODS_SBX.sql`, el reproceso está fijado a partir de `TRAN_PROCESS_DTTM >= '2026-01-01'`.
5. **⚠️ Alerta de Calidad de Código (Hallazgo en Auditoría del SQL):**
   - **Typo en condición de Impuestos de Débito:** En el cálculo de los campos `TRAN_DBF_PYMT_TAX_AMT` y `TRAN_EXT_DBT_PYMT_TAX_AMT`, la condición SQL dice `T2.TIPO = 'DEDIT'` en lugar de `'DEBIT'`. Esto ocasiona que el impuesto de tarjetas de débito (Banco Falabella y Externas) evalúe siempre en `0`.
   - **Inclusión de Efectivo en `TRAN_OTHER_PNT_*`:** La condición `V.ID_MEDIOPAGO NOT IN (2, 3, 24)` no excluye al `ID_MEDIOPAGO = 1` (Efectivo), por lo que los montos de efectivo se están sumando también dentro de la bolsa de "Otros Medios de Pago".
