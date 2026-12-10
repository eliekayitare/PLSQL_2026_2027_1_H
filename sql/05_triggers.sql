-- =====================================================================
-- File 05: helper routines and triggers   (run after files 01-04)
-- Triggers fire even when someone changes data directly in SQL Developer,
-- so the important rules hold outside the package too.
--
--  trg_habits_guard       rule 1 + 8  inactive owner / holiday blocked
--  trg_alarms_guard       rule 8      holiday blocked
--  trg_goals_guard        rule 8      holiday blocked
--  trg_logs_guard         rule 2 + 8  no future date, holiday blocked,
--                                     fills weather_id automatically
--  trg_alarm_weather_warning  rule 7  outdoor alarm in a rainy/hot hour
--  trg_logs_missed_streak     alert after N missed logs in a row
--  trg_progress_achieved      goal becomes 'achieved' at 100%
--  trg_audit_*            rule 8      history of every change
-- =====================================================================

---------------------------------------------------------------- helpers
CREATE OR REPLACE FUNCTION fn_setting_num (p_key IN VARCHAR2, p_default IN NUMBER) RETURN NUMBER IS
  v_val app_settings.setting_value%TYPE;
BEGIN
  SELECT setting_value INTO v_val FROM app_settings WHERE setting_key = p_key;
  RETURN TO_NUMBER(v_val, '9999999.99');
EXCEPTION
  WHEN NO_DATA_FOUND OR VALUE_ERROR THEN RETURN p_default;
END fn_setting_num;
/

-- NULL = changes are allowed today; otherwise the reason they are blocked
CREATE OR REPLACE FUNCTION fn_blocked_reason RETURN VARCHAR2 IS
  v_flag app_settings.setting_value%TYPE;
  v_desc public_holidays.description%TYPE;
BEGIN
  BEGIN
    SELECT setting_value INTO v_flag FROM app_settings WHERE setting_key = 'BLOCK_HOLIDAY_DML';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END;
  IF v_flag <> 'Y' THEN
    RETURN NULL;
  END IF;
  SELECT MAX(description) INTO v_desc FROM public_holidays WHERE holiday_date = TRUNC(SYSDATE);
  IF v_desc IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN 'public holiday (' || v_desc || ')';
END fn_blocked_reason;
/

-- History writer used by all audit triggers
CREATE OR REPLACE PROCEDURE audit_write (p_table IN VARCHAR2, p_op IN VARCHAR2, p_id IN VARCHAR2,
                                         p_old IN VARCHAR2, p_new IN VARCHAR2) IS
BEGIN
  INSERT INTO audit_log (table_name, operation, record_id, old_values, new_values, app_user)
  VALUES (p_table, p_op, p_id, SUBSTR(p_old, 1, 1000), SUBSTR(p_new, 1, 1000),
          habit_alarm_pkg.current_username);
END audit_write;
/

-- A blocked attempt must still be recorded even though the statement is rolled back
CREATE OR REPLACE PROCEDURE audit_blocked (p_table IN VARCHAR2, p_reason IN VARCHAR2) IS
  PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
  INSERT INTO audit_log (table_name, operation, record_id, new_values, app_user)
  VALUES (p_table, 'BLOCKED', NULL, SUBSTR('Blocked: ' || p_reason, 1, 1000),
          habit_alarm_pkg.current_username);
  COMMIT;
END audit_blocked;
/

CREATE OR REPLACE PROCEDURE check_not_blocked (p_table IN VARCHAR2) IS
  v_reason VARCHAR2(200) := fn_blocked_reason;
BEGIN
  IF v_reason IS NOT NULL THEN
    audit_blocked(p_table, v_reason);
    RAISE_APPLICATION_ERROR(-20301, 'Changes are blocked today: ' || v_reason || '.');
  END IF;
END check_not_blocked;
/

-- % of hours at this hour of the day with rain >= limit (NULL if no weather data)
CREATE OR REPLACE FUNCTION fn_rain_share (p_location IN NUMBER, p_hour IN NUMBER) RETURN NUMBER IS
  v_lim NUMBER := fn_setting_num('RAIN_LIMIT_MM', 0.5);
  v_pct NUMBER;
BEGIN
  SELECT ROUND(100 * AVG(CASE WHEN precipitation_mm >= v_lim THEN 1 ELSE 0 END), 1)
    INTO v_pct
    FROM weather_hourly
   WHERE location_id = p_location
     AND EXTRACT(HOUR FROM obs_time) = p_hour
     AND precipitation_mm IS NOT NULL;
  RETURN v_pct;
