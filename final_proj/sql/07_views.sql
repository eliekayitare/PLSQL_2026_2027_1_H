-- =====================================================================
-- 07_views.sql
-- One view per question from the proposal. Names start with v_ai_
-- because the AI's read-only user may select from these views ONLY.
-- The notebooks draw their charts from these views too.
-- Run after 06_reference_data.sql. Oracle 11g and later.
--
-- Q1 hours/days heaviest      -> v_ai_hourly_profile
-- Q2 holiday effect           -> v_ai_day_type_traffic
-- Q3 rain and snow effect     -> v_ai_weather_effect
-- Q4 jam hours per month      -> v_ai_monthly_traffic
-- Q5 expected traffic         -> v_ai_forecasts
-- Q6 which method is better   -> v_ai_method_errors
-- Also: v_ai_jam_alerts, v_ai_permits, v_ai_load_quality, v_ai_locations
-- =====================================================================


-- ---------------------------------------------------------------------
-- Q1: average traffic by weekday and hour (holidays left out, so they
-- do not pull the normal pattern down).
-- day_number: 1 = Monday ... 7 = Sunday (ISO week, any language).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_hourly_profile AS
SELECT TO_CHAR(t.hour_ts, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH')  AS day_name,
       TRUNC(t.hour_ts) - TRUNC(t.hour_ts, 'IW') + 1           AS day_number,
       TO_NUMBER(TO_CHAR(t.hour_ts, 'HH24'))                    AS hour_of_day,
       ROUND(AVG(t.traffic_volume))                             AS avg_volume,
       COUNT(*)                                                 AS hours_counted
FROM   traffic_hours t
       LEFT JOIN holidays h ON h.holiday_date = TRUNC(t.hour_ts)
WHERE  h.holiday_date IS NULL
GROUP  BY TO_CHAR(t.hour_ts, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH'),
          TRUNC(t.hour_ts) - TRUNC(t.hour_ts, 'IW') + 1,
          TO_NUMBER(TO_CHAR(t.hour_ts, 'HH24'));


-- ---------------------------------------------------------------------
-- Q2: working days vs weekends vs public holidays.
-- Daytime = 07:00 to 18:59.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_day_type_traffic AS
SELECT day_type,
       ROUND(AVG(CASE WHEN hour_of_day BETWEEN 7 AND 18 THEN traffic_volume END)) AS avg_daytime_volume,
       ROUND(AVG(traffic_volume))                                                  AS avg_volume_all_hours,
       COUNT(DISTINCT day_date)                                                    AS days_counted
FROM  (SELECT t.traffic_volume,
              TRUNC(t.hour_ts)                       AS day_date,
              TO_NUMBER(TO_CHAR(t.hour_ts, 'HH24'))  AS hour_of_day,
              CASE
                  WHEN h.holiday_date IS NOT NULL THEN 'PUBLIC HOLIDAY'
                  WHEN TO_CHAR(t.hour_ts, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') IN ('SAT', 'SUN') THEN 'WEEKEND'
                  ELSE 'WORKING DAY'
              END                                    AS day_type
       FROM   traffic_hours t
              LEFT JOIN holidays h ON h.holiday_date = TRUNC(t.hour_ts))
GROUP  BY day_type;


-- ---------------------------------------------------------------------
-- Q3: does weather change traffic? Compared on working-day daytime
-- hours only (07:00-18:59, no weekends or holidays), so the time of
-- day does not hide the weather effect.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_weather_effect AS
WITH working_daytime AS (
    SELECT t.*
    FROM   traffic_hours t
           LEFT JOIN holidays h ON h.holiday_date = TRUNC(t.hour_ts)
    WHERE  h.holiday_date IS NULL
    AND    TO_CHAR(t.hour_ts, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') NOT IN ('SAT', 'SUN')
    AND    TO_NUMBER(TO_CHAR(t.hour_ts, 'HH24')) BETWEEN 7 AND 18
)
SELECT 'RAIN' AS weather_factor,
       CASE WHEN rain_mm = 0 THEN 'NO RAIN'
            WHEN rain_mm <= 2.5 THEN 'LIGHT RAIN (up to 2.5 mm/h)'
            ELSE 'HEAVY RAIN (over 2.5 mm/h)' END                 AS weather_band,
       CASE WHEN rain_mm = 0 THEN 1 WHEN rain_mm <= 2.5 THEN 2 ELSE 3 END AS sort_order,
       ROUND(AVG(traffic_volume))                                 AS avg_volume,
       COUNT(*)                                                   AS hours_counted
FROM   working_daytime
GROUP  BY CASE WHEN rain_mm = 0 THEN 'NO RAIN'
               WHEN rain_mm <= 2.5 THEN 'LIGHT RAIN (up to 2.5 mm/h)'
               ELSE 'HEAVY RAIN (over 2.5 mm/h)' END,
          CASE WHEN rain_mm = 0 THEN 1 WHEN rain_mm <= 2.5 THEN 2 ELSE 3 END
UNION ALL
SELECT 'SNOW',
       CASE WHEN snow_mm = 0 THEN 'NO SNOW' ELSE 'SNOW' END,
       CASE WHEN snow_mm = 0 THEN 4 ELSE 5 END,
       ROUND(AVG(traffic_volume)),
       COUNT(*)
FROM   working_daytime
GROUP  BY CASE WHEN snow_mm = 0 THEN 'NO SNOW' ELSE 'SNOW' END,
          CASE WHEN snow_mm = 0 THEN 4 ELSE 5 END;


-- ---------------------------------------------------------------------
-- Q4: traffic and jam hours per month. A jam hour uses the CURRENT
-- threshold in pkg_rules (through pkg_forecast.traffic_level), so the
-- view follows the rule if the threshold is changed.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_monthly_traffic AS
SELECT TRUNC(hour_ts, 'MM')                                AS month_start,
       TO_CHAR(TRUNC(hour_ts, 'MM'), 'YYYY-MM')            AS month_label,
       COUNT(*)                                            AS hours_recorded,
       ROUND(AVG(traffic_volume))                          AS avg_hourly_volume,
       SUM(CASE WHEN pkg_forecast.traffic_level(traffic_volume) = 'JAM' THEN 1 ELSE 0 END) AS jam_hours,
       ROUND(100 * SUM(CASE WHEN pkg_forecast.traffic_level(traffic_volume) = 'JAM' THEN 1 ELSE 0 END)
             / COUNT(*), 1)                                AS jam_pct
FROM   traffic_hours
GROUP  BY TRUNC(hour_ts, 'MM');


-- ---------------------------------------------------------------------
-- Q5: the forecasts, hour by hour. is_used_method = 'Y' marks the
-- method the system uses (the one with the smaller error).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_forecasts AS
SELECT r.road_name || ' ' || r.direction                            AS road,
       f.forecast_hour,
       TO_CHAR(f.forecast_hour, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH')   AS day_name,
       TO_NUMBER(TO_CHAR(f.forecast_hour, 'HH24'))                   AS hour_of_day,
       f.method,
       f.predicted_volume,
       pkg_forecast.traffic_level(f.predicted_volume)                AS traffic_level,
       CASE WHEN f.method = pkg_forecast.active_method(f.road_id)
            THEN 'Y' ELSE 'N' END                                    AS is_used_method
FROM   traffic_forecasts f
       JOIN roads r ON r.road_id = f.road_id;


-- ---------------------------------------------------------------------
-- Q6: the latest error of each method on the same test weeks.
-- mae = mean absolute error in vehicles/hour (smaller is better).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_method_errors AS
SELECT r.road_name || ' ' || r.direction  AS road,
       e.method,
       e.test_from,
       e.test_to,
       e.test_hours,
       e.mae,
       CASE WHEN e.method = pkg_forecast.active_method(e.road_id) THEN 'Y' ELSE 'N' END AS is_used_method
FROM  (SELECT fe.*,
              ROW_NUMBER() OVER (PARTITION BY road_id, method
                                 ORDER BY evaluated_at DESC, evaluation_id DESC) AS rn
       FROM   forecast_evaluations fe) e
       JOIN roads r ON r.road_id = e.road_id
WHERE  e.rn = 1;


-- ---------------------------------------------------------------------
-- Jam alerts with the forecast they warn about
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_jam_alerts AS
SELECT a.alert_id,
       f.forecast_hour,
       f.predicted_volume,
       a.status,
       a.created_at,
       u.username       AS acknowledged_by,
       a.acknowledged_at,
       a.escalated_at
FROM   jam_alerts a
       JOIN traffic_forecasts f ON f.forecast_id = a.forecast_id
       LEFT JOIN app_users u    ON u.user_id     = a.acknowledged_by;


-- ---------------------------------------------------------------------
-- Road-work permits (no emails or other personal details)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_permits AS
SELECT p.permit_id,
       r.road_name || ' ' || r.direction  AS road,
       l.location_name,
       p.start_ts,
       p.end_ts,
       p.status,
       req.username                       AS requested_by,
       dcd.username                       AS decided_by,
       p.decision_note
FROM   roadwork_permits p
       JOIN locations l       ON l.location_id = p.location_id
       JOIN roads r           ON r.road_id     = l.road_id
       JOIN app_users req     ON req.user_id   = p.requested_by
       LEFT JOIN app_users dcd ON dcd.user_id  = p.decided_by;


-- ---------------------------------------------------------------------
-- Data quality: rows rejected per reason in each load run
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_load_quality AS
SELECT lr.load_run_id,
       lr.started_at,
       lr.rows_read,
       lr.rows_loaded,
       lr.rows_rejected,
       rj.reason_code,
       COUNT(rj.reject_id)  AS rows_with_reason
FROM   load_runs lr
       LEFT JOIN load_rejects rj ON rj.load_run_id = lr.load_run_id
GROUP  BY lr.load_run_id, lr.started_at, lr.rows_read, lr.rows_loaded,
          lr.rows_rejected, rj.reason_code;


-- ---------------------------------------------------------------------
-- Roads and locations the system manages
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_locations AS
SELECT l.location_id,
       r.road_name || ' ' || r.direction  AS road,
       r.city,
       l.location_name
FROM   locations l
       JOIN roads r ON r.road_id = l.road_id;
