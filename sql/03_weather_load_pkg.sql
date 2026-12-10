-- =====================================================================
-- File 03: weather load and cleaning package (Oracle 19c)
-- Run after 01 and 02.
--
-- EASIEST WAY: run this file once, then run 10_load_kigali.sql, 11_load_huye.sql and
-- 12_load_musanze.sql (one run each). The manual 3 steps below are only for reference.
--
-- HOW TO USE (3 steps)
-- 1. Start a load and note the id it returns:
--      SET SERVEROUTPUT ON
--      DECLARE v NUMBER; BEGIN
--        v := weather_load_pkg.start_load('Kigali','kigali.csv');
--        DBMS_OUTPUT.PUT_LINE('load_id = '||v);
--      END;
--      /
-- 2. Import data/kigali_import.csv into stg_weather_raw (already cleaned of the
--    metadata lines, sorted by time, with matching column names):
--    SQL Developer: right-click stg_weather_raw > Import Data > pick the file,
--    tick "Header", check the 8 columns map by name (leave stg_id and load_id
--    unmapped), Finish. Then tag the imported rows with your load id:
--      UPDATE stg_weather_raw SET load_id = <load_id> WHERE load_id IS NULL;
--      COMMIT;
--    (location_name and source_file already come from the CSV.)
-- 3. Clean and load:
--      EXEC weather_load_pkg.clean_weather(<load_id>);
--
-- Cleaning decisions (explain these in your report):
--   * Unknown location, missing/bad time      -> rejected
--   * Non-numeric measurement                 -> rejected
--   * All four measurements missing           -> rejected
--   * Outliers outside plausible Rwanda range -> rejected, not changed
--       temperature -10..45 C, humidity 0..100, rain 0..100 mm/h, wind 0..150 km/h
--   * Duplicate (location, time) in the file  -> first kept, others rejected
--   * Already in weather_hourly               -> rejected (safe to re-run)
--   Rejected rows are kept in weather_rejects with the reason.
-- =====================================================================

CREATE OR REPLACE PACKAGE weather_load_pkg AS
  FUNCTION  start_load (p_location IN VARCHAR2, p_file IN VARCHAR2) RETURN NUMBER;
  PROCEDURE clean_weather (p_load_id IN NUMBER);
END weather_load_pkg;
/