END fn_rain_share;
/

CREATE OR REPLACE FUNCTION fn_avg_temp (p_location IN NUMBER, p_hour IN NUMBER) RETURN NUMBER IS
  v_t NUMBER;
BEGIN
  SELECT ROUND(AVG(temperature_c), 1) INTO v_t
    FROM weather_hourly
   WHERE location_id = p_location AND EXTRACT(HOUR FROM obs_time) = p_hour
     AND temperature_c IS NOT NULL;
  RETURN v_t;
END fn_avg_temp;
/

-- the least rainy hour between 05:00 and 20:00 (NULL if no data)
CREATE OR REPLACE FUNCTION fn_driest_hour (p_location IN NUMBER) RETURN NUMBER IS
  v_lim  NUMBER := fn_setting_num('RAIN_LIMIT_MM', 0.5);
  v_hour NUMBER;
BEGIN
  SELECT hr INTO v_hour FROM (
    SELECT EXTRACT(HOUR FROM obs_time) AS hr,
           AVG(CASE WHEN precipitation_mm >= v_lim THEN 1 ELSE 0 END) AS p
      FROM weather_hourly
     WHERE location_id = p_location AND precipitation_mm IS NOT NULL
       AND EXTRACT(HOUR FROM obs_time) BETWEEN 5 AND 20
     GROUP BY EXTRACT(HOUR FROM obs_time)
     ORDER BY p, hr
  ) FETCH FIRST 1 ROW ONLY;
  RETURN v_hour;
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN NULL;
END fn_driest_hour;
/

---------------------------------------------------------------- guards (rules 1, 2, 8)
CREATE OR REPLACE TRIGGER trg_habits_guard
BEFORE INSERT OR UPDATE OR DELETE ON habits
FOR EACH ROW
DECLARE
  v_active users.is_active%TYPE;
BEGIN
  check_not_blocked('HABITS');
  -- rule 1: the owner's account must be active
  SELECT is_active INTO v_active FROM users WHERE user_id = COALESCE(:NEW.user_id, :OLD.user_id);
  IF v_active <> 'Y' THEN
    RAISE_APPLICATION_ERROR(-20202, 'The owner of this habit is inactive. No action is allowed.');
  END IF;
END trg_habits_guard;
/

CREATE OR REPLACE TRIGGER trg_alarms_guard
BEFORE INSERT OR UPDATE OR DELETE ON alarms
FOR EACH ROW
BEGIN
  check_not_blocked('ALARMS');
END trg_alarms_guard;
/

CREATE OR REPLACE TRIGGER trg_goals_guard
BEFORE INSERT OR UPDATE OR DELETE ON goals
FOR EACH ROW
BEGIN
  check_not_blocked('GOALS');
END trg_goals_guard;
/

-- no future log dates; holiday block; automatic weather link for outdoor habits
CREATE OR REPLACE TRIGGER trg_logs_guard
BEFORE INSERT OR UPDATE ON habit_logs
FOR EACH ROW
DECLARE
  v_weather weather_hourly.weather_id%TYPE;
BEGIN
  check_not_blocked('HABIT_LOGS');
  IF :NEW.log_date > TRUNC(SYSDATE) + 1 - 1/86400 THEN
    RAISE_APPLICATION_ERROR(-20207, 'You cannot log a habit for a future date.');
  END IF;

  IF INSERTING AND :NEW.weather_id IS NULL THEN
    BEGIN
      SELECT w.weather_id INTO v_weather
        FROM habits h
        JOIN alarms a ON a.habit_id = h.habit_id AND a.is_active = 'Y'
        JOIN weather_hourly w ON w.location_id = h.location_id
                             AND w.obs_time = CAST(TRUNC(:NEW.log_date) + a.alarm_hour / 24 AS TIMESTAMP)
       WHERE h.habit_id = :NEW.habit_id AND h.is_outdoor = 'Y';
      :NEW.weather_id := v_weather;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;   -- indoor habit, no alarm or no weather for that hour
    END;
  END IF;
END trg_logs_guard;
/

---------------------------------------------------------------- rule 7: weather warning on alarms
CREATE OR REPLACE TRIGGER trg_alarm_weather_warning
AFTER INSERT OR UPDATE OF alarm_hour, is_active ON alarms
FOR EACH ROW
WHEN (NEW.is_active = 'Y')
DECLARE
  v_outdoor habits.is_outdoor%TYPE;
  v_loc     habits.location_id%TYPE;
  v_user    habits.user_id%TYPE;
  v_title   habits.title%TYPE;
  v_share   NUMBER;
  v_temp    NUMBER;
  v_better  NUMBER;
  v_msg     VARCHAR2(400);
