BEGIN

/*ANALISTA*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_ANALISTA` (
    ANALISTA STRING,
    SUBCLASE STRING
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/Analistas_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );

/*CLUSTER TIENDAS*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_CLUSTERIZACIONTIENDAS` (
    CLUSTER_KVI		STRING,	
    SUB_CLUSTER		STRING,	
    CODIGO_TIENDA		INTEGER,	
    NOMBRE_TIENDA		STRING,	
    CLUSTER_KVI_1		STRING,	
    CLUSTER_KVI_2		STRING,	
    CLUSTER_KVI_SUB_CLUSTER		STRING,	
    ORDEN		INTEGER,	
    ORDEN_SUB_CLUSTER		STRING,	
    TAMANO		STRING,	
    ZONA		STRING,	
    CLUSTER_1		STRING,	
    CLUSTER_2		STRING,	
    CLUSTER_3		STRING,	
    CLUSTER_4		STRING,	
    CLUSTER_5		STRING,	
    CLUSTER_6		STRING,	
    CLUSTER_7		STRING,	
    CLUSTER_8		STRING,	
    CLUSTER_9		STRING,	
    CLUSTER_10		STRING,	
    CLUSTER_11		STRING,	
    CLUSTER_12		STRING,	
    CLUSTER_13		STRING,	
    CLUSTER_14		STRING,	
    CLUSTER_15		STRING,	
    CLUSTER_16		STRING,	
    CLUSTER_17		STRING,	
    CLUSTER_18		STRING,	
    CLUSTER_19		STRING,	
    CLUSTER_20		STRING,	
    CLUSTER_21		STRING,	
    CLUSTER_22		STRING,	
    CLUSTER_23		STRING,	
    CLUSTER_24		STRING,	
    CLUSTER_25		STRING,	
    CLUSTER_26		STRING,	
    CLUSTER_27		STRING,	
    CLUSTER_28		STRING,	
    CLUSTER_29		STRING,	
    CLUSTER_30		STRING
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/ClusterizacionTiendas_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );

/*NO PLANOGRAMAR*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_NOPLANOGRAMAR` (
    TIPO		STRING,
    CODIGO		STRING	
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/NoPlanogramar_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );


/*DIAS OBJETIVO*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_DIASOBJETIVO` (
    CLASE		STRING,
    SUBCLASE		STRING,
    DSG_VSD		FLOAT64,
    FACING_PROMEDIO		FLOAT64
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/DiasObjetivoCatman_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );


/*RXP*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_RXP` (
    SUBCLASE		STRING,
    MARCA		STRING,
    RXP_NETO		FLOAT64	
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/RXP_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );


/*DESC SKU*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_DESC_SKU` (
    COD_SKU		STRING,
    DESC_1		STRING,
    DESC_2		STRING,
    DESC_3		STRING,
    DESC_4		STRING,
    DESC_5		STRING,
    DESC_6		STRING,
    DESC_7		STRING,
    DESC_8		STRING,
    DESC_9		STRING,
    DESC_10		STRING,
    DESC_11		STRING,
    DESC_12		STRING
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/DESC_SKU_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );


/*SKVI*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_SKVI` (
    GRUPO_CLUSTER		STRING,
    TOP_SKUS		STRING,
    SKU		STRING,
    PRODUCTO		STRING,
    MARCA		STRING,
    VENTASI		STRING
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/SKVI_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );


/*TOP90*/
  LOAD DATA OVERWRITE `tot-corp-comer-sbx.catman.WRK_TOT_BI_PE_CATMAN_TOP90` (
    CLAVE		STRING,	
    ORDEN_SUB_CLUSTER		STRING,	
    COD_SKU		STRING,	
    TOP_90		STRING
  )
  FROM FILES (
    format = 'CSV',
    uris = ['gs://upload_dataentries/ic_tottus_pe_dataentries/CATMAN/TOP90_PE.CSV'],
    field_delimiter = ';',
    skip_leading_rows = 1
  );

END