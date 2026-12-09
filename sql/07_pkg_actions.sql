-- 07_pkg_actions.sql
-- Run as RTS_IMDS (after 02b_prediction_eval.sql). One procedure per user action. Every procedure:
--   1. calls pkg_security.check_access first (inactive users and wrong roles stop here)
--   2. checks its business rules and raises a clear ORA-20xxx message if one is broken
--   3. saves, commits, and prints a short confirmation

-- =====================================================================
-- ADMIN
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_admin AS
  PROCEDURE create_user (p_user_id NUMBER, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2);
  PROCEDURE set_user_status (p_user_id NUMBER, p_target_user NUMBER, p_active VARCHAR2);
  PROCEDURE run_load (p_user_id NUMBER, p_reload VARCHAR2 DEFAULT 'N');
  PROCEDURE show_load_report (p_user_id NUMBER);
  PROCEDURE show_audit (p_user_id NUMBER, p_rows NUMBER DEFAULT 10);
END pkg_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  PROCEDURE create_user (p_user_id NUMBER, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2) IS
    l_role_id roles.role_id%TYPE;
    l_new_id  app_users.user_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'MANAGE_USERS');

    BEGIN
      SELECT role_id INTO l_role_id FROM roles WHERE role_name = UPPER(p_role);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20025, 'Role ' || p_role || ' does not exist. Use ADMIN, OFFICER or ANALYST.');
    END;

    INSERT INTO app_users (username, full_name, role_id)
    VALUES (LOWER(p_username), p_full_name, l_role_id)
    RETURNING user_id INTO l_new_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(p_username) || ' created (id ' || l_new_id || ', ' || UPPER(p_role) || ').');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20025, 'Username ' || LOWER(p_username) || ' is already taken.');
  END create_user;

  PROCEDURE set_user_status (p_user_id NUMBER, p_target_user NUMBER, p_active VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'MANAGE_USERS');

    IF UPPER(p_active) NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20023, 'Status must be Y (active) or N (inactive).');
    END IF;
    IF p_target_user = p_user_id AND UPPER(p_active) = 'N' THEN
      RAISE_APPLICATION_ERROR(-20024, 'You cannot deactivate your own account.');
    END IF;

    UPDATE app_users SET is_active = UPPER(p_active) WHERE user_id = p_target_user;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_target_user || ' does not exist.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || pkg_security.fn_username(p_target_user) || ' is now '
      || CASE UPPER(p_active) WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END || '.');
  END set_user_status;

  PROCEDURE run_load (p_user_id NUMBER, p_reload VARCHAR2 DEFAULT 'N') IS
  BEGIN
    pkg_security.check_access(p_user_id, 'RUN_LOAD');
    pkg_load.run_load(p_user_id, p_reload);
  END run_load;

  PROCEDURE show_load_report (p_user_id NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'RUN_LOAD');
    pkg_load.show_report;
  END show_load_report;

  PROCEDURE show_audit (p_user_id NUMBER, p_rows NUMBER DEFAULT 10) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_AUDIT');
    DBMS_OUTPUT.PUT_LINE(RPAD('CHANGED_AT', 17) || RPAD('BY', 15) || RPAD('ACTION', 9)
      || RPAD('TABLE', 18) || RPAD('ID', 8) || 'NEW VALUE');
    FOR a IN (SELECT * FROM (SELECT * FROM audit_log ORDER BY audit_id DESC)
              WHERE ROWNUM <= p_rows) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(TO_CHAR(a.changed_at, 'DD-MON HH24:MI:SS'), 17)
        || RPAD(NVL(pkg_security.fn_username(a.changed_by), 'system'), 15)
        || RPAD(a.action, 9) || RPAD(a.table_name, 18) || RPAD(NVL(TO_CHAR(a.record_id), '-'), 8)
        || SUBSTR(a.new_value, 1, 60));
    END LOOP;
  END show_audit;

END pkg_admin;
/

