-- =====================================================================
-- File 04: PROOF THAT THE DATA WAS CLEANED
-- Run after:  EXEC pkg_wpdx_load.run_load(15);
-- Each query compares the RAW text in stg_wpdx with the CLEAN value in
-- water_point, for the same water points.
-- TIP: for clean screenshots, run one query at a time with Ctrl+Enter
-- (results grid) instead of Run Script.
-- =====================================================================

-- 1. What happened in the load (read / loaded / rejected)
SELECT run_id, rows_read, rows_loaded, rows_rejected, started_at
FROM   load_run ORDER BY run_id DESC;

SELECT reject_reason, COUNT(*) AS rows_rejected
FROM   load_reject GROUP BY reject_reason;

-- 2. Problems in the raw data vs the clean table (same water points)
SELECT 'Impossible install_year (<1950 or after report year)' AS issue,
       SUM(CASE WHEN s.install_year IS NOT NULL
                 AND ( TO_NUMBER(REGEXP_SUBSTR(s.install_year, '^[0-9]+')) < 1950
                    OR TO_NUMBER(REGEXP_SUBSTR(s.install_year, '^[0-9]+'))
                       > EXTRACT(YEAR FROM w.report_date) )
                THEN 1 ELSE 0 END) AS in_raw_data,
       SUM(CASE WHEN w.install_year < 1950
                 OR w.install_year > EXTRACT(YEAR FROM w.report_date)
                THEN 1 ELSE 0 END) AS in_clean_table
FROM   stg_wpdx s JOIN water_point w ON w.wpdx_id = s.wpdx_id
UNION ALL
SELECT 'local_population recorded as 0 (really unknown)',
       SUM(CASE WHEN REGEXP_LIKE(s.local_population, '^0(\.0*)?$') THEN 1 ELSE 0 END),
       SUM(CASE WHEN w.local_population = 0 THEN 1 ELSE 0 END)
FROM   stg_wpdx s JOIN water_point w ON w.wpdx_id = s.wpdx_id
UNION ALL
SELECT 'pressure above 100 (outlier)',
       SUM(CASE WHEN REGEXP_LIKE(s.pressure, '^[1-9][0-9]{2,}(\.[0-9]*)?$')
                 AND NOT REGEXP_LIKE(s.pressure, '^100(\.0*)?$') THEN 1 ELSE 0 END),
       SUM(CASE WHEN w.pressure > 100 THEN 1 ELSE 0 END)
FROM   stg_wpdx s JOIN water_point w ON w.wpdx_id = s.wpdx_id
UNION ALL
SELECT 'Distinct spellings of source name (fewer = merged)',
       COUNT(DISTINCT s.source), COUNT(DISTINCT w.source_id)
FROM   stg_wpdx s JOIN water_point w ON w.wpdx_id = s.wpdx_id;

-- 3. Side by side: raw value next to the cleaned value
--    (15 rows that had a bad install year or a population of 0)
SELECT SUBSTR(s.wpdx_id, 1, 15)          AS wpdx_id,
       SUBSTR(s.install_year, 1, 8)      AS raw_year,
       w.install_year                    AS clean_year,
       SUBSTR(s.local_population, 1, 10) AS raw_population,
       w.local_population                AS clean_population
FROM   stg_wpdx s
JOIN   water_point w ON w.wpdx_id = s.wpdx_id
WHERE  REGEXP_LIKE(s.local_population, '^0(\.0*)?$')
   OR  ( s.install_year IS NOT NULL
         AND TO_NUMBER(REGEXP_SUBSTR(s.install_year, '^[0-9]+')) < 1950 )
FETCH FIRST 15 ROWS ONLY;

-- 4. Source names that were standardised (raw spelling -> clean name)
SELECT SUBSTR(s.source, 1, 45)       AS raw_source,
       SUBSTR(ds.source_name, 1, 45) AS clean_source,
       COUNT(*)                      AS water_points
FROM   stg_wpdx s
JOIN   water_point w ON w.wpdx_id = s.wpdx_id
JOIN   data_source ds ON ds.source_id = w.source_id
WHERE  s.source <> ds.source_name
GROUP  BY s.source, ds.source_name
ORDER  BY water_points DESC;

-- 5. is_urban: text True/False converted to Y/N
SELECT s.is_urban AS raw_is_urban, w.is_urban AS clean_is_urban, COUNT(*) AS water_points
FROM   stg_wpdx s JOIN water_point w ON w.wpdx_id = s.wpdx_id
GROUP  BY s.is_urban, w.is_urban;

-- 6. Final shape of the clean data
SELECT current_status, COUNT(*) AS water_points
FROM   water_point GROUP BY current_status ORDER BY water_points DESC;