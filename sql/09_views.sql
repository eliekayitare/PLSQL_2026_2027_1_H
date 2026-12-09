-- 09_views.sql
-- Run as RTS_IMDS.
--   v_q1 .. v_q5 : one view per proposal question (used by the notebook charts)
--   v_ai_*       : the ONLY objects the AI user can read
--   pkg_analyst  : prints each answer with DBMS_OUTPUT (Option B style, for the demo)

-- =====================================================================
-- Q1. Which areas and road settings have the most serious and fatal accidents?
-- =====================================================================
CREATE OR REPLACE VIEW v_q1_areas AS
SELECT ar.area_name,
       COUNT(*)                                                         AS total_accidents,
       SUM(CASE WHEN a.severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) AS serious_fatal,
       SUM(CASE WHEN a.severity = 'FATAL' THEN 1 ELSE 0 END)              AS fatal,
       ROUND(100 * SUM(CASE WHEN a.severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) / COUNT(*), 1) AS serious_fatal_pct
FROM accidents a
JOIN road_segments s ON s.segment_id = a.segment_id
JOIN areas ar        ON ar.area_id   = s.area_id
GROUP BY ar.area_name;

CREATE OR REPLACE VIEW v_q1_blackspots AS
SELECT s.segment_id, ar.area_name, s.junction_type, s.lanes, s.alignment, s.surface_type,
       COUNT(*)                                                         AS total_accidents,
       SUM(CASE WHEN a.severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) AS serious_fatal,
       SUM(CASE WHEN a.severity = 'FATAL' THEN 1 ELSE 0 END)              AS fatal,
       s.is_blackspot
FROM accidents a
JOIN road_segments s ON s.segment_id = a.segment_id
JOIN areas ar        ON ar.area_id   = s.area_id
GROUP BY s.segment_id, ar.area_name, s.junction_type, s.lanes, s.alignment, s.surface_type, s.is_blackspot;

-- =====================================================================
-- Q2. How do weather, light and surface change the serious/fatal share?
-- =====================================================================
CREATE OR REPLACE VIEW v_q2_conditions AS
SELECT weather, light_cond, surface_cond,
       COUNT(*)                                                         AS total_accidents,
       SUM(CASE WHEN severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) AS serious_fatal,
       ROUND(100 * SUM(CASE WHEN severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) / COUNT(*), 1) AS serious_fatal_pct
FROM accidents
GROUP BY weather, light_cond, surface_cond;

-- =====================================================================
-- Q3. Which vehicle types are most involved in accidents after dark?
-- =====================================================================
CREATE OR REPLACE VIEW v_q3_night_vehicles AS
SELECT v.vehicle_type,
       SUM(CASE WHEN a.light_cond LIKE 'Darkness%' THEN 1 ELSE 0 END)     AS dark_accidents,
       SUM(CASE WHEN a.light_cond NOT LIKE 'Darkness%' THEN 1 ELSE 0 END) AS daylight_accidents,
       COUNT(*)                                                         AS total_accidents,
       ROUND(100 * SUM(CASE WHEN a.light_cond LIKE 'Darkness%' THEN 1 ELSE 0 END) / COUNT(*), 1) AS dark_pct
FROM accidents a
JOIN accident_vehicles av ON av.accident_id = a.accident_id
JOIN vehicles v           ON v.vehicle_id   = av.vehicle_id
GROUP BY v.vehicle_type;

-- =====================================================================
-- Q4. Which hours and days have the most serious and fatal accidents?
-- =====================================================================
CREATE OR REPLACE VIEW v_q4_hour_day AS
SELECT TO_NUMBER(SUBSTR(accident_time, 1, 2)) AS hour_of_day,
       day_of_week,
       CASE day_of_week WHEN 'Monday' THEN 1 WHEN 'Tuesday' THEN 2 WHEN 'Wednesday' THEN 3
                        WHEN 'Thursday' THEN 4 WHEN 'Friday' THEN 5 WHEN 'Saturday' THEN 6 ELSE 7 END AS day_no,
       COUNT(*)                                                         AS total_accidents,
       SUM(CASE WHEN severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) AS serious_fatal