-- =====================================================================
-- OFFICER
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_officer AS
  -- id of the last accident / ticket saved in this session (for the website)
  g_last_accident_id NUMBER;
  g_last_ticket_id   NUMBER;

  FUNCTION fn_time_band (p_time VARCHAR2) RETURN VARCHAR2;
  FUNCTION fn_predict_risk (p_light VARCHAR2, p_collision VARCHAR2, p_time VARCHAR2) RETURN NUMBER;

  PROCEDURE log_accident (
    p_user_id     NUMBER,
    p_segment_id  NUMBER,
    p_time        VARCHAR2,
    p_day         VARCHAR2,
    p_severity    VARCHAR2,
    p_casualties  NUMBER,
    p_light       VARCHAR2 DEFAULT 'Daylight',
    p_weather     VARCHAR2 DEFAULT 'Normal',
    p_surface     VARCHAR2 DEFAULT 'Dry',
    p_collision   VARCHAR2 DEFAULT 'Unknown',
    p_cause       VARCHAR2 DEFAULT 'Unknown',
    p_vehicles    NUMBER   DEFAULT 1,
    p_reported_at DATE     DEFAULT SYSDATE);

  PROCEDURE add_vehicle_to_accident (
    p_user_id      NUMBER,
    p_accident_id  NUMBER,
    p_vehicle_id   NUMBER   DEFAULT NULL,   -- existing vehicle, or NULL to register a new one
    p_vehicle_type VARCHAR2 DEFAULT 'Unknown',
    p_age_band     VARCHAR2 DEFAULT 'Unknown',
    p_experience   VARCHAR2 DEFAULT 'Unknown',
    p_sex          VARCHAR2 DEFAULT 'Unknown',
    p_movement     VARCHAR2 DEFAULT 'Unknown');

  PROCEDURE issue_ticket (
    p_user_id        NUMBER,
    p_accident_id    NUMBER,
    p_vehicle_id     NUMBER,
    p_violation_code VARCHAR2,
    p_fine           NUMBER DEFAULT NULL);   -- NULL = use the violation's default fine

  PROCEDURE pay_ticket (p_user_id NUMBER, p_ticket_id NUMBER);
  PROCEDURE cancel_ticket (p_user_id NUMBER, p_ticket_id NUMBER);
  PROCEDURE update_accident_status (p_user_id NUMBER, p_accident_id NUMBER, p_status VARCHAR2);
END pkg_officer;
/

