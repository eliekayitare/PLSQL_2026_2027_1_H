-- =====================================================================
-- File 09: SIMULATED demo users, habits and logs  (run after 01-06 and after weather is loaded)
--
-- !! These records are GENERATED, not real. Say so in your README and report. !!
-- The weather is the real public dataset; this file only creates enough habit
-- records to test the views and analytics.
--
-- v_rain_extra controls the simulation:
--   0    = missing a habit does NOT depend on rain  (neutral, recommended default)
--   0.20 = outdoor habits are 20 points more likely to be missed in a rainy hour
-- Any rain/miss relationship you see in Question 3 comes from this setting,
-- so describe it as a test of the pipeline, not as a real-world discovery.
--
-- Demo users have e-mail ending @demo.local, so they can be removed (see bottom).
-- =====================================================================
SET SERVEROUTPUT ON

DECLARE
  v_base       NUMBER := 0.25;     -- base chance of a missed habit
  v_rain_extra NUMBER := 0;        -- extra chance in a rainy hour (outdoor habits only)
  v_days       NUMBER := 120;      -- days of logs per habit
  v_end        DATE;
  v_start      DATE;
  v_lim        NUMBER := fn_setting_num('RAIN_LIMIT_MM', 0.5);
BEGIN
  SELECT TRUNC(MAX(obs_time)) INTO v_end FROM weather_hourly;
  IF v_end IS NULL THEN
    RAISE_APPLICATION_ERROR(-20501, 'Load the weather data first (file 03).');
  END IF;
  v_start := v_end - v_days + 1;

  -- the generator inserts directly, so switch the rule/audit triggers off while it runs
  FOR t IN (SELECT trigger_name FROM user_triggers
             WHERE trigger_name IN ('TRG_HABITS_GUARD','TRG_ALARMS_GUARD','TRG_LOGS_GUARD',
                                    'TRG_AUDIT_HABITS','TRG_AUDIT_ALARMS','TRG_AUDIT_LOGS',
                                    'TRG_AUDIT_USERS','TRG_ALARM_WEATHER_WARNING','TRG_LOGS_MISSED_STREAK')) LOOP
    EXECUTE IMMEDIATE 'ALTER TRIGGER ' || t.trigger_name || ' DISABLE';
  END LOOP;

  -- 30 demo users (role USER)
  INSERT INTO users (role_id, username, full_name, email, password_hash)
  SELECT (SELECT role_id FROM roles WHERE role_name = 'USER'),
         'demo' || LPAD(n, 2, '0'), 'Demo User ' || n, 'demo' || LPAD(n, 2, '0') || '@demo.local',
         RAWTOHEX(STANDARD_HASH('demo' || LPAD(n, 2, '0') || 'Demo#12345', 'SHA256'))
    FROM (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= 30) s
   WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'demo' || LPAD(s.n, 2, '0'));

  -- 4 habits per demo user: 2 outdoor (spread over the 3 towns) and 2 indoor
  INSERT INTO habits (user_id, category_id, location_id, title, frequency, is_outdoor, start_date, status)
  SELECT u.user_id,
         (SELECT category_id FROM categories WHERE category_name = t.cat),
         CASE WHEN t.outdoor = 'Y'
              THEN (SELECT location_id FROM locations
                     WHERE location_name = CASE MOD(u.user_id, 3) WHEN 0 THEN 'Kigali' WHEN 1 THEN 'Huye' ELSE 'Musanze' END)
         END,
         t.title, 'daily', t.outdoor, v_start, 'active'
    FROM users u
    CROSS JOIN (SELECT 'Morning Run' title, 'Fitness' cat, 'Y' outdoor FROM dual UNION ALL
                SELECT 'Evening Walk', 'Wellbeing', 'Y' FROM dual UNION ALL
                SELECT 'Reading', 'Study', 'N' FROM dual UNION ALL
                SELECT 'Coding Practice', 'Work', 'N' FROM dual) t
   WHERE u.email LIKE '%@demo.local'
     AND NOT EXISTS (SELECT 1 FROM habits h WHERE h.user_id = u.user_id AND h.title = t.title);

  -- one active alarm per demo habit
  INSERT INTO alarms (habit_id, alarm_hour, alarm_minute)
  SELECT h.habit_id,
         CASE h.title WHEN 'Morning Run' THEN 6 WHEN 'Evening Walk' THEN 17
                      WHEN 'Reading' THEN 20 ELSE 19 END, 0
    FROM habits h JOIN users u ON u.user_id = h.user_id
   WHERE u.email LIKE '%@demo.local'
     AND NOT EXISTS (SELECT 1 FROM alarms a WHERE a.habit_id = h.habit_id AND a.is_active = 'Y');

  -- daily logs; outdoor habits are linked to the real weather at the alarm hour
  INSERT INTO habit_logs (habit_id, log_date, status, note, weather_id)
  SELECT h.habit_id, d.log_date,
         CASE WHEN DBMS_RANDOM.VALUE < v_base + CASE WHEN w.precipitation_mm >= v_lim THEN v_rain_extra ELSE 0 END
              THEN 'missed' ELSE 'completed' END,
         'simulated', w.weather_id
    FROM habits h
    JOIN users u  ON u.user_id = h.user_id AND u.email LIKE '%@demo.local'
    JOIN alarms a ON a.habit_id = h.habit_id AND a.is_active = 'Y'
    CROSS JOIN (SELECT v_start + LEVEL - 1 AS log_date FROM dual CONNECT BY LEVEL <= v_days) d
    LEFT JOIN weather_hourly w ON h.is_outdoor = 'Y' AND w.location_id = h.location_id
                              AND w.obs_time = CAST(d.log_date + a.alarm_hour / 24 AS TIMESTAMP)
   WHERE NOT EXISTS (SELECT 1 FROM habit_logs x WHERE x.habit_id = h.habit_id AND x.log_date = d.log_date);

  -- a few goals with progress, so Question 4 has data
  INSERT INTO goals (user_id, title, start_date, target_date)
  SELECT u.user_id, 'Demo goal ' || u.username, v_end - 60, v_end + 30
    FROM users u WHERE u.email LIKE '%@demo.local'
     AND NOT EXISTS (SELECT 1 FROM goals g WHERE g.user_id = u.user_id);

  INSERT INTO goal_progress (goal_id, update_date, completion_pct, progress_note, updated_by)
  SELECT g.goal_id, v_end, ROUND(DBMS_RANDOM.VALUE(10, 95)), 'simulated', g.user_id
    FROM goals g JOIN users u ON u.user_id = g.user_id AND u.email LIKE '%@demo.local'
   WHERE NOT EXISTS (SELECT 1 FROM goal_progress p WHERE p.goal_id = g.goal_id);

  COMMIT;

  FOR t IN (SELECT trigger_name FROM user_triggers
             WHERE trigger_name IN ('TRG_HABITS_GUARD','TRG_ALARMS_GUARD','TRG_LOGS_GUARD',
                                    'TRG_AUDIT_HABITS','TRG_AUDIT_ALARMS','TRG_AUDIT_LOGS',
                                    'TRG_AUDIT_USERS','TRG_ALARM_WEATHER_WARNING','TRG_LOGS_MISSED_STREAK')) LOOP
    EXECUTE IMMEDIATE 'ALTER TRIGGER ' || t.trigger_name || ' ENABLE';
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Demo data created. Triggers are enabled again.');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    FOR t IN (SELECT trigger_name FROM user_triggers WHERE status = 'DISABLED') LOOP
      EXECUTE IMMEDIATE 'ALTER TRIGGER ' || t.trigger_name || ' ENABLE';
    END LOOP;
    RAISE;
END;
/

-- Checks:
--   SELECT COUNT(*) FROM users WHERE email LIKE '%@demo.local';
--   SELECT COUNT(*) FROM habit_logs;
--   SELECT * FROM v_q3_rain_vs_missed;

-- Remove all demo data (run only if you want to start again):
--   DELETE FROM goal_progress WHERE goal_id IN (SELECT goal_id FROM goals WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local'));
--   DELETE FROM goals        WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local');
--   DELETE FROM habit_logs   WHERE habit_id IN (SELECT habit_id FROM habits WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local'));
--   DELETE FROM alarms       WHERE habit_id IN (SELECT habit_id FROM habits WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local'));
--   DELETE FROM notifications WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local');
--   DELETE FROM habits       WHERE user_id IN (SELECT user_id FROM users WHERE email LIKE '%@demo.local');
--   DELETE FROM users        WHERE email LIKE '%@demo.local';
--   COMMIT;
