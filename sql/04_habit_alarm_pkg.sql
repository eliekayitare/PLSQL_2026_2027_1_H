-- =====================================================================
-- File 04: business-rule package  (Option B: PL/SQL interface, DBMS_OUTPUT)
-- Run after files 01-03.  In SQL Developer run:  SET SERVEROUTPUT ON
--
-- Every user action is ONE procedure. Each procedure first checks:
--   1. someone is logged in            (error -20201)
--   2. the account is active           (error -20202)   rule 1
--   3. the role may do this action     (error -20203)   rule 6
-- Then it enforces the business rules and prints clear results.
--
-- Rules covered here: 1 inactive blocked, 2 one log/day + no future date,
-- 3 alarm only for active habit / one active alarm, 4 max active habits,
-- 5 progress cannot decrease (USER), 6 coach sees assigned users only and
-- only ADMIN changes roles.  Rules 7 and 8 and the audit history come
-- with the triggers (next file).
-- =====================================================================

CREATE OR REPLACE PACKAGE habit_alarm_pkg AS
  -- custom exceptions (callers can catch them by name)
  e_not_logged_in  EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_logged_in,  -20201);
  e_inactive_user  EXCEPTION; PRAGMA EXCEPTION_INIT(e_inactive_user,  -20202);
  e_not_authorised EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_authorised, -20203);
  e_invalid_login  EXCEPTION; PRAGMA EXCEPTION_INIT(e_invalid_login,  -20204);
  e_habit_limit    EXCEPTION; PRAGMA EXCEPTION_INIT(e_habit_limit,    -20205);
  e_duplicate_log  EXCEPTION; PRAGMA EXCEPTION_INIT(e_duplicate_log,  -20206);
  e_future_date    EXCEPTION; PRAGMA EXCEPTION_INIT(e_future_date,    -20207);
  e_alarm_rule     EXCEPTION; PRAGMA EXCEPTION_INIT(e_alarm_rule,     -20208);
  e_not_found      EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_found,      -20209);
  e_progress_down  EXCEPTION; PRAGMA EXCEPTION_INIT(e_progress_down,  -20210);
  e_duplicate_user EXCEPTION; PRAGMA EXCEPTION_INIT(e_duplicate_user, -20211);
  e_invalid_input  EXCEPTION; PRAGMA EXCEPTION_INIT(e_invalid_input,  -20212);
  e_self_action    EXCEPTION; PRAGMA EXCEPTION_INIT(e_self_action,    -20216);

  -- session
  PROCEDURE login  (p_username IN VARCHAR2, p_password IN VARCHAR2);
  PROCEDURE logout;
  FUNCTION  current_username RETURN VARCHAR2;

  -- ADMIN actions
  PROCEDURE create_user    (p_username IN VARCHAR2, p_full_name IN VARCHAR2, p_email IN VARCHAR2,
                            p_password IN VARCHAR2, p_role_name IN VARCHAR2);
  PROCEDURE set_user_active(p_user_id IN NUMBER, p_active IN VARCHAR2);
  PROCEDURE set_user_role  (p_user_id IN NUMBER, p_role_name IN VARCHAR2);
  PROCEDURE assign_coach   (p_coach_id IN NUMBER, p_user_id IN NUMBER);
  PROCEDURE show_load_report;

  -- USER actions
  PROCEDURE add_habit (p_title IN VARCHAR2, p_category IN VARCHAR2,
                       p_frequency IN VARCHAR2 DEFAULT 'daily',
                       p_is_outdoor IN VARCHAR2 DEFAULT 'N',
                       p_location IN VARCHAR2 DEFAULT NULL,
                       p_description IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_alarm (p_habit_id IN NUMBER, p_hour IN NUMBER, p_minute IN NUMBER DEFAULT 0,
                       p_days_mask IN VARCHAR2 DEFAULT '1111111');
  PROCEDURE log_habit (p_habit_id IN NUMBER, p_status IN VARCHAR2,
                       p_note IN VARCHAR2 DEFAULT NULL, p_date IN DATE DEFAULT TRUNC(SYSDATE));
  PROCEDURE add_goal  (p_title IN VARCHAR2, p_target_date IN DATE, p_description IN VARCHAR2 DEFAULT NULL);

  -- USER / COACH / ADMIN
  PROCEDURE update_progress   (p_goal_id IN NUMBER, p_pct IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE show_my_habits;
  PROCEDURE show_user_progress(p_user_id IN NUMBER DEFAULT NULL);
  PROCEDURE show_notifications;
END habit_alarm_pkg;
/

CREATE OR REPLACE PACKAGE BODY habit_alarm_pkg AS

  g_user_id  NUMBER;
  g_username VARCHAR2(50);
  g_role     VARCHAR2(20);

  ---------------------------------------------------------------- helpers
  FUNCTION hash_pw (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN RAWTOHEX(STANDARD_HASH(LOWER(p_username) || p_password, 'SHA256'));
  END hash_pw;

  FUNCTION get_setting (p_key IN VARCHAR2) RETURN NUMBER IS
    v_val app_settings.setting_value%TYPE;
  BEGIN
    SELECT setting_value INTO v_val FROM app_settings WHERE setting_key = p_key;
    RETURN TO_NUMBER(v_val);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20209, 'Missing setting: ' || p_key);
  END get_setting;

  -- logged in? active? role allowed?  (checked against the database every time)
  PROCEDURE check_session (p_roles IN VARCHAR2) IS
    v_active users.is_active%TYPE;
    v_role   roles.role_name%TYPE;
  BEGIN
    IF g_user_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20201, 'Please log in first.');
    END IF;
    BEGIN
      SELECT u.is_active, r.role_name INTO v_active, v_role
        FROM users u JOIN roles r ON r.role_id = u.role_id
       WHERE u.user_id = g_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        g_user_id := NULL;
        RAISE_APPLICATION_ERROR(-20201, 'Your session is no longer valid. Please log in again.');
    END;
    IF v_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20202, 'Your account is inactive. No action is allowed.');
    END IF;
    g_role := v_role;
    IF p_roles IS NOT NULL AND INSTR(',' || p_roles || ',', ',' || v_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20203, 'Your role (' || v_role || ') is not allowed to do this. Needed: ' || p_roles);
    END IF;
  END check_session;

  -- may the current person see/handle this user's data?
  PROCEDURE check_access_to_user (p_owner_id IN NUMBER) IS
    v_n NUMBER;
  BEGIN
    IF g_role = 'ADMIN' THEN
      RETURN;
    ELSIF g_role = 'USER' THEN
      IF p_owner_id <> g_user_id THEN
        RAISE_APPLICATION_ERROR(-20203, 'You can only access your own data.');
      END IF;
    ELSIF g_role = 'COACH' THEN
      SELECT COUNT(*) INTO v_n FROM coach_assignments
       WHERE coach_id = g_user_id AND user_id = p_owner_id;
      IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20203, 'This user is not assigned to you.');
      END IF;
    END IF;
  END check_access_to_user;

  ---------------------------------------------------------------- session
  PROCEDURE login (p_username IN VARCHAR2, p_password IN VARCHAR2) IS
    v_id     users.user_id%TYPE;
    v_hash   users.password_hash%TYPE;
    v_active users.is_active%TYPE;
    v_role   roles.role_name%TYPE;
  BEGIN
    BEGIN
      SELECT u.user_id, u.password_hash, u.is_active, r.role_name
        INTO v_id, v_hash, v_active, v_role
        FROM users u JOIN roles r ON r.role_id = u.role_id
       WHERE LOWER(u.username) = LOWER(p_username);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20204, 'Invalid username or password.');
    END;
    IF v_hash <> hash_pw(p_username, p_password) THEN
      RAISE_APPLICATION_ERROR(-20204, 'Invalid username or password.');
    END IF;
    IF v_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20202, 'Your account is inactive. No action is allowed.');
    END IF;
    g_user_id := v_id;  g_username := LOWER(p_username);  g_role := v_role;
    DBMS_OUTPUT.PUT_LINE('Welcome ' || g_username || ' (' || g_role || ').');
  END login;

  PROCEDURE logout IS
  BEGIN
    g_user_id := NULL;  g_username := NULL;  g_role := NULL;
    DBMS_OUTPUT.PUT_LINE('Logged out.');
  END logout;

  FUNCTION current_username RETURN VARCHAR2 IS
  BEGIN
    RETURN g_username;
  END current_username;

  ---------------------------------------------------------------- ADMIN
  PROCEDURE create_user (p_username IN VARCHAR2, p_full_name IN VARCHAR2, p_email IN VARCHAR2,
                         p_password IN VARCHAR2, p_role_name IN VARCHAR2) IS
    v_role_id roles.role_id%TYPE;
    v_id      users.user_id%TYPE;
  BEGIN
    check_session('ADMIN');
    IF p_username IS NULL OR p_full_name IS NULL OR p_email IS NULL
       OR p_password IS NULL OR LENGTH(p_password) < 8 THEN
      RAISE_APPLICATION_ERROR(-20212, 'All fields are required and the password needs at least 8 characters.');
    END IF;
    BEGIN
      SELECT role_id INTO v_role_id FROM roles WHERE role_name = UPPER(p_role_name);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Unknown role: ' || p_role_name);
    END;
    INSERT INTO users (role_id, username, full_name, email, password_hash)
    VALUES (v_role_id, LOWER(p_username), p_full_name, LOWER(p_email), hash_pw(p_username, p_password))
    RETURNING user_id INTO v_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User created: id ' || v_id || ', ' || LOWER(p_username) || ' (' || UPPER(p_role_name) || ').');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20211, 'That username or email already exists.');
  END create_user;

  PROCEDURE set_user_active (p_user_id IN NUMBER, p_active IN VARCHAR2) IS
  BEGIN
    check_session('ADMIN');
    IF UPPER(p_active) NOT IN ('Y','N') THEN
      RAISE_APPLICATION_ERROR(-20212, 'Active flag must be Y or N.');
    END IF;
    IF p_user_id = g_user_id AND UPPER(p_active) = 'N' THEN
      RAISE_APPLICATION_ERROR(-20216, 'You cannot deactivate your own account.');
    END IF;
    UPDATE users SET is_active = UPPER(p_active) WHERE user_id = p_user_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20209, 'User ' || p_user_id || ' not found.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_user_id || ' active = ' || UPPER(p_active) || '.');
  END set_user_active;

  PROCEDURE set_user_role (p_user_id IN NUMBER, p_role_name IN VARCHAR2) IS
    v_role_id roles.role_id%TYPE;
  BEGIN
    check_session('ADMIN');
    BEGIN
      SELECT role_id INTO v_role_id FROM roles WHERE role_name = UPPER(p_role_name);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Unknown role: ' || p_role_name);
    END;
    IF p_user_id = g_user_id THEN
      RAISE_APPLICATION_ERROR(-20216, 'You cannot change your own role.');
    END IF;
    UPDATE users SET role_id = v_role_id WHERE user_id = p_user_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20209, 'User ' || p_user_id || ' not found.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_user_id || ' is now ' || UPPER(p_role_name) || '.');
  END set_user_role;

  PROCEDURE assign_coach (p_coach_id IN NUMBER, p_user_id IN NUMBER) IS
    v_role roles.role_name%TYPE;
  BEGIN
    check_session('ADMIN');
    BEGIN
      SELECT r.role_name INTO v_role
        FROM users u JOIN roles r ON r.role_id = u.role_id WHERE u.user_id = p_coach_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Coach ' || p_coach_id || ' not found.');
    END;
    IF v_role <> 'COACH' THEN
      RAISE_APPLICATION_ERROR(-20212, 'User ' || p_coach_id || ' is not a COACH.');
    END IF;
    INSERT INTO coach_assignments (coach_id, user_id) VALUES (p_coach_id, p_user_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Coach ' || p_coach_id || ' now follows user ' || p_user_id || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20212, 'This assignment already exists.');
    WHEN OTHERS THEN
      IF SQLCODE = -2291 THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20209, 'User ' || p_user_id || ' not found.');
      END IF;
      RAISE;
  END assign_coach;

  PROCEDURE show_load_report IS
  BEGIN
    check_session('ADMIN');
    DBMS_OUTPUT.PUT_LINE(RPAD('LOAD',6) || RPAD('LOCATION',14) || RPAD('READ',9) || RPAD('LOADED',9) || 'REJECTED');
    DBMS_OUTPUT.PUT_LINE(RPAD('-',46,'-'));
    FOR r IN (SELECT load_id, location_name, rows_read, rows_loaded, rows_rejected
                FROM load_report ORDER BY load_id) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.load_id,6) || RPAD(NVL(r.location_name,'-'),14) ||
                           RPAD(r.rows_read,9) || RPAD(r.rows_loaded,9) || r.rows_rejected);
    END LOOP;
  END show_load_report;

  ---------------------------------------------------------------- USER
  PROCEDURE add_habit (p_title IN VARCHAR2, p_category IN VARCHAR2,
                       p_frequency IN VARCHAR2 DEFAULT 'daily',
                       p_is_outdoor IN VARCHAR2 DEFAULT 'N',
                       p_location IN VARCHAR2 DEFAULT NULL,
                       p_description IN VARCHAR2 DEFAULT NULL) IS
    v_cat_id NUMBER;
    v_loc_id NUMBER;
    v_count  NUMBER;
    v_max    NUMBER;
    v_id     NUMBER;
  BEGIN
    check_session('USER');
    IF p_title IS NULL OR LENGTH(TRIM(p_title)) = 0 THEN
      RAISE_APPLICATION_ERROR(-20212, 'A habit needs a title.');
    END IF;
    IF LOWER(p_frequency) NOT IN ('daily','weekly','monthly') THEN
      RAISE_APPLICATION_ERROR(-20212, 'Frequency must be daily, weekly or monthly.');
    END IF;
    IF UPPER(p_is_outdoor) NOT IN ('Y','N') THEN
      RAISE_APPLICATION_ERROR(-20212, 'Outdoor flag must be Y or N.');
    END IF;

    -- rule 4: maximum active habits
    v_max := get_setting('MAX_ACTIVE_HABITS');
    SELECT COUNT(*) INTO v_count FROM habits WHERE user_id = g_user_id AND status = 'active';
    IF v_count >= v_max THEN
      RAISE_APPLICATION_ERROR(-20205, 'You already have ' || v_count || ' active habits (maximum ' || v_max || ').');
    END IF;

    BEGIN
      SELECT category_id INTO v_cat_id FROM categories WHERE UPPER(category_name) = UPPER(p_category);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Unknown category: ' || p_category);
    END;

    IF p_location IS NOT NULL THEN
      BEGIN
        SELECT location_id INTO v_loc_id FROM locations WHERE UPPER(location_name) = UPPER(p_location);
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(-20209, 'Unknown location: ' || p_location);
      END;
    END IF;
    IF UPPER(p_is_outdoor) = 'Y' AND v_loc_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20212, 'An outdoor habit needs a location (for example Kigali).');
    END IF;

    INSERT INTO habits (user_id, category_id, location_id, title, description, frequency, is_outdoor)
    VALUES (g_user_id, v_cat_id, v_loc_id, p_title, p_description, LOWER(p_frequency), UPPER(p_is_outdoor))
    RETURNING habit_id INTO v_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Habit created: id ' || v_id || ' - ' || p_title);
  END add_habit;

  PROCEDURE set_alarm (p_habit_id IN NUMBER, p_hour IN NUMBER, p_minute IN NUMBER DEFAULT 0,
                       p_days_mask IN VARCHAR2 DEFAULT '1111111') IS
    v_owner  habits.user_id%TYPE;
    v_status habits.status%TYPE;
    v_n      NUMBER;
    v_id     NUMBER;
  BEGIN
    check_session('USER');
    IF p_hour IS NULL OR p_hour NOT BETWEEN 0 AND 23 OR p_minute IS NULL OR p_minute NOT BETWEEN 0 AND 59 THEN
      RAISE_APPLICATION_ERROR(-20212, 'Alarm time must be hour 0-23 and minute 0-59.');
    END IF;
    IF NOT REGEXP_LIKE(p_days_mask, '^[01]{7}$') THEN
      RAISE_APPLICATION_ERROR(-20212, 'Days mask must be 7 characters of 0 or 1 (Monday to Sunday).');
    END IF;
    BEGIN
      SELECT user_id, status INTO v_owner, v_status FROM habits WHERE habit_id = p_habit_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Habit ' || p_habit_id || ' not found.');
    END;
    IF v_owner <> g_user_id THEN
      RAISE_APPLICATION_ERROR(-20203, 'This habit is not yours.');
    END IF;
    -- rule 3
    IF v_status <> 'active' THEN
      RAISE_APPLICATION_ERROR(-20208, 'Alarms can only be set for active habits (this one is ' || v_status || ').');
    END IF;
    SELECT COUNT(*) INTO v_n FROM alarms WHERE habit_id = p_habit_id AND is_active = 'Y';
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR(-20208, 'This habit already has an active alarm.');
    END IF;

    INSERT INTO alarms (habit_id, alarm_hour, alarm_minute, days_mask)
    VALUES (p_habit_id, p_hour, p_minute, p_days_mask)
    RETURNING alarm_id INTO v_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alarm ' || v_id || ' set for habit ' || p_habit_id || ' at ' ||
                         TO_CHAR(p_hour,'FM00') || ':' || TO_CHAR(p_minute,'FM00') || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20208, 'This habit already has an active alarm.');
  END set_alarm;

  PROCEDURE log_habit (p_habit_id IN NUMBER, p_status IN VARCHAR2,
                       p_note IN VARCHAR2 DEFAULT NULL, p_date IN DATE DEFAULT TRUNC(SYSDATE)) IS
    v_owner habits.user_id%TYPE;
    v_date  DATE := TRUNC(NVL(p_date, SYSDATE));
    v_n     NUMBER;
  BEGIN
    check_session('USER');
    IF LOWER(p_status) NOT IN ('completed','missed') THEN
      RAISE_APPLICATION_ERROR(-20212, 'Status must be completed or missed.');
    END IF;
    BEGIN
      SELECT user_id INTO v_owner FROM habits WHERE habit_id = p_habit_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Habit ' || p_habit_id || ' not found.');
    END;
    IF v_owner <> g_user_id THEN
      RAISE_APPLICATION_ERROR(-20203, 'This habit is not yours.');
    END IF;
    -- rule 2
    IF v_date > TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20207, 'You cannot log a habit for a future date.');
    END IF;
    SELECT COUNT(*) INTO v_n FROM habit_logs WHERE habit_id = p_habit_id AND log_date = v_date;
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR(-20206, 'This habit is already logged for ' || TO_CHAR(v_date,'YYYY-MM-DD') || '.');
    END IF;

    INSERT INTO habit_logs (habit_id, log_date, status, note)
    VALUES (p_habit_id, v_date, LOWER(p_status), p_note);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Logged habit ' || p_habit_id || ' as ' || LOWER(p_status) ||
                         ' on ' || TO_CHAR(v_date,'YYYY-MM-DD') || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20206, 'This habit is already logged for that day.');
  END log_habit;

  PROCEDURE add_goal (p_title IN VARCHAR2, p_target_date IN DATE, p_description IN VARCHAR2 DEFAULT NULL) IS
    v_id NUMBER;
  BEGIN
    check_session('USER');
    IF p_title IS NULL OR LENGTH(TRIM(p_title)) = 0 THEN
      RAISE_APPLICATION_ERROR(-20212, 'A goal needs a title.');
    END IF;
    IF p_target_date IS NULL OR TRUNC(p_target_date) < TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20212, 'The target date must be today or later.');
    END IF;
    INSERT INTO goals (user_id, title, description, target_date)
    VALUES (g_user_id, p_title, p_description, TRUNC(p_target_date))
    RETURNING goal_id INTO v_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Goal created: id ' || v_id || ' - ' || p_title);
  END add_goal;

  ---------------------------------------------------------------- shared
  PROCEDURE update_progress (p_goal_id IN NUMBER, p_pct IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
    v_owner goals.user_id%TYPE;
    v_last  NUMBER := 0;
  BEGIN
    check_session('USER,COACH,ADMIN');
    IF p_pct IS NULL OR p_pct NOT BETWEEN 0 AND 100 THEN
      RAISE_APPLICATION_ERROR(-20212, 'Progress must be between 0 and 100.');
    END IF;
    BEGIN
      SELECT user_id INTO v_owner FROM goals WHERE goal_id = p_goal_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'Goal ' || p_goal_id || ' not found.');
    END;
    check_access_to_user(v_owner);

    BEGIN
      SELECT completion_pct INTO v_last
        FROM goal_progress WHERE goal_id = p_goal_id
       ORDER BY update_date DESC, progress_id DESC
       FETCH FIRST 1 ROW ONLY;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_last := 0;
    END;
    -- rule 5: only COACH or ADMIN may lower progress
    IF p_pct < v_last AND g_role = 'USER' THEN
      RAISE_APPLICATION_ERROR(-20210, 'Progress cannot go down (now ' || v_last || '%). Ask your coach or admin.');
    END IF;

    INSERT INTO goal_progress (goal_id, completion_pct, progress_note, updated_by)
    VALUES (p_goal_id, p_pct, p_note, g_user_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Goal ' || p_goal_id || ' progress: ' || v_last || '% -> ' || p_pct || '%.');
  END update_progress;

  PROCEDURE show_my_habits IS
  BEGIN
    check_session('USER');
    DBMS_OUTPUT.PUT_LINE(RPAD('ID',5) || RPAD('HABIT',26) || RPAD('TYPE',9) || RPAD('STATUS',11) || 'ALARM');
    DBMS_OUTPUT.PUT_LINE(RPAD('-',58,'-'));
    FOR r IN (SELECT h.habit_id, h.title, h.is_outdoor, h.status,
                     (SELECT TO_CHAR(a.alarm_hour,'FM00') || ':' || TO_CHAR(a.alarm_minute,'FM00')
                        FROM alarms a WHERE a.habit_id = h.habit_id AND a.is_active = 'Y'
                         AND ROWNUM = 1) AS alarm_time
                FROM habits h WHERE h.user_id = g_user_id ORDER BY h.habit_id) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.habit_id,5) || RPAD(SUBSTR(r.title,1,24),26) ||
                           RPAD(CASE r.is_outdoor WHEN 'Y' THEN 'outdoor' ELSE 'indoor' END,9) ||
                           RPAD(r.status,11) || NVL(r.alarm_time,'-'));
    END LOOP;
  END show_my_habits;

  PROCEDURE show_user_progress (p_user_id IN NUMBER DEFAULT NULL) IS
    v_target NUMBER;
    v_name   users.full_name%TYPE;
  BEGIN
    check_session('USER,COACH,ADMIN');
    v_target := NVL(p_user_id, g_user_id);
    BEGIN
      SELECT full_name INTO v_name FROM users WHERE user_id = v_target;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20209, 'User ' || v_target || ' not found.');
    END;
    check_access_to_user(v_target);

    DBMS_OUTPUT.PUT_LINE('PROGRESS REPORT - ' || v_name);
    DBMS_OUTPUT.PUT_LINE(RPAD('=',58,'='));
    DBMS_OUTPUT.PUT_LINE('Habits (completion rate from logs):');
    FOR r IN (SELECT h.title,
                     COUNT(l.log_id) AS total_logs,
                     SUM(CASE WHEN l.status = 'completed' THEN 1 ELSE 0 END) AS done
                FROM habits h LEFT JOIN habit_logs l ON l.habit_id = h.habit_id
               WHERE h.user_id = v_target
               GROUP BY h.habit_id, h.title ORDER BY h.habit_id) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(SUBSTR(r.title,1,24),26) ||
         CASE WHEN r.total_logs = 0 THEN 'no logs yet'
              ELSE r.done || '/' || r.total_logs || ' (' || ROUND(100 * r.done / r.total_logs) || '%)' END);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Goals (latest progress):');
    FOR g IN (SELECT go.title, go.target_date, go.status,
                     NVL((SELECT gp.completion_pct FROM goal_progress gp
                           WHERE gp.goal_id = go.goal_id
                           ORDER BY gp.update_date DESC, gp.progress_id DESC
                           FETCH FIRST 1 ROW ONLY), 0) AS pct
                FROM goals go WHERE go.user_id = v_target ORDER BY go.goal_id) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(SUBSTR(g.title,1,24),26) || RPAD(g.pct || '%',7) ||
                           RPAD(g.status,13) || 'due ' || TO_CHAR(g.target_date,'YYYY-MM-DD'));
    END LOOP;
  END show_user_progress;

  PROCEDURE show_notifications IS
    v_n NUMBER := 0;
  BEGIN
    check_session(NULL);
    FOR r IN (SELECT notif_type, message, created_at, is_read
                FROM notifications WHERE user_id = g_user_id ORDER BY created_at DESC) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(TO_CHAR(r.created_at,'YYYY-MM-DD HH24:MI') || '  [' || r.notif_type || ']  ' ||
                           r.message || CASE r.is_read WHEN 'N' THEN '  (new)' END);
    END LOOP;
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No notifications.');
    END IF;
  END show_notifications;

