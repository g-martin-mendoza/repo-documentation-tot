WITH calendar AS (
    SELECT day AS day_id FROM UNNEST(GENERATE_DATE_ARRAY(DATE_TRUNC(DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 2 YEAR), YEAR), LAST_DAY(CURRENT_DATE('America/Lima'),YEAR), INTERVAL 1 DAY)) AS day
  ),
caldtlee AS (select CALCUR id_diaanalisis,
                     CALCYR id_anio_comercial,
                     CALCPR id_mes_comercial,
                     CALCWY id_semana_comercial,
                     CALCDW id_diasemana,
                     CALCDY id_diaanio_comercial,
                from tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CALDTLEE
               where fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 2 DAY)
               --and CALCUR >= '2025-01-01' order by 1
               ),
ref_date_com AS (
  -- Obtener el mes comercial correspondiente a la fecha de referencia
  SELECT 
    r1.CALCYR AS ref_anio_com,
    r1.CALCPR AS ref_mes_com,
    r1.CALCWY AS ref_sem_com,
    r2.CALCYR AS ref_anio_com_52,
    r2.CALCWY AS ref_semana_com_52,
    r2.CALCPR AS ref_mes_com_52,
    r3.CALCYR AS ref_anio_com_12,
    r3.CALCWY AS ref_semana_com_12,
    r3.CALCPR AS ref_mes_com_12
  FROM `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CALDTLEE` r1
  JOIN `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CALDTLEE` r2 ON 1 = 1
  JOIN `tot-bi-corp-datalake-prd.raw_tot_bi_pe_pmm_prd_dms.CALDTLEE` r3 ON 1 = 1
  WHERE r1.fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 2 DAY) AND r1.CALCUR = ref_date
    AND r2.fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 2 DAY) AND r2.CALCUR = DATE_ADD(DATE_SUB(ref_date, INTERVAL 364 DAY), INTERVAL 1 WEEK)
    AND r3.fecha_proceso = DATE_SUB(CURRENT_DATE('America/Lima'), INTERVAL 2 DAY) AND r3.CALCUR = DATE_ADD(DATE_SUB(ref_date, INTERVAL 364 DAY), INTERVAL 1 MONTH)
  LIMIT 1
),

range_month_com AS (
  SELECT
    id_anio_comercial,
    id_mes_comercial,
    MIN(id_diaanalisis) AS ini_diaanalisis,
    MAX(id_diaanalisis) AS fin_diaanalisis
  FROM caldtlee
  GROUP BY 1,2
),
 
range_week_com AS (
  SELECT
    id_anio_comercial,
    id_semana_comercial,
    MIN(id_diaanalisis) AS ini_diaanalisis,
    MAX(id_diaanalisis) AS fin_diaanalisis
  FROM caldtlee
  GROUP BY 1,2
),
 
