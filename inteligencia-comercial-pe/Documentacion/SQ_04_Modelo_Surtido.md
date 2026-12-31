# Documentación de Proceso de Datos: Modelo Surtido

## 1. Ficha Técnica del Proceso

- **Nombre de la Scheduled Query / Proceso:** `Modelo_Surtido.sql` (Relacionado con la rutina de surtido del dataset `surtido`)
- **Rutina Asociada (Stored Procedure):** `tot-corp-comer-sbx.surtido.sp_process_surtido_t_1` (Invocada de manera anidada en el pipeline del modelo)
- **Frecuencia de Ejecución:** Diaria / Semanal
- **Proyecto/Dataset GCP de Origen:**
  - `tot-bi-corp-datalake-prd.trf_tot_bi_pe_prd_ent` (Maestros del Datalake)
  - `tot-corp-comer-sbx.surtido` (Sandbox del Modelo de Surtido)
- **Proyecto/Dataset GCP de Destino:** `tot-corp-comer-sbx.surtido.TB_MODELO_SURTIDO_TIENDA_PROCESADO`
- **Responsable del Proceso:** Equipo de Inteligencia Comercial - Tottus PE

---

## 2. Descripción de Negocio (¿Qué hace y para qué sirve?)

El **Modelo de Surtido** es el cerebro estratégico que define qué productos (SKUs) deben estar disponibles físicamente para la venta en cada una de las tiendas de Tottus Perú. En el retail moderno, no todas las tiendas pueden ni deben tener el mismo catálogo de productos, ya que esto depende del tamaño físico de la sala de ventas (formato: Hipermercado, Súper, Compacto) y del comportamiento demográfico de sus clientes (clúster).

Este pipeline consolida y procesa la información de disponibilidad ideal para permitir al equipo de Inteligencia Comercial y Operaciones:
1. **Garantizar la presencia del Surtido Obligatorio (Must-Win SKUs):** Asegurar que los productos catalogados como críticos o de alta demanda estén siempre asignados a las tiendas correspondientes.
2. **Evitar quiebres de stock y sobrestock teóricos:** Al alinear el maestro de surtido teórico con los sistemas de reposición, se evita que las tiendas pidan mercadería que no pertenece a su módulo o que dejen de recibir productos estrella.
3. **Auditar el Surtido Activo vs. Surtido Real:** Evaluar de manera diaria las desviaciones entre lo que la mesa comercial planificó en el planograma (`catman` / `surtido`) versus lo que realmente registra transacciones o inventario físico en sala.

---

## 3. Linaje y Flujo de Datos (Diagrama Mermaid)

```mermaid
flowchart TD
    %% Definición de Estilos
    classDef source fill:#232F3E,stroke:#3F51B5,stroke-width:2px,color:#fff;
    classDef dim fill:#607D8B,stroke:#37474F,stroke-width:2px,color:#fff;
    classDef process fill:#2196F3,stroke:#1565C0,stroke-width:2px,color:#fff;
    classDef target fill:#4CAF50,stroke:#2E7D32,stroke-width:2px,color:#fff;

    %% Orígenes de Datos
    M_SURTIDO[(tot-corp-comer-sbx.surtido.TB_MAESTRO_SURTIDO_HISTORICO)]:::source
    T_TIENDAS[(trf_tot_bi_pe_prd_ent.LK_ORGANIZACION)]:::dim
    T_PRODUCTOS[(trf_tot_bi_pe_prd_ent.LK_ATR_PRODUCTO)]:::dim

    %% Scheduled Query / Stored Procedure
    subgraph SP_SURT_LOGIC ["Rutina: sp_process_surtido_t_1"]
        direction TB
        FILT_ACT["1. Filtrar SKUs Activos Comercialmente<br/>(Excluir inactivos y discontinuados)"]:::process
        JOIN_GEO["2. Cruzar con Clúster de Tiendas y Formatos"]:::process
        MAP_REB["3. Generar Matriz de Presencia Ideal de Surtido por Local"]:::process
    end

    %% Destino Final
    TGT[(surtido.TB_MODELO_SURTIDO_TIENDA_PROCESADO)]:::target

    %% Conexiones
    M_SURTIDO --> FILT_ACT
    T_TIENDAS -.-> JOIN_GEO
    T_PRODUCTOS -.-> FILT_ACT
    
    MAP_REB -->|INSERT OVERWRITE| TGT
```

---

## 4. Diccionario de Datos del Proceso

La tabla destino `TB_MODELO_SURTIDO_TIENDA_PROCESADO` almacena el catálogo ideal a nivel de tienda y producto con la siguiente estructura:

| Campo Técnico | Tipo de Dato | Descripción de Negocio y Regla de Transformación |
|---|---|---|
| `ID_LOCAL` | INT64 | **ID de Tienda**: Código único de la tienda de Tottus Perú analizada. |
| `ID_SKU` | STRING | **Código de SKU**: Clave del producto asociada a la tabla maestra `LK_ATR_PRODUCTO`. |
| `SITUACION_SURTIDO` | STRING | **Estado del Surtido**: Define la condición del producto en esa tienda (ej: `Obligatorio`, `Opcional`, `Excluido`, `Inactivo`). |
| `COD_CLUSTER` | STRING | **Clúster de Tienda**: Clasificación sociodemográfica o por volumen de la tienda. |
| `FORMATO_TIENDA` | STRING | **Formato de la Sala**: Define si la tienda opera como Hipermercado, Supermercado o Compacto. |
| `FLG_PRESENCIA_IDEAL` | INT64 | **Flag de Presencia**: Indicador binario (`1` = El producto debe estar físicamente en tienda, `0` = No debe estar). |

---

## 5. Reglas de Negocio y Filtros Críticos

1. **Filtro de Estado del Producto:**
   - Para evitar catalogar productos que ya no se pueden abastecer, el proceso filtra y limpia activamente todos los SKUs que figuren con estado "Discontinuado", "Bloqueado para Compras" o "Inactivo permanente" en el ERP de mercaderías (PMM).
2. **Asignación por Clúster de Surtido:**
   - La regla de negocio evalúa la matriz de compatibilidad de categorías: ciertos productos de alto valor o especialidades gourmet solo se activan (`FLG_PRESENCIA_IDEAL = 1`) en clústeres tipo A, mientras que los productos básicos de primera necesidad se asignan con presencia del 100% en todas las tiendas.
3. **Sincronización con Catman (Category Management):**
   - El modelo contrasta los metros lineales disponibles de góndola de cada tienda física para asegurar que el surtido ideal propuesto quepa físicamente en el espacio asignado por planogramas.