FROM accidents
GROUP BY TO_NUMBER(SUBSTR(accident_time, 1, 2)), day_of_week;

-- =====================================================================
-- Q5. Which driver profiles have the highest serious/fatal share?
-- =====================================================================
CREATE OR REPLACE VIEW v_q5_driver_profile AS
SELECT d.age_band, d.experience, d.license_status,
       COUNT(*)                                                           AS total_accidents,
       SUM(CASE WHEN a.severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) AS serious_fatal,
       ROUND(100 * SUM(CASE WHEN a.severity IN ('SERIOUS','FATAL') THEN 1 ELSE 0 END) / COUNT(*), 1) AS serious_fatal_pct
FROM accidents a
JOIN accident_vehicles av ON av.accident_id = a.accident_id
JOIN vehicles v           ON v.vehicle_id   = av.vehicle_id
JOIN drivers d            ON d.driver_id    = v.driver_id
GROUP BY d.age_band, d.experience, d.license_status;

-- =====================================================================
-- AI views: readable, no internal IDs of people, read-only
-- =====================================================================
CREATE OR REPLACE VIEW v_ai_accidents AS
SELECT a.accident_id, ar.area_name AS area, s.junction_type, s.surface_type,
       a.day_of_week, a.accident_time, TO_NUMBER(SUBSTR(a.accident_time, 1, 2)) AS hour_of_day,
       a.light_cond, a.weather, a.surface_cond, a.collision_type, a.cause,
       a.severity, a.casualties, a.vehicles_involved,
       v.vehicle_type, d.age_band AS driver_age_band, d.experience AS driver_experience,
       d.license_status AS driver_license_status
FROM accidents a
JOIN road_segments s      ON s.segment_id   = a.segment_id
JOIN areas ar             ON ar.area_id     = s.area_id
LEFT JOIN accident_vehicles av ON av.accident_id = a.accident_id
LEFT JOIN vehicles v      ON v.vehicle_id   = av.vehicle_id
LEFT JOIN drivers d       ON d.driver_id    = v.driver_id;

CREATE OR REPLACE VIEW v_ai_blackspots AS
SELECT * FROM v_q1_blackspots;

CREATE OR REPLACE VIEW v_ai_risk AS
SELECT method, light_cond, collision_type, time_band,
       ROUND(risk * 100, 1) AS risk_pct, sample_size
FROM risk_predictions;

CREATE OR REPLACE VIEW v_ai_tickets_summary AS
SELECT vi.violation_code, vi.description, t.status,
       COUNT(*) AS tickets, SUM(t.fine_amount) AS total_fines
FROM tickets t
JOIN violations vi ON vi.violation_id = t.violation_id
GROUP BY vi.violation_code, vi.description, t.status;

-- The AI user may read these 4 views and nothing else
GRANT SELECT ON v_ai_accidents       TO ai_reader;
GRANT SELECT ON v_ai_blackspots      TO ai_reader;
GRANT SELECT ON v_ai_risk            TO ai_reader;
GRANT SELECT ON v_ai_tickets_summary TO ai_reader;

-- =====================================================================
-- pkg_analyst: prints the answer to each question (read-only)
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_analyst AS
  PROCEDURE q1_blackspots (p_user_id NUMBER, p_top NUMBER DEFAULT 10);
  PROCEDURE q2_conditions (p_user_id NUMBER, p_top NUMBER DEFAULT 10);
  PROCEDURE q3_night_vehicles (p_user_id NUMBER, p_top NUMBER DEFAULT 10);
  PROCEDURE q4_hour_day (p_user_id NUMBER, p_top NUMBER DEFAULT 10);
  PROCEDURE q5_driver_profile (p_user_id NUMBER, p_top NUMBER DEFAULT 10);
END pkg_analyst;
/