BEGIN
  SELECT is_outdoor, location_id, user_id, title
    INTO v_outdoor, v_loc, v_user, v_title
    FROM habits WHERE habit_id = :NEW.habit_id;

  IF v_outdoor <> 'Y' OR v_loc IS NULL THEN
    RETURN;
  END IF;

  v_share := fn_rain_share(v_loc, :NEW.alarm_hour);
  v_temp  := fn_avg_temp(v_loc, :NEW.alarm_hour);
  IF v_share IS NULL THEN
    RETURN;                           -- no weather data loaded yet
  END IF;

  IF v_share > fn_setting_num('RAIN_WARN_PCT', 25) THEN
    v_better := fn_driest_hour(v_loc);
    v_msg := 'Rain is common at ' || TO_CHAR(:NEW.alarm_hour, 'FM00') || ':00 (' || v_share ||
             '% of days). Outdoor habit "' || v_title || '"' ||
             CASE WHEN v_better IS NOT NULL
                  THEN ' - a drier time is about ' || TO_CHAR(v_better, 'FM00') || ':00.' ELSE '.' END;
    INSERT INTO notifications (user_id, habit_id, notif_type, message)
    VALUES (v_user, :NEW.habit_id, 'WEATHER_WARNING', v_msg);
    DBMS_OUTPUT.PUT_LINE('WEATHER WARNING: ' || v_msg);
  ELSIF v_temp IS NOT NULL AND v_temp > fn_setting_num('HEAT_LIMIT_C', 30) THEN
    v_msg := 'It is usually hot at ' || TO_CHAR(:NEW.alarm_hour, 'FM00') || ':00 (' || v_temp ||
             ' C). Outdoor habit "' || v_title || '" may be better earlier or later.';
    INSERT INTO notifications (user_id, habit_id, notif_type, message)
    VALUES (v_user, :NEW.habit_id, 'WEATHER_WARNING', v_msg);
    DBMS_OUTPUT.PUT_LINE('WEATHER WARNING: ' || v_msg);
  END IF;
END trg_alarm_weather_warning;
/

---------------------------------------------------------------- missed streak alert
-- Compound trigger: collects the habits in the row events and checks them after the
-- statement, which avoids the "mutating table" error on habit_logs.
CREATE OR REPLACE TRIGGER trg_logs_missed_streak
FOR INSERT ON habit_logs
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.status = 'missed' THEN
      g_ids(g_ids.COUNT + 1) := :NEW.habit_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_n     NUMBER := fn_setting_num('MISSED_STREAK_DAYS', 3);
    v_miss  NUMBER;
    v_user  habits.user_id%TYPE;
    v_title habits.title%TYPE;
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP
      SELECT COUNT(*) INTO v_miss FROM (
        SELECT status FROM habit_logs
         WHERE habit_id = g_ids(i)
         ORDER BY log_date DESC
         FETCH FIRST v_n ROWS ONLY
      ) WHERE status = 'missed';

      IF v_miss = v_n THEN
        SELECT user_id, title INTO v_user, v_title FROM habits WHERE habit_id = g_ids(i);
        INSERT INTO notifications (user_id, habit_id, notif_type, message)
        VALUES (v_user, g_ids(i), 'MISSED_STREAK',
                'You missed "' || v_title || '" ' || v_n ||
                ' times in a row. Would a different time or an easier target help?');
        DBMS_OUTPUT.PUT_LINE('ALERT: "' || v_title || '" missed ' || v_n || ' times in a row.');
      END IF;
    END LOOP;
  END AFTER STATEMENT;
END trg_logs_missed_streak;
/

---------------------------------------------------------------- goal achieved
CREATE OR REPLACE TRIGGER trg_progress_achieved
AFTER INSERT ON goal_progress
FOR EACH ROW
WHEN (NEW.completion_pct = 100)
DECLARE
  v_user  goals.user_id%TYPE;
  v_title goals.title%TYPE;
BEGIN
  UPDATE goals SET status = 'achieved'
   WHERE goal_id = :NEW.goal_id AND status <> 'achieved'
  RETURNING user_id, title INTO v_user, v_title;

  IF SQL%ROWCOUNT > 0 THEN
    INSERT INTO notifications (user_id, goal_id, notif_type, message)
    VALUES (v_user, :NEW.goal_id, 'GOAL_ACHIEVED', 'Congratulations! You achieved your goal "' || v_title || '".');
    DBMS_OUTPUT.PUT_LINE('GOAL ACHIEVED: ' || v_title);
  END IF;
