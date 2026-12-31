# Documentación de Proceso de Datos: Surtido (Extracción Base PMM)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `Surtido.sql` (Orquestador)
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.ic_tottus_pe.sp_process_surtd(DATE_PROCESS)`
- **Parámetro de Entrada:** `PRM_FEC_INI` / `DATE_PROCESS` (`DATE`, calculado como `DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 1 DAY)`)
- **Frecuencia de Ejecución:** Diaria (Procesa la foto de `T-1`)
- **Proyectos/Datasets GCP de Origen:**
  - **Capa Raw (ERP PMM):**
    - `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAFDEE` (Asociación de Perfiles de Surtido / Fijación)
    - `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPDEE` (Detalle de Productos por Perfil de Surtido)
    - `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDAPHEE` (Cabecera de Perfiles de Surtido / *Assortment Profile Header*)
    - `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.PRDFXSEE` (Asignación de Locales y Vigencias por Perfil)
  - **Capa de Acceso (Maestros Datalake):**
    - `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_PRO_SKU` (Maestro de Productos / SKUs)
    - `tot-bi-corp-datalake-prd.acc_tot_bi_pe_prd.LK_ORG_LOCALFISICO` (Maestro de Locales Físicos / Tiendas)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.ic_tottus_pe.TB_TOT_BI_PE_SURTIDO` (Tabla particionada por `day_id`)
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso **`Surtido.sql`** (a través de la rutina `sp_process_surtd`) construye la tabla base diaria del **Surtido Configurado en el ERP PMM (`TB_TOT_BI_PE_SURTIDO`)** para Tottus Perú.

En la operación del retail, el sistema **PMM (Product Merchandising Management)** administra qué artículos están autorizados para ser comercializados y abastecidos en cada tienda mediante estructuras denominadas **Perfiles de Surtido (*Assortment Profiles / Clusters*)**. Este pipeline extrae la relación cruda desde las tablas replicadas de PMM y la traduce al modelo dimensional del Datalake para:
1. **Conocer la asignación oficial Producto-Tienda-Clúster:** Relaciona cada perfil o clúster de surtido (`PRD_APH_CODE` / `PRD_APH_NAME`) con los productos (`PRD_LVL_CHILD` / `prod_id`) y las tiendas físicas (`ORG_LVL_CHILD` / `loc_id`) donde está activo.
2. **Controlar las ventanas de vigencia del surtido (`START_DATE` y `END_DATE`):** Permite auditar desde qué fecha y hasta qué fecha un producto está habilitado dentro del perfil de una tienda.
3. **Vincular al Proveedor por Defecto (`proveedor_id`):** Enriquece cada SKU con su proveedor principal (`ID_PROVEEDOR_DEF`) desde `LK_PRO_SKU`, facilitando análisis de abastecimiento, quiebres de stock y negociaciones comerciales por proveedor.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef raw fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef orchestrator fill:#FF9800,stroke:#E65100,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orquestador
    SQ["Scheduled Query: Surtido.sql<br/>PRM_FEC_INI = CURRENT_DATE('America/Lima') - 1"]:::orchestrator

    %% Fuentes Raw PMM
    A_AFD[("raw_tot_bi_pe_pmm_prd_dms.<br/>PRDAFDEE (A)")]:::raw
    B_APD[("raw_tot_bi_pe_pmm_prd_dms.<br/>PRDAPDEE (B)")]:::raw
    C_APH[("raw_tot_bi_pe_pmm_prd_dms.<br/>PRDAPHEE (C)")]:::raw
    D_FXS[("raw_tot_bi_pe_pmm_prd_dms.<br/>PRDFXSEE (D)")]:::raw

    %% Maestros Capa Acceso
    E_SKU[("acc_tot_bi_pe_prd.<br/>LK_PRO_SKU (E)")]:::dim
    F_LOC[("acc_tot_bi_pe_prd.<br/>LK_ORG_LOCALFISICO (F)")]:::dim

    %% Stored Procedure
    subgraph SP_SURTD ["Rutina: sp_process_surtd(DATE_PROCESS)"]
        direction TB
        JOIN_PMM["1. Cruce de Tablas Crudas PMM<br/>A.PRD_APH_KEY = B.PRD_APH_KEY & C.PRD_APH_KEY<br/>A.PRD_AFH_KEY = D.PRD_AFH_KEY"]:::process
        JOIN_DIM["2. Homologación con Maestros BI<br/>B.PRD_LVL_CHILD = E.ID_SKU<br/>D.ORG_LVL_CHILD = F.ID_LOCALFISICO"]:::process
        FILTER_DT["3. Filtro Sincrónico de Partición<br/>FECHA_PROCESO = DATE_PROCESS<br/>en tablas A, B, C y D"]:::process
        DEDUP["4. SELECT DISTINCT + Cálculo de<br/>day_id = CURRENT_DATE() - 1"]:::process

        JOIN_PMM --> JOIN_DIM --> FILTER_DT --> DEDUP
    end

    %% Destino Final
    TGT[("tot-corp-comer-sbx.ic_tottus_pe.<br/>TB_TOT_BI_PE_SURTIDO<br/>(Partition by day_id)")]:::target

    %% Conexiones
    SQ -->|"CALL sp_process_surtd(PRM_FEC_INI)"| SP_SURTD
    A_AFD & B_APD & C_APH & D_FXS --> JOIN_PMM
    E_SKU & F_LOC -.->|LEFT JOIN| JOIN_DIM
    DEDUP -->|CREATE OR REPLACE TABLE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `tot-corp-comer-sbx.ic_tottus_pe.TB_TOT_BI_PE_SURTIDO` se recrea diariamente particionada por el campo `day_id` con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Tabla Origen | Descripción de Negocio y Regla de Transformación |
