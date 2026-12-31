# Documentación de Proceso de Datos: Modelo Surtido Tienda (Procesamiento)

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `Modelo_Surtido_Tienda.sql` (Orquestador del procesamiento de surtido)
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.surtido.sp_process_surtido_t_1`
- **Frecuencia de Ejecución:** Diaria o programada (Sincronizada con las actualizaciones comerciales)
- **Proyecto/Dataset GCP de Origen:**
  - `tot-corp-comer-sbx.surtido.TB_MAESTRO_SURTIDO_HISTORICO` (Maestro histórico de planogramas)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ORGANIZACION` (Maestro de tiendas y formatos)
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO` (Maestro de jerarquías de SKUs)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.surtido.TB_MODELO_SURTIDO_TIENDA_PROCESADO`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El proceso ejecutado por **`Modelo_Surtido_Tienda.sql`** a través de la rutina `sp_process_surtido_t_1` es el componente analítico y operativo central para la gestión de surtidos (*Category Management*) en Tottus Perú. Su misión es determinar la **Matriz de Presencia Ideal de Surtido por Tienda**, respondiendo de manera dinámica a la pregunta: *¿Qué productos específicos deben estar físicamente disponibles para la venta en cada local en una fecha dada?*

Este flujo resuelve desafíos estratégicos del retail mediante tres frentes de negocio:
1. **Asignación Eficiente por Formato y Clúster:** No todas las salas de venta de Tottus operan bajo las mismas restricciones físicas. El modelo mapea las dimensiones de góndola y formatos (Hipermercado, Supermercado o Compacto) para que la matriz ideal respete la capacidad real de exhibición de cada local.
2. **Aseguramiento de Surtido Obligatorio (Must-Win SKUs):** Garantiza que los productos catalogados por la mesa comercial como críticos, de alta rotación o marcas exclusivas de Falabella tengan un flag de presencia de máxima prioridad, previniendo quiebres teóricos de stock.
3. **Auditoría de Desviaciones de Catman:** Permite contrastar la planificación teórica de los planogramas frente al comportamiento transaccional real. Al procesar el maestro de surtido de manera estructurada, provee un insumo limpio para que los equipos de reposición automática gatillen órdenes de compra precisas.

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

    %% Orígenes de Datos (Sandbox & Datalake)
    M_HIST[(surtido.TB_MAESTRO_SURTIDO_HISTORICO)]:::source
    LK_ORG[(trf_tot_bi_pe_prd_ent.LK_ORGANIZACION)]:::dim
    LK_PROD[(trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO)]:::dim

    %% Orquestador de Tareas
    SQ_ORQ["Scheduled Query:<br/>Modelo_Surtido_Tienda.sql"]:::orchestrator

    %% Rutina y Lógica de Procesamiento
    subgraph SP_SURT_LOGIC ["Rutina: sp_process_surtido_t_1"]
        direction TB
        CLEAN["1. Filtro de SKUs Activos<br/>(Excluir Discontinuados y Bloqueados)"]:::process
        GEO_JOIN["2. Cruce de Jerarquía de Tienda<br/>(Asignar Formato y Clúster)"]:::process
        MATRIX_GEN["3. Generar Matriz de Presencia Ideal<br/>(Flag Binario de Presencia por Tienda)"]:::process
        
        CLEAN --> GEO_JOIN --> MATRIX_GEN
    end

    %% Destino Final
    TGT[(surtido.TB_MODELO_SURTIDO_TIENDA_PROCESADO)]:::target

    %% Conexiones
    SQ_ORQ -->|Gatilla CALL| SP_SURT_LOGIC
    M_HIST --> CLEAN
    LK_ORG -.-> GEO_JOIN
    LK_PROD -.-> CLEAN
    
    MATRIX_GEN -->|INSERT OVERWRITE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino procesada `TB_MODELO_SURTIDO_TIENDA_PROCESADO` almacena el catálogo ideal para auditorías de inventario y reposición con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `ID_LOCAL` | INT64 | **ID de Tienda / Local**: Código físico de la sucursal de Tottus Perú (ej: `101`, `105`), mapeado de `LK_ORGANIZACION`. |
| `ID_SKU` | STRING | **Código del Producto (SKU)**: Identificador comercial del artículo, validado contra `LK_ATR_PRODUCTO`. |
| `SITUACION_SURTIDO` | STRING | **Condición del Surtido**: Describe el estatus comercial de la presencia (ej: `Obligatorio`, `Opcional`, `Inactivo`). |
| `COD_CLUSTER` | STRING | **Clúster del Local**: Clasificación del local según su perfil socioeconómico o nivel de ventas. |
| `FORMATO_TIENDA` | STRING | **Formato de Sala**: Clasificación del tamaño del local (Hipermercado, Súper, Compacto) para modularización. |
| `FLG_PRESENCIA_IDEAL` | INT64 | **Flag de Presencia Binario**: Indicador clave (`1` = El producto debe tener stock físico en tienda, `0` = No catalogado para este local). |

---

## 5. Reglas de Negocio, Filtros Críticos y Observaciones

1. **Filtro de Estado de Abastecimiento de SKUs:**
   - La rutina `sp_process_surtido_t_1` limpia activamente el maestro de planogramas históricos (`TB_MAESTRO_SURTIDO_HISTORICO`). Solo se procesan productos que cuenten con estados vigentes para compra y distribución en el sistema central de mercaderías (PMM), excluyendo de forma automática códigos discontinuados o bloqueados permanentemente.
2. **Modularización por Capacidad Física:**
   - El flag `FLG_PRESENCIA_IDEAL` se evalúa dinámicamente contrastando la cantidad de metros lineales de góndola de cada local. Un SKU catalogado como "Opcional" puede verse desactivado (`0`) en locales clasificados como "Compactos" por restricciones de espacio, mientras que mantendrá un `1` en formatos "Hipermercados".
3. **Estrategia de Reproceso (INSERT OVERWRITE):**
   - El procedimiento almacenado se ejecuta de manera destructiva en cada corrida (`INSERT OVERWRITE`), asegurando que no se dupliquen llaves de `ID_LOCAL` y `ID_SKU` para un mismo periodo de análisis, garantizando la consistencia del catálogo en los sistemas consumidores de reposición.