END trg_progress_achieved;
/

---------------------------------------------------------------- history (audit) triggers
CREATE OR REPLACE TRIGGER trg_audit_habits
AFTER INSERT OR UPDATE OR DELETE ON habits
FOR EACH ROW
BEGIN
  audit_write('HABITS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.habit_id, :OLD.habit_id)),
    CASE WHEN NOT INSERTING THEN 'title=' || :OLD.title || '; status=' || :OLD.status ||
                                 '; outdoor=' || :OLD.is_outdoor END,
    CASE WHEN NOT DELETING  THEN 'title=' || :NEW.title || '; status=' || :NEW.status ||
                                 '; outdoor=' || :NEW.is_outdoor END);
END trg_audit_habits;
/

CREATE OR REPLACE TRIGGER trg_audit_goals
AFTER INSERT OR UPDATE OR DELETE ON goals
FOR EACH ROW
BEGIN
  audit_write('GOALS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.goal_id, :OLD.goal_id)),
    CASE WHEN NOT INSERTING THEN 'title=' || :OLD.title || '; status=' || :OLD.status ||
                                 '; target=' || TO_CHAR(:OLD.target_date, 'YYYY-MM-DD') END,
    CASE WHEN NOT DELETING  THEN 'title=' || :NEW.title || '; status=' || :NEW.status ||
                                 '; target=' || TO_CHAR(:NEW.target_date, 'YYYY-MM-DD') END);
END trg_audit_goals;
/

CREATE OR REPLACE TRIGGER trg_audit_alarms
AFTER INSERT OR UPDATE OR DELETE ON alarms
FOR EACH ROW
BEGIN
  audit_write('ALARMS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.alarm_id, :OLD.alarm_id)),
    CASE WHEN NOT INSERTING THEN 'habit=' || :OLD.habit_id || '; time=' || :OLD.alarm_hour || ':' ||
                                 :OLD.alarm_minute || '; active=' || :OLD.is_active END,
    CASE WHEN NOT DELETING  THEN 'habit=' || :NEW.habit_id || '; time=' || :NEW.alarm_hour || ':' ||
                                 :NEW.alarm_minute || '; active=' || :NEW.is_active END);
END trg_audit_alarms;
/

CREATE OR REPLACE TRIGGER trg_audit_logs
AFTER INSERT OR UPDATE OR DELETE ON habit_logs
FOR EACH ROW
BEGIN
  audit_write('HABIT_LOGS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.log_id, :OLD.log_id)),
    CASE WHEN NOT INSERTING THEN 'habit=' || :OLD.habit_id || '; date=' ||
                                 TO_CHAR(:OLD.log_date, 'YYYY-MM-DD') || '; status=' || :OLD.status END,
    CASE WHEN NOT DELETING  THEN 'habit=' || :NEW.habit_id || '; date=' ||
                                 TO_CHAR(:NEW.log_date, 'YYYY-MM-DD') || '; status=' || :NEW.status END);
END trg_audit_logs;
/

CREATE OR REPLACE TRIGGER trg_audit_progress
AFTER INSERT OR UPDATE OR DELETE ON goal_progress
FOR EACH ROW
BEGIN
  audit_write('GOAL_PROGRESS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.progress_id, :OLD.progress_id)),
    CASE WHEN NOT INSERTING THEN 'goal=' || :OLD.goal_id || '; pct=' || :OLD.completion_pct END,
    CASE WHEN NOT DELETING  THEN 'goal=' || :NEW.goal_id || '; pct=' || :NEW.completion_pct END);
END trg_audit_progress;
/

-- users: never write the password hash into the history
CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON users
FOR EACH ROW
BEGIN
  audit_write('USERS',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    TO_CHAR(COALESCE(:NEW.user_id, :OLD.user_id)),
    CASE WHEN NOT INSERTING THEN 'username=' || :OLD.username || '; role=' || :OLD.role_id ||
                                 '; active=' || :OLD.is_active END,
    CASE WHEN NOT DELETING  THEN 'username=' || :NEW.username || '; role=' || :NEW.role_id ||
                                 '; active=' || :NEW.is_active END);
END trg_audit_users;
/

-- Check that everything compiled:  SELECT object_name, status FROM user_objects WHERE status <> 'VALID';