CREATE OR REPLACE PACKAGE BODY pkg_officer AS

  -- 00:00-05:59 NIGHT, 06-11 MORNING, 12-17 AFTERNOON, 18-23 EVENING
  FUNCTION fn_time_band (p_time VARCHAR2) RETURN VARCHAR2 IS
    l_h NUMBER := TO_NUMBER(REGEXP_SUBSTR(p_time, '\d+', 1, 1));
  BEGIN
    RETURN CASE
             WHEN l_h < 6  THEN 'NIGHT'
             WHEN l_h < 12 THEN 'MORNING'
             WHEN l_h < 18 THEN 'AFTERNOON'
             ELSE 'EVENING'
           END;
  END fn_time_band;

  -- Predicted chance of a serious/fatal crash for these conditions,
  -- using the method marked best in PREDICTION_EVAL (NULL if no prediction exists)
  FUNCTION fn_predict_risk (p_light VARCHAR2, p_collision VARCHAR2, p_time VARCHAR2) RETURN NUMBER IS
    l_risk NUMBER;
  BEGIN
    SELECT r.risk INTO l_risk
    FROM risk_predictions r
    JOIN prediction_eval e ON e.method = r.method AND e.is_best = 'Y'
    WHERE r.light_cond     = p_light
      AND r.collision_type = p_collision
      AND r.time_band      = fn_time_band(p_time);
    RETURN l_risk;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END fn_predict_risk;

  PROCEDURE log_accident (
    p_user_id     NUMBER,
    p_segment_id  NUMBER,
    p_time        VARCHAR2,
    p_day         VARCHAR2,
    p_severity    VARCHAR2,
    p_casualties  NUMBER,
    p_light       VARCHAR2 DEFAULT 'Daylight',
    p_weather     VARCHAR2 DEFAULT 'Normal',
    p_surface     VARCHAR2 DEFAULT 'Dry',
    p_collision   VARCHAR2 DEFAULT 'Unknown',
    p_cause       VARCHAR2 DEFAULT 'Unknown',
    p_vehicles    NUMBER   DEFAULT 1,
    p_reported_at DATE     DEFAULT SYSDATE)
  IS
    l_sev  VARCHAR2(10) := UPPER(TRIM(p_severity));
    l_day  VARCHAR2(10) := INITCAP(TRIM(p_day));
    l_time VARCHAR2(5);
    l_seg  NUMBER;
    l_risk NUMBER;
    l_id   NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'LOG_ACCIDENT');

    -- R2: no reports dated in the future
    IF p_reported_at > SYSDATE THEN
      RAISE_APPLICATION_ERROR(-20010, 'Report date ' || TO_CHAR(p_reported_at, 'DD-MON-YYYY')
        || ' is in the future (rule R2).');
    END IF;

    IF l_sev NOT IN ('SLIGHT', 'SERIOUS', 'FATAL') OR l_sev IS NULL THEN
      RAISE_APPLICATION_ERROR(-20014, 'Severity must be SLIGHT, SERIOUS or FATAL.');
    END IF;

    -- R3: casualties must fit the severity
    IF p_casualties IS NULL OR p_casualties < 0 OR p_casualties > pkg_rules.c_max_casualties THEN
      RAISE_APPLICATION_ERROR(-20011, 'Casualties must be between 0 and '
        || pkg_rules.c_max_casualties || ' (rule R3).');
    END IF;
    IF l_sev IN ('SERIOUS', 'FATAL') AND p_casualties < 1 THEN
      RAISE_APPLICATION_ERROR(-20011, 'A ' || l_sev || ' accident must have at least 1 casualty (rule R3).');
    END IF;

    IF NOT REGEXP_LIKE(TRIM(p_time), '^([01]?[0-9]|2[0-3]):[0-5][0-9]$') THEN
      RAISE_APPLICATION_ERROR(-20015, 'Time must be HH:MI, for example 23:40.');
    END IF;
    l_time := LPAD(REGEXP_SUBSTR(p_time, '\d+', 1, 1), 2, '0') || ':' || REGEXP_SUBSTR(p_time, '\d+', 1, 2);

    IF l_day NOT IN ('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday') OR l_day IS NULL THEN
      RAISE_APPLICATION_ERROR(-20016, 'Day must be Monday to Sunday.');
    END IF;

    IF p_vehicles IS NULL OR p_vehicles < 1 THEN
      RAISE_APPLICATION_ERROR(-20011, 'At least 1 vehicle must be involved.');
    END IF;

    BEGIN
      SELECT segment_id INTO l_seg FROM road_segments WHERE segment_id = p_segment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20017, 'Road segment ' || p_segment_id || ' does not exist.');
    END;

    l_risk := fn_predict_risk(p_light, p_collision, l_time);

    INSERT INTO accidents (segment_id, reported_by, accident_time, day_of_week, light_cond, weather,
                           surface_cond, collision_type, cause, severity, casualties,
                           vehicles_involved, predicted_risk, reported_at, status)
    VALUES (l_seg, p_user_id, l_time, l_day, p_light, p_weather, p_surface, p_collision, p_cause,
            l_sev, p_casualties, p_vehicles, l_risk, p_reported_at, 'OPEN')
    RETURNING accident_id INTO l_id;

    COMMIT;
    g_last_accident_id := l_id;
    DBMS_OUTPUT.PUT_LINE('Accident saved (id ' || l_id || '). Severity ' || l_sev
      || ', predicted risk ' || NVL(TO_CHAR(ROUND(l_risk * 100, 1)) || '%', 'n/a') || '. Status: OPEN.');
  END log_accident;

  PROCEDURE add_vehicle_to_accident (
    p_user_id      NUMBER,
    p_accident_id  NUMBER,
    p_vehicle_id   NUMBER   DEFAULT NULL,
    p_vehicle_type VARCHAR2 DEFAULT 'Unknown',
    p_age_band     VARCHAR2 DEFAULT 'Unknown',
    p_experience   VARCHAR2 DEFAULT 'Unknown',
    p_sex          VARCHAR2 DEFAULT 'Unknown',
    p_movement     VARCHAR2 DEFAULT 'Unknown')
  IS
    l_dummy   NUMBER;
    l_status  vehicles.reg_status%TYPE;
    l_vehicle NUMBER := p_vehicle_id;
    l_driver  NUMBER;
    l_license drivers.license_status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'ADD_VEHICLE');

    BEGIN
      SELECT 1 INTO l_dummy FROM accidents WHERE accident_id = p_accident_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20018, 'Accident ' || p_accident_id || ' does not exist.');
    END;

    IF l_vehicle IS NOT NULL THEN
      -- Existing vehicle: must exist and must not be suspended (rule R5)
      BEGIN
        SELECT reg_status INTO l_status FROM vehicles WHERE vehicle_id = l_vehicle;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(-20022, 'Vehicle ' || l_vehicle || ' does not exist.');
      END;
      IF l_status = 'SUSPENDED' THEN
        RAISE_APPLICATION_ERROR(-20013, 'Vehicle ' || l_vehicle
          || ' is SUSPENDED (rule R5). Clear its unpaid tickets first.');
      END IF;
    ELSE
      -- New driver + vehicle. Licence status derived the same way as in the load.
      l_license := CASE
                     WHEN p_experience = 'No Licence' THEN 'NO_LICENSE'
                     WHEN p_age_band   = 'Under 18'   THEN 'UNDERAGE'
                     ELSE 'VALID'
                   END;
      INSERT INTO drivers (age_band, sex, experience, license_status)
      VALUES (p_age_band, p_sex, p_experience, l_license)
      RETURNING driver_id INTO l_driver;

      INSERT INTO vehicles (driver_id, vehicle_type)
      VALUES (l_driver, p_vehicle_type)
      RETURNING vehicle_id INTO l_vehicle;
    END IF;

    INSERT INTO accident_vehicles (accident_id, vehicle_id, vehicle_movement)
    VALUES (p_accident_id, l_vehicle, p_movement);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Vehicle ' || l_vehicle || ' added to accident ' || p_accident_id || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20019, 'Vehicle ' || l_vehicle || ' is already on accident ' || p_accident_id || '.');
  END add_vehicle_to_accident;

  PROCEDURE issue_ticket (
    p_user_id        NUMBER,
    p_accident_id    NUMBER,
    p_vehicle_id     NUMBER,
    p_violation_code VARCHAR2,
    p_fine           NUMBER DEFAULT NULL)
  IS
    l_driver    NUMBER;
    l_violation NUMBER;
    l_id        NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'ISSUE_TICKET');

    BEGIN
      SELECT driver_id INTO l_driver FROM vehicles WHERE vehicle_id = p_vehicle_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20022, 'Vehicle ' || p_vehicle_id || ' does not exist.');
    END;

    BEGIN
      SELECT violation_id INTO l_violation FROM violations WHERE violation_code = UPPER(p_violation_code);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20021, 'Violation code ' || UPPER(p_violation_code) || ' does not exist.');
    END;

    IF p_fine IS NOT NULL AND p_fine <= 0 THEN
      RAISE_APPLICATION_ERROR(-20021, 'Fine must be greater than 0.');
    END IF;

    INSERT INTO tickets (accident_id, driver_id, vehicle_id, violation_id, issued_by, fine_amount)
    VALUES (p_accident_id, l_driver, p_vehicle_id, l_violation, p_user_id, p_fine)
    RETURNING ticket_id INTO l_id;

    COMMIT;
    g_last_ticket_id := l_id;
    DBMS_OUTPUT.PUT_LINE('Ticket ' || l_id || ' issued: ' || UPPER(p_violation_code)
      || ' on vehicle ' || p_vehicle_id || '. Status: UNPAID.');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -2291 THEN   -- foreign key: accident id not found
        RAISE_APPLICATION_ERROR(-20018, 'Accident ' || p_accident_id || ' does not exist.');
      END IF;
      RAISE;
  END issue_ticket;

  PROCEDURE pay_ticket (p_user_id NUMBER, p_ticket_id NUMBER) IS
    l_status tickets.status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'PAY_TICKET');
    BEGIN
      SELECT status INTO l_status FROM tickets WHERE ticket_id = p_ticket_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012, 'Ticket ' || p_ticket_id || ' does not exist.');
    END;
    IF l_status <> 'UNPAID' THEN
      RAISE_APPLICATION_ERROR(-20012, 'Ticket ' || p_ticket_id || ' is already ' || l_status || ' and cannot change.');
    END IF;

    UPDATE tickets SET status = 'PAID', paid_at = SYSDATE WHERE ticket_id = p_ticket_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ' is now PAID.');
  END pay_ticket;

  PROCEDURE cancel_ticket (p_user_id NUMBER, p_ticket_id NUMBER) IS
    l_status tickets.status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'CANCEL_TICKET');
    BEGIN
      SELECT status INTO l_status FROM tickets WHERE ticket_id = p_ticket_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012, 'Ticket ' || p_ticket_id || ' does not exist.');
    END;
    IF l_status <> 'UNPAID' THEN
      RAISE_APPLICATION_ERROR(-20012, 'Ticket ' || p_ticket_id || ' is already ' || l_status || ' and cannot change.');
    END IF;

    UPDATE tickets SET status = 'CANCELLED' WHERE ticket_id = p_ticket_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Ticket ' || p_ticket_id || ' is now CANCELLED.');
  END cancel_ticket;

  PROCEDURE update_accident_status (p_user_id NUMBER, p_accident_id NUMBER, p_status VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'UPDATE_ACCIDENT_STATUS');
    IF UPPER(p_status) NOT IN ('OPEN', 'INVESTIGATING', 'CLOSED') THEN
      RAISE_APPLICATION_ERROR(-20023, 'Status must be OPEN, INVESTIGATING or CLOSED.');
    END IF;

    UPDATE accidents SET status = UPPER(p_status) WHERE accident_id = p_accident_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20018, 'Accident ' || p_accident_id || ' does not exist.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Accident ' || p_accident_id || ' is now ' || UPPER(p_status) || '.');
  END update_accident_status;

END pkg_officer;
/

SHOW ERRORS PACKAGE BODY pkg_admin
SHOW ERRORS PACKAGE BODY pkg_officer