CREATE OR REPLACE PACKAGE BODY pkg_analyst AS

  PROCEDURE header (p_title VARCHAR2, p_cols VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_title);
    DBMS_OUTPUT.PUT_LINE(p_cols);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', LENGTH(p_cols), '-'));
  END header;

  PROCEDURE q1_blackspots (p_user_id NUMBER, p_top NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_REPORTS');
    header('Q1. Areas with the most serious and fatal accidents',
           RPAD('AREA', 24) || LPAD('TOTAL', 7) || LPAD('SER+FAT', 9) || LPAD('FATAL', 7) || LPAD('SF %', 7));
    FOR r IN (SELECT * FROM v_q1_areas ORDER BY serious_fatal DESC FETCH FIRST p_top ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.area_name, 24) || LPAD(r.total_accidents, 7) || LPAD(r.serious_fatal, 9)
                           || LPAD(r.fatal, 7) || LPAD(TO_CHAR(r.serious_fatal_pct, 'FM990.0'), 7));
    END LOOP;
  END q1_blackspots;

  PROCEDURE q2_conditions (p_user_id NUMBER, p_top NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_REPORTS');
    header('Q2. Light conditions and the serious/fatal share (min 30 accidents)',
           RPAD('LIGHT', 26) || LPAD('TOTAL', 7) || LPAD('SER+FAT', 9) || LPAD('SF %', 7));
    FOR r IN (SELECT light_cond, SUM(total_accidents) t, SUM(serious_fatal) sf,
                     ROUND(100 * SUM(serious_fatal) / SUM(total_accidents), 1) pct
              FROM v_q2_conditions GROUP BY light_cond HAVING SUM(total_accidents) >= 30
              ORDER BY pct DESC FETCH FIRST p_top ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.light_cond, 26) || LPAD(r.t, 7) || LPAD(r.sf, 9)
                           || LPAD(TO_CHAR(r.pct, 'FM990.0'), 7));
    END LOOP;
  END q2_conditions;

  PROCEDURE q3_night_vehicles (p_user_id NUMBER, p_top NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_REPORTS');
    header('Q3. Vehicle types in accidents after dark',
           RPAD('VEHICLE TYPE', 24) || LPAD('DARK', 7) || LPAD('DAY', 7) || LPAD('DARK %', 8));
    FOR r IN (SELECT * FROM v_q3_night_vehicles ORDER BY dark_accidents DESC FETCH FIRST p_top ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.vehicle_type, 24) || LPAD(r.dark_accidents, 7) || LPAD(r.daylight_accidents, 7)
                           || LPAD(TO_CHAR(r.dark_pct, 'FM990.0'), 8));
    END LOOP;
  END q3_night_vehicles;

  PROCEDURE q4_hour_day (p_user_id NUMBER, p_top NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_REPORTS');
    header('Q4. Hours and days with the most serious and fatal accidents',
           RPAD('DAY', 12) || LPAD('HOUR', 6) || LPAD('TOTAL', 7) || LPAD('SER+FAT', 9));
    FOR r IN (SELECT * FROM v_q4_hour_day ORDER BY serious_fatal DESC, total_accidents DESC
              FETCH FIRST p_top ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.day_of_week, 12) || LPAD(LPAD(r.hour_of_day, 2, '0') || 'h', 6)
                           || LPAD(r.total_accidents, 7) || LPAD(r.serious_fatal, 9));
    END LOOP;
  END q4_hour_day;

  PROCEDURE q5_driver_profile (p_user_id NUMBER, p_top NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_REPORTS');
    header('Q5. Driver profiles with the highest serious/fatal share (min 50 accidents)',
           RPAD('AGE BAND', 10) || RPAD('EXPERIENCE', 13) || LPAD('TOTAL', 7) || LPAD('SER+FAT', 9) || LPAD('SF %', 7));
    FOR r IN (SELECT age_band, experience, SUM(total_accidents) t, SUM(serious_fatal) sf,
                     ROUND(100 * SUM(serious_fatal) / SUM(total_accidents), 1) pct
              FROM v_q5_driver_profile GROUP BY age_band, experience HAVING SUM(total_accidents) >= 50
              ORDER BY pct DESC FETCH FIRST p_top ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.age_band, 10) || RPAD(r.experience, 13) || LPAD(r.t, 7)
                           || LPAD(r.sf, 9) || LPAD(TO_CHAR(r.pct, 'FM990.0'), 7));
    END LOOP;
  END q5_driver_profile;

END pkg_analyst;
/

SHOW ERRORS PACKAGE BODY pkg_analyst

-- Check: all views
SELECT view_name FROM user_views ORDER BY view_name;