|---|---|---|---|
| `PRD_AFH_KEY` | INT64 / NUMERIC | `PRDAFDEE (A)` | **Llave de Fijación / Asociación de Surtido**: Identificador interno en PMM que vincula el perfil de surtido con la asignación de locales (`PRDFXSEE`). |
| `PRD_APH_KEY` | INT64 / NUMERIC | `PRDAFDEE (A)` | **Llave de Cabecera de Perfil de Surtido**: Identificador interno en PMM del perfil o clúster de surtido (*Assortment Profile Header Key*). |
| `PRD_LVL_CHILD` | INT64 / NUMERIC | `PRDAPDEE (B)` | **ID de Nivel de Producto Hijo (PMM)**: Código interno del producto asignado al perfil de surtido en PMM. |
| `PRD_APH_CODE` | STRING | `PRDAPHEE (C)` | **Código del Perfil de Surtido**: Código alfanumérico del clúster o perfil comercial definido en PMM. |
| `PRD_APH_NAME` | STRING | `PRDAPHEE (C)` | **Nombre del Perfil de Surtido**: Descripción comercial del perfil o clúster de surtido. |
| `ORG_LVL_CHILD` | INT64 / NUMERIC | `PRDFXSEE (D)` | **ID de Nivel Organizacional Hijo (PMM)**: Identificador de la sucursal o tienda dentro de la jerarquía organizacional de PMM. |
| `SEQ_NUMBER` | INT64 / NUMERIC | `PRDFXSEE (D)` | **Número de Secuencia**: Secuencia de vigencia o prioridad del registro de asignación en `PRDFXSEE`. |
| `START_DATE` | DATE / DATETIME | `PRDFXSEE (D)` | **Fecha de Inicio de Vigencia**: Fecha a partir de la cual entra en vigor la asignación del perfil de surtido para la tienda. |
| `END_DATE` | DATE / DATETIME | `PRDFXSEE (D)` | **Fecha de Fin de Vigencia**: Fecha de término de la vigencia de la asignación del surtido. |
| `HIGHWATERMARK` | DATE / DATETIME | `PRDAFDEE (A)` | **Marca de Agua Temporal**: Proveniente de `A.FECHA_PROCESO`. Registra el sello de carga de la extracción desde PMM. |
| `prod_id` | INT64 | `LK_PRO_SKU (E)` | **ID de SKU Homologado (BI)**: Proveniente de `E.ID_SKU` tras cruzar `B.PRD_LVL_CHILD = E.ID_SKU`. |
| `proveedor_id` | INT64 | `LK_PRO_SKU (E)` | **ID de Proveedor por Defecto**: Proveniente de `E.ID_PROVEEDOR_DEF`. Identifica al proveedor principal del artículo. |
| `loc_id` | INT64 | `LK_ORG_LOCALFISICO (F)` | **ID de Local Físico Homologado (BI)**: Proveniente de `F.ID_LOCALFISICO` tras cruzar `D.ORG_LVL_CHILD = F.ID_LOCALFISICO`. |
| `day_id` | DATE | Calculado | **Fecha de Partición del Día**: Calculado como `CURRENT_DATE() - 1`. Llave de particionamiento físico de la tabla. |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones Técnicas

