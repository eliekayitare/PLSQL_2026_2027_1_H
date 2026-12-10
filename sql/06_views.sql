-- =====================================================================
-- File 06: read-only views (answers to the 5 questions + Ask-your-system)
-- Run after files 01-05. The AI feature may read ONLY these views.
-- =====================================================================

CREATE OR REPLACE VIEW v_weather_daily AS
SELECT w.location_id, l.location_name, TRUNC(w.obs_time) AS obs_day,
       ROUND(SUM(w.precipitation_mm), 2) AS rain_mm,
       ROUND(AVG(w.temperature_c), 2)    AS avg_temp_c,
       MAX(w.temperature_c)              AS max_temp_c,
       ROUND(AVG(w.humidity_pct), 1)     AS avg_humidity_pct,
       COUNT(*)                          AS hours_count
  FROM weather_hourly w JOIN locations l ON l.location_id = w.location_id
 GROUP BY w.location_id, l.location_name, TRUNC(w.obs_time)
HAVING COUNT(*) >= 20           -- ignore incomplete days
WITH READ ONLY;

-- Q1a: driest hours of the day
CREATE OR REPLACE VIEW v_q1_dry_hours AS
SELECT l.location_name, EXTRACT(HOUR FROM w.obs_time) AS hour_of_day,
       ROUND(AVG(w.precipitation_mm), 3) AS avg_rain_mm,
       ROUND(100 * AVG(CASE WHEN w.precipitation_mm >=
             (SELECT TO_NUMBER(setting_value, '9999999.99') FROM app_settings WHERE setting_key = 'RAIN_LIMIT_MM')
             THEN 1 ELSE 0 END), 1) AS rainy_hours_pct,
       ROUND(AVG(w.temperature_c), 1) AS avg_temp_c
  FROM weather_hourly w JOIN locations l ON l.location_id = w.location_id
 WHERE w.precipitation_mm IS NOT NULL
 GROUP BY l.location_name, EXTRACT(HOUR FROM w.obs_time)
WITH READ ONLY;

-- Q1b: driest months of the year
CREATE OR REPLACE VIEW v_q1_dry_months AS
SELECT location_name, EXTRACT(MONTH FROM obs_day) AS month_num,
       ROUND(AVG(rain_mm), 2) AS avg_daily_rain_mm,
       ROUND(100 * AVG(CASE WHEN rain_mm >= 1 THEN 1 ELSE 0 END), 1) AS rainy_days_pct,
       ROUND(AVG(avg_temp_c), 1) AS avg_temp_c
  FROM v_weather_daily
 GROUP BY location_name, EXTRACT(MONTH FROM obs_day)
WITH READ ONLY;

-- Q2: completion rate by user and habit category
CREATE OR REPLACE VIEW v_q2_completion_by_category AS
SELECT u.user_id, u.full_name, c.category_name,
       COUNT(l.log_id) AS total_logs,
       SUM(CASE WHEN l.status = 'completed' THEN 1 ELSE 0 END) AS completed_logs,
       ROUND(100 * SUM(CASE WHEN l.status = 'completed' THEN 1 ELSE 0 END) / NULLIF(COUNT(l.log_id), 0), 1)
         AS completion_rate_pct
  FROM habits h
  JOIN users u      ON u.user_id = h.user_id
  JOIN categories c ON c.category_id = h.category_id
  JOIN habit_logs l ON l.habit_id = h.habit_id
 GROUP BY u.user_id, u.full_name, c.category_name
WITH READ ONLY;

