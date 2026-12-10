-- Phase 3: run the load, verify it, profile the data, test the rejection logic
-- Run as CROPINS, after 01_schema.sql, 02_districts.sql, 03a_external_table.sql
-- and 03b_rain_load_pkg.sql.  Run statements one block at a time (F5).

-- ---------------------------------------------------------------
-- 1. Load the real data (run ONCE: a re-run rejects every row as DUPLICATE
--    and adds a second load_report row)
-- ---------------------------------------------------------------
SET SERVEROUTPUT ON
EXEC rain_load_pkg.run_load;

-- ---------------------------------------------------------------
-- 2. Verify: clean table, rejected rows and the report must agree
-- ---------------------------------------------------------------
SELECT COUNT(*) AS rows_in_daily    FROM rainfall_daily;     -- 109590
SELECT COUNT(*) AS rows_in_rejected FROM rainfall_rejected;  -- 0 for the real file
SELECT report_id, rows_read, rows_loaded, rows_rejected, notes FROM load_report;

-- ---------------------------------------------------------------
-- 3. Profile the data (numbers used in the report)
-- ---------------------------------------------------------------
SELECT MIN(obs_date) AS first_day, MAX(obs_date) AS last_day,
       MIN(rain_mm) AS min_mm, MAX(rain_mm) AS max_mm,
       ROUND(AVG(rain_mm), 2) AS avg_mm,
       SUM(CASE WHEN rain_mm = 0 THEN 1 ELSE 0 END) AS zero_rain_days
FROM rainfall_daily;
-- Result obtained: 2016-01-01..2025-12-31, min 0, max 202.2, avg 3.47, 27522 zero days

SELECT COUNT(DISTINCT district_id) AS districts, MIN(c) AS fewest_days, MAX(c) AS most_days
FROM (SELECT district_id, COUNT(*) c FROM rainfall_daily GROUP BY district_id);
-- Result obtained: 30 districts, 3653 days each

-- Ten wettest days (all fall in the Feb-May wet season, so kept as real storms)
SELECT d.district_name, r.obs_date, r.rain_mm
FROM rainfall_daily r JOIN district_location d ON d.district_id = r.district_id
ORDER BY r.rain_mm DESC FETCH FIRST 10 ROWS ONLY;

-- Neighbouring districts often get identical rainfall on the same day
-- (Open-Meteo uses a coarse grid). Strongest pair: Kicukiro-Nyarugenge, 431 days.
SELECT COUNT(*) AS same_days, a.district_name AS district_1, b.district_name AS district_2
FROM rainfall_daily x
JOIN rainfall_daily y ON y.obs_date = x.obs_date
                     AND y.district_id > x.district_id
                     AND y.rain_mm = x.rain_mm AND x.rain_mm > 0
JOIN district_location a ON a.district_id = x.district_id
JOIN district_location b ON b.district_id = y.district_id
GROUP BY a.district_name, b.district_name
ORDER BY same_days DESC FETCH FIRST 10 ROWS ONLY;

-- ---------------------------------------------------------------
-- 4. TEST of the rejection logic (test rows, not real data)
--    data/test/rainfall_test.csv holds 8 deliberately bad rows. Copy it to
--    C:\oracle_data\rain\ (CR+LF line endings), then:
--
--      ALTER TABLE rainfall_ext LOCATION ('rainfall_test.csv');
--      EXEC rain_load_pkg.run_load;
--      SELECT reject_reason, district_name, obs_date, precipitation
--      FROM rainfall_rejected ORDER BY reject_id;
--
--    Expected: 8 rows read, 0 loaded, 8 rejected, with these reasons:
--      UNKNOWN_DISTRICT, BAD_DATE_FORMAT, DATE_OUT_OF_RANGE, MISSING_RAINFALL,
--      NON_NUMERIC_RAINFALL, NEGATIVE_RAINFALL, IMPLAUSIBLE_RAINFALL, DUPLICATE
--
--    Then restore the real state:
--      ALTER TABLE rainfall_ext LOCATION ('rainfall_raw.csv');
--      DELETE FROM rainfall_rejected;
--      DELETE FROM load_report WHERE rows_read = 8;
--      COMMIT;
--      TRUNCATE TABLE rainfall_staging;
--      INSERT INTO rainfall_staging (district_name, obs_date, precipitation)
--        SELECT district_name, obs_date, precipitation FROM rainfall_ext;
--      COMMIT;
-- ---------------------------------------------------------------