1. **Sincronización Estricta de Particiones en Capa Raw (`WHERE` sobre `A, B, C, D`):**
   - Aunque las tablas `B (PRDAPDEE)`, `C (PRDAPHEE)` y `D (PRDFXSEE)` se unen mediante `LEFT JOIN`, la cláusula `WHERE` exige explícitamente que `DATE(A.FECHA_PROCESO) = DATE_PROCESS`, `DATE(B.FECHA_PROCESO) = DATE_PROCESS`, `DATE(C.FECHA_PROCESO) = DATE_PROCESS` y `DATE(D.FECHA_PROCESO) = DATE_PROCESS`.
   - En la práctica, esto convierte los `LEFT JOIN` entre las 4 tablas de PMM en **`INNER JOIN` efectivos**: para que un registro de surtido se cargue, las 4 tablas crudas de PMM deben haber cargado exitosamente la foto del día `DATE_PROCESS`.
2. **Estrategia de Persistencia (`CREATE OR REPLACE TABLE`):**
   - A pesar de que la tabla define `PARTITION BY day_id`, la sentencia utilizada es `CREATE OR REPLACE TABLE`. Esto significa que en cada ejecución diaria la tabla completa es reemplazada únicamente con la foto del día procesado (`DATE_PROCESS`), sin acumular historia de días previos en `TB_TOT_BI_PE_SURTIDO`.
3. **⚠️ Observaciones Técnicas y Oportunidades de Mejora en el SQL:**
   - **Condición de Join en `PRDFXSEE (D)`:** En el cuarto `LEFT JOIN` (`ON A.PRD_AFH_KEY = D.PRD_AFH_KEY AND A.FECHA_PROCESO = C.FECHA_PROCESO`), se compara `A.FECHA_PROCESO = C.FECHA_PROCESO` en lugar de `A.FECHA_PROCESO = D.FECHA_PROCESO`. Si bien el `WHERE` final corrige el filtro forzando `DATE(D.FECHA_PROCESO) = DATE_PROCESS`, alinear la condición del `ON` hacia `D.FECHA_PROCESO` mejora la claridad y el *partition pruning* temprano.
   - **Huso Horario en `CURRENT_DATE() - 1`:** Mientras que el orquestador calcula `PRM_FEC_INI` usando explícitamente `CURRENT_DATE('America/Lima')`, dentro del SP la columna `day_id` se calcula con `CURRENT_DATE() - 1` (que por defecto en BigQuery utiliza `UTC`). Si la rutina se ejecuta entre las 19:00 y las 23:59 hora Lima (00:00 a 04:59 UTC del día siguiente), `CURRENT_DATE()` en UTC estará adelantado un día respecto a `DATE_PROCESS`. Usar directamente `DATE_PROCESS AS day_id` o `CURRENT_DATE('America/Lima') - 1` evita cualquier desfase horario.