END habit_alarm_pkg;
/

-- ---------------------------------------------------------------------
-- First admin (needed once, because only an ADMIN can create users).
-- Change the password right after your first login.
-- ---------------------------------------------------------------------
INSERT INTO users (role_id, username, full_name, email, password_hash)
SELECT role_id, 'admin', 'System Admin', 'admin@example.com',
       RAWTOHEX(STANDARD_HASH('admin' || 'ChangeMe#2026', 'SHA256'))
  FROM roles WHERE role_name = 'ADMIN'
   AND NOT EXISTS (SELECT 1 FROM users WHERE username = 'admin');
COMMIT;

-- ---------------------------------------------------------------------
-- Quick demo (run line by line, with SET SERVEROUTPUT ON):
--   EXEC habit_alarm_pkg.login('admin','ChangeMe#2026');
--   EXEC habit_alarm_pkg.create_user('aline','Aline Uwase','aline@example.com','Pass12345','USER');
--   EXEC habit_alarm_pkg.create_user('coach1','Coach One','coach1@example.com','Pass12345','COACH');
--   EXEC habit_alarm_pkg.assign_coach(3, 2);      -- use the ids printed above
--   EXEC habit_alarm_pkg.logout;
--   EXEC habit_alarm_pkg.login('aline','Pass12345');
--   EXEC habit_alarm_pkg.add_habit('Morning Run','Fitness','daily','Y','Kigali');
--   EXEC habit_alarm_pkg.set_alarm(1, 6, 0);
--   EXEC habit_alarm_pkg.log_habit(1,'completed','Felt good');
--   EXEC habit_alarm_pkg.log_habit(1,'missed');   -- error: already logged today
--   EXEC habit_alarm_pkg.show_my_habits;
-- ---------------------------------------------------------------------