-- Q3: are outdoor habits missed more often in rainy hours?
CREATE OR REPLACE VIEW v_q3_rain_vs_missed AS
SELECT weather_condition,
       COUNT(*) AS total_logs,
       SUM(missed) AS missed_logs,
       ROUND(100 * SUM(missed) / COUNT(*), 1) AS missed_pct
  FROM (
    SELECT CASE WHEN w.precipitation_mm >=
                 (SELECT TO_NUMBER(setting_value, '9999999.99') FROM app_settings WHERE setting_key = 'RAIN_LIMIT_MM')
                THEN 'Rainy hour' ELSE 'Dry hour' END AS weather_condition,
           CASE WHEN l.status = 'missed' THEN 1 ELSE 0 END AS missed
      FROM habit_logs l
      JOIN habits h          ON h.habit_id = l.habit_id AND h.is_outdoor = 'Y'
      JOIN weather_hourly w  ON w.weather_id = l.weather_id
  )
 GROUP BY weather_condition
WITH READ ONLY;

-- Q4: goals at risk (progress behind the expected pace by more than 10 points)
CREATE OR REPLACE VIEW v_q4_goals_at_risk AS
SELECT goal_id, full_name, title, target_date, days_left, pct_done, expected_pct,
       CASE WHEN pct_done < expected_pct - 10 THEN 'Y' ELSE 'N' END AS at_risk
  FROM (
    SELECT g.goal_id, u.full_name, g.title, g.target_date,
           GREATEST(g.target_date - TRUNC(SYSDATE), 0) AS days_left,
           NVL(p.completion_pct, 0) AS pct_done,
           ROUND(LEAST(100, GREATEST(0,
             100 * (TRUNC(SYSDATE) - g.start_date) / NULLIF(g.target_date - g.start_date, 0))), 1) AS expected_pct
      FROM goals g
      JOIN users u ON u.user_id = g.user_id
      LEFT JOIN (
        SELECT goal_id, completion_pct FROM (
          SELECT goal_id, completion_pct,
                 ROW_NUMBER() OVER (PARTITION BY goal_id ORDER BY update_date DESC, progress_id DESC) AS rn
            FROM goal_progress
        ) WHERE rn = 1
      ) p ON p.goal_id = g.goal_id
     WHERE g.status = 'in-progress'
  )
WITH READ ONLY;

-- Q5: longest streak of completed days per habit
CREATE OR REPLACE VIEW v_q5_streaks AS
SELECT u.full_name, h.title AS habit_title, s.longest_streak
  FROM (
    SELECT habit_id, MAX(streak) AS longest_streak FROM (
      SELECT habit_id, COUNT(*) AS streak FROM (
        SELECT habit_id, TRUNC(log_date) AS d,
               TRUNC(log_date) - ROW_NUMBER() OVER (PARTITION BY habit_id ORDER BY TRUNC(log_date)) AS grp
          FROM habit_logs WHERE status = 'completed'
      ) GROUP BY habit_id, grp
    ) GROUP BY habit_id
  ) s
  JOIN habits h ON h.habit_id = s.habit_id
  JOIN users u  ON u.user_id = h.user_id
WITH READ ONLY;

-- Data quality and prediction views
CREATE OR REPLACE VIEW v_reject_summary AS
SELECT reject_reason, COUNT(*) AS rejected_rows FROM weather_rejects GROUP BY reject_reason
WITH READ ONLY;

CREATE OR REPLACE VIEW v_load_summary AS
SELECT load_id, run_time, location_name, rows_read, rows_loaded, rows_rejected FROM load_report
WITH READ ONLY;

CREATE OR REPLACE VIEW v_forecast_detail AS
SELECT l.location_name, f.forecast_date, f.method, f.predicted_precip, f.actual_precip,
       f.predicted_temp, f.actual_temp
  FROM forecast_results f JOIN locations l ON l.location_id = f.location_id
WITH READ ONLY;

CREATE OR REPLACE VIEW v_forecast_accuracy AS
SELECT location_name, method, COUNT(*) AS days_tested,
       ROUND(AVG(ABS(predicted_precip - actual_precip)), 3) AS mae_rain_mm,
       ROUND(AVG(ABS(predicted_temp - actual_temp)), 3)     AS mae_temp_c
  FROM v_forecast_detail
 WHERE actual_precip IS NOT NULL
 GROUP BY location_name, method
WITH READ ONLY;