CREATE OR REPLACE PACKAGE BODY weather_load_pkg AS

  FUNCTION start_load (p_location IN VARCHAR2, p_file IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO load_report (location_name, notes)
    VALUES (p_location, 'File: ' || p_file)
    RETURNING load_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END start_load;

  PROCEDURE clean_weather (p_load_id IN NUMBER) IS

    CURSOR c_stg (p_id NUMBER) IS
      SELECT stg_id, location_name, loc_id, obs_ts, temp, hum, rain, wind, wcode, raw_row,
             CASE
               WHEN loc_id IS NULL                 THEN 'Unknown location'
               WHEN time_t IS NULL                 THEN 'Missing time'
               WHEN obs_ts IS NULL                 THEN 'Bad time format'
               WHEN bad_num = 1                    THEN 'Non-numeric measurement'
               WHEN temp IS NULL AND hum IS NULL
                AND rain IS NULL AND wind IS NULL  THEN 'All measurements missing'
               WHEN temp NOT BETWEEN -10 AND 45    THEN 'Temperature outlier'
               WHEN hum  NOT BETWEEN 0 AND 100     THEN 'Humidity out of range'
               WHEN rain NOT BETWEEN 0 AND 100     THEN 'Rain out of range'
               WHEN wind NOT BETWEEN 0 AND 150     THEN 'Wind out of range'
               WHEN dup_rn > 1                     THEN 'Duplicate in file'
               WHEN EXISTS (SELECT 1 FROM weather_hourly w
                             WHERE w.location_id = loc_id AND w.obs_time = obs_ts)
                                                   THEN 'Already loaded'
             END AS reason
        FROM (
          SELECT stg_id, location_name, loc_id, time_t, dup_rn,
                 CASE WHEN time_t IS NOT NULL
                       AND VALIDATE_CONVERSION(time_t AS TIMESTAMP, 'YYYY-MM-DD"T"HH24:MI') = 1
                      THEN TO_TIMESTAMP(time_t, 'YYYY-MM-DD"T"HH24:MI') END AS obs_ts,
                 CASE WHEN VALIDATE_CONVERSION(t1 AS NUMBER, '9999999.99') = 1
                      THEN TO_NUMBER(t1, '9999999.99') END AS temp,
                 CASE WHEN VALIDATE_CONVERSION(t2 AS NUMBER, '9999999.99') = 1
                      THEN TO_NUMBER(t2, '9999999.99') END AS hum,
                 CASE WHEN VALIDATE_CONVERSION(t3 AS NUMBER, '9999999.99') = 1
                      THEN TO_NUMBER(t3, '9999999.99') END AS rain,
                 CASE WHEN VALIDATE_CONVERSION(t4 AS NUMBER, '9999999.99') = 1
                      THEN TO_NUMBER(t4, '9999999.99') END AS wind,
                 CASE WHEN VALIDATE_CONVERSION(t5 AS NUMBER, '9999999.99') = 1
                      THEN TO_NUMBER(t5, '9999999.99') END AS wcode,
                 CASE WHEN (t1 IS NOT NULL AND VALIDATE_CONVERSION(t1 AS NUMBER, '9999999.99') = 0)
                        OR (t2 IS NOT NULL AND VALIDATE_CONVERSION(t2 AS NUMBER, '9999999.99') = 0)
                        OR (t3 IS NOT NULL AND VALIDATE_CONVERSION(t3 AS NUMBER, '9999999.99') = 0)
                        OR (t4 IS NOT NULL AND VALIDATE_CONVERSION(t4 AS NUMBER, '9999999.99') = 0)
                        OR (t5 IS NOT NULL AND VALIDATE_CONVERSION(t5 AS NUMBER, '9999999.99') = 0)
                      THEN 1 ELSE 0 END AS bad_num,
                 raw_row
            FROM (
              SELECT s.stg_id,
                     s.location_name,
                     l.location_id            AS loc_id,
                     TRIM(s.time_raw)         AS time_t,
                     TRIM(s.temp_raw)         AS t1,
                     TRIM(s.humidity_raw)     AS t2,
                     TRIM(s.precip_raw)       AS t3,
                     TRIM(s.wind_raw)         AS t4,
                     TRIM(s.code_raw)         AS t5,
                     ROW_NUMBER() OVER (PARTITION BY l.location_id, TRIM(s.time_raw)
                                        ORDER BY s.stg_id) AS dup_rn,
                     SUBSTR(s.time_raw||','||s.temp_raw||','||s.humidity_raw||','||
                            s.precip_raw||','||s.wind_raw||','||s.code_raw, 1, 500) AS raw_row
                FROM stg_weather_raw s
                LEFT JOIN locations l
                  ON UPPER(l.location_name) = UPPER(TRIM(s.location_name))
               WHERE s.load_id = p_id
            )
        );

    TYPE t_rows IS TABLE OF c_stg%ROWTYPE;
    v_rows  t_rows;
    v_good  t_rows;
    v_bad   t_rows;

    v_read     NUMBER := 0;
    v_loaded   NUMBER := 0;
    v_rejected NUMBER := 0;

    e_no_rows EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_no_rows, -20101);
  BEGIN
    OPEN c_stg(p_load_id);
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT 1000;
      EXIT WHEN v_rows.COUNT = 0;

      v_good := t_rows();
      v_bad  := t_rows();
      v_read := v_read + v_rows.COUNT;

      FOR i IN 1 .. v_rows.COUNT LOOP
        IF v_rows(i).reason IS NULL THEN
          v_good.EXTEND;  v_good(v_good.LAST) := v_rows(i);
        ELSE
          v_bad.EXTEND;   v_bad(v_bad.LAST)   := v_rows(i);
        END IF;
      END LOOP;

      FORALL i IN 1 .. v_good.COUNT
        INSERT INTO weather_hourly
          (location_id, obs_time, temperature_c, humidity_pct,
           precipitation_mm, wind_speed_kmh, weather_code)
        VALUES
          (v_good(i).loc_id, v_good(i).obs_ts, v_good(i).temp, v_good(i).hum,
           v_good(i).rain, v_good(i).wind, v_good(i).wcode);

      FORALL i IN 1 .. v_bad.COUNT
        INSERT INTO weather_rejects (load_id, location_name, raw_row, reject_reason)
        VALUES (p_load_id, v_bad(i).location_name, v_bad(i).raw_row, v_bad(i).reason);

      v_loaded   := v_loaded   + v_good.COUNT;
      v_rejected := v_rejected + v_bad.COUNT;
    END LOOP;
    CLOSE c_stg;

    IF v_read = 0 THEN
      RAISE_APPLICATION_ERROR(-20101,
        'No staging rows found for load_id ' || p_load_id ||
        '. Import the CSV and tag the rows with this load_id first.');
    END IF;

    UPDATE load_report
       SET rows_read = v_read, rows_loaded = v_loaded, rows_rejected = v_rejected
     WHERE load_id = p_load_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20102,
        'Unknown load_id ' || p_load_id || '. Call start_load first.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Load ' || p_load_id || ': read=' || v_read ||
                         ', loaded=' || v_loaded || ', rejected=' || v_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END clean_weather;

END weather_load_pkg;
/

-- ---------------------------------------------------------------------
-- Checks to run after a load (and to screenshot for your report)
-- ---------------------------------------------------------------------
-- SELECT * FROM load_report ORDER BY load_id;
-- SELECT reject_reason, COUNT(*) FROM weather_rejects GROUP BY reject_reason ORDER BY 2 DESC;
-- SELECT l.location_name, COUNT(*) AS rows_loaded, MIN(w.obs_time) AS first_time, MAX(w.obs_time) AS last_time
--   FROM weather_hourly w JOIN locations l ON l.location_id = w.location_id GROUP BY l.location_name;