ref_date_com_flags AS (
  SELECT
    r1.ref_anio_com,
    r1.ref_mes_com,
    r1.ref_sem_com,
    r3.ini_diaanalisis AS fecha_ini_mes_com_12,
    r7.ini_diaanalisis AS fecha_ini_mes_com_12_ap,
    r5.ini_diaanalisis AS fecha_ini_sem_com_52,
    r9.ini_diaanalisis AS fecha_ini_sem_com_52_ap
  FROM ref_date_com r1
  INNER JOIN range_month_com r3
    ON r3.id_anio_comercial = r1.ref_anio_com_12 AND r3.id_mes_comercial = r1.ref_mes_com_12
  INNER JOIN range_week_com r5
    ON r5.id_anio_comercial = r1.ref_anio_com_52 AND r5.id_semana_comercial = r1.ref_semana_com_52
  INNER JOIN range_month_com r7
    ON r7.id_anio_comercial = r1.ref_anio_com_12 - 1 AND r7.id_mes_comercial = r1.ref_mes_com_12
  INNER JOIN range_week_com r9
    ON r9.id_anio_comercial = r1.ref_anio_com_52 - 1 AND r9.id_semana_comercial = r1.ref_semana_com_52
)

  SELECT 
    c.day_id,
    DATE_SUB(c.day_id, INTERVAL 1 YEAR) day_id_greg_ly,
    DATE_SUB(c.day_id, INTERVAL 364 DAY) day_id_comer_ly,
    ROW_NUMBER() OVER (PARTITION BY CAST(CONCAT(CAST(b.id_anio_comercial AS STRING), LPAD(CAST(b.id_mes_comercial AS STRING), 2, '0'))AS INT64) ORDER BY c.day_id) as id_diames_com,
    ROW_NUMBER() OVER (PARTITION BY CAST(FORMAT_DATE("%Y%m", b.id_diaanalisis) AS INT64) ORDER BY c.day_id) as id_diames_greg,
    CAST(CONCAT(CAST(b.id_anio_comercial AS STRING), LPAD(CAST(b.id_mes_comercial AS STRING), 2, '0'))AS INT64) AS id_aniomes_com,
    CAST(FORMAT_DATE("%Y%m", b.id_diaanalisis) AS INT64) AS id_aniomes_greg,
    CAST(CONCAT(CAST(b.id_anio_comercial AS STRING), LPAD(CAST(b.id_semana_comercial AS STRING), 2, '0')) AS INT64) AS id_aniosemana_com,
    EXTRACT(YEAR FROM b.id_diaanalisis) AS id_anio_greg,
    b.id_anio_comercial AS id_anio_com,
    b.id_mes_comercial AS id_mes_com,
    CAST(FORMAT_DATE("%m", b.id_diaanalisis) AS INT64) AS id_mes_greg,
    b.id_semana_comercial AS id_semana_com,

    -- Día exacto
    CAST(c.day_id = ref_date AS INT64) AS is_today,

    -- Año gregoriano
    CAST(EXTRACT(YEAR FROM c.day_id) = EXTRACT(YEAR FROM ref_date) AS INT64) AS is_this_year_greg,
    CAST(EXTRACT(YEAR FROM c.day_id) = EXTRACT(YEAR FROM DATE_SUB(ref_date, INTERVAL 1 YEAR)) AS INT64) AS is_last_year_greg,
 
    -- Mes gregoriano
    CAST((EXTRACT(YEAR FROM c.day_id), EXTRACT(MONTH FROM c.day_id)) =
    (EXTRACT(YEAR FROM ref_date), EXTRACT(MONTH FROM ref_date)) AS INT64) AS is_this_month_greg,
 
    CAST((EXTRACT(YEAR FROM c.day_id), EXTRACT(MONTH FROM c.day_id)) =
    (EXTRACT(YEAR FROM DATE_SUB(ref_date, INTERVAL 1 YEAR)), EXTRACT(MONTH FROM DATE_SUB(ref_date, INTERVAL 1 YEAR))) AS INT64)
    AS is_last_month_greg,
 
    -- Mes comercial
    CAST((b.id_anio_comercial = r.ref_anio_com AND b.id_mes_comercial = r.ref_mes_com) AS INT64) AS is_this_month_com,
 
    CAST((b.id_anio_comercial = r.ref_anio_com - 1 AND b.id_mes_comercial = r.ref_mes_com) AS INT64) AS is_last_month_com,
 
    -- Semana comercial
    CAST((b.id_anio_comercial = r.ref_anio_com AND b.id_semana_comercial = r.ref_sem_com) AS INT64) AS is_this_week_com,
 
    CAST((b.id_anio_comercial = r.ref_anio_com - 1 AND b.id_semana_comercial = r.ref_sem_com) AS INT64) AS is_last_week_com,
 
    -- Flag últimos 30 días
    CAST(c.day_id BETWEEN DATE_ADD(DATE_SUB(ref_date, INTERVAL 30 DAY), INTERVAL 1 DAY) AND LAST_DAY(ref_date) AS INT64) AS flag_last_30_days_ty,
    -- Flag últimos 30 días ly
    CAST(c.day_id BETWEEN DATE_SUB(DATE_ADD(DATE_SUB(ref_date, INTERVAL 30 DAY), INTERVAL 1 DAY), INTERVAL 364 DAY) AND DATE_SUB(LAST_DAY(ref_date), INTERVAL 364 DAY) AS INT64) AS flag_last_30_days_ly,
   
    -- Flag últimas 52 semanas (comercial)
    CAST(
      c.day_id
      BETWEEN
      fecha_ini_sem_com_52
      AND
      ref_date
      AS INT64
    ) AS flag_last_52_week_ty,
    CAST(
      c.day_id
      BETWEEN
      fecha_ini_sem_com_52_ap
      AND
      DATE_SUB(ref_date, INTERVAL 364 DAY)
      AS INT64
    ) AS flag_last_52_week_ly,
 
    -- Flag últimos 12 meses (gregoriano)
    CAST(c.day_id BETWEEN DATE_TRUNC(DATE_SUB(ref_date, INTERVAL 11 MONTH), MONTH)
      AND ref_date AS INT64) AS flag_last_12_month_greg_ty,
 
    CAST(c.day_id BETWEEN DATE_TRUNC(DATE_SUB(DATE_SUB(ref_date, INTERVAL 11 MONTH), INTERVAL 1 YEAR), MONTH)
      AND DATE_SUB(ref_date, INTERVAL 1 YEAR) AS INT64) AS flag_last_12_month_greg_ly,
 
    -- Flag últimos 12 meses (comercial)
    CAST(
      c.day_id
      BETWEEN
      fecha_ini_mes_com_12
      AND
      ref_date
      AS INT64
    ) AS flag_last_12_month_com_ty,
 
    CAST(
      c.day_id
      BETWEEN
      fecha_ini_mes_com_12_ap
      AND
      DATE_SUB(ref_date, INTERVAL 364 DAY)
      AS INT64
    ) AS flag_last_12_month_com_ly,
 
    -- Flag últimos 2 años (gregoriano)
    CAST(c.day_id BETWEEN DATE_TRUNC(DATE_SUB(ref_date, INTERVAL 1 YEAR), YEAR)
      AND ref_date AS INT64) AS flag_last_2_year_ty,
 
    CAST(c.day_id BETWEEN DATE_TRUNC(DATE_SUB(ref_date, INTERVAL 2 YEAR), YEAR)
      AND DATE_SUB(ref_date, INTERVAL 1 YEAR) AS INT64) AS flag_last_2_year_ly

  FROM calendar c
  INNER JOIN caldtlee b ON c.day_id = b.id_diaanalisis
  --LEFT JOIN ref_date_com_flags r ON b.id_anio_comercial = r.ref_anio_com AND b.id_mes_comercial = r.ref_mes_com
  CROSS JOIN ref_date_com_flags r
  ORDER BY 1