-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 03: business rules, roles, automatic actions and history
-- Run as QUAKE

SET SERVEROUTPUT ON

-- Remembers who is acting, so triggers can check and record it
CREATE OR REPLACE PACKAGE pkg_context AS
    g_user VARCHAR2(50);
END pkg_context;
/

-- =========================================================
-- AUTOMATIC ACTIONS (TRIGGERS)
-- =========================================================

-- 1. Rules 2, 3 and 4: validate events and flag missing values
CREATE OR REPLACE TRIGGER trg_quake_validate
BEFORE INSERT OR UPDATE ON earthquakes
FOR EACH ROW
DECLARE
    v_flag VARCHAR2(100);
BEGIN
    IF :NEW.event_id IS NULL OR :NEW.event_time IS NULL
       OR :NEW.import_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20010,
            'Rule 4: an event needs an ID, a time and a source import.');
    END IF;

    IF :NEW.latitude NOT BETWEEN -90 AND 90
       OR :NEW.longitude NOT BETWEEN -180 AND 180 THEN
        RAISE_APPLICATION_ERROR(-20011,
            'Rule 2: latitude or longitude is out of range.');
    END IF;

    IF :NEW.magnitude NOT BETWEEN -1 AND 10
       OR :NEW.depth_km NOT BETWEEN -100 AND 1000 THEN
        RAISE_APPLICATION_ERROR(-20012,
            'Rule 3: magnitude or depth is out of range.');
    END IF;

    IF :NEW.depth_km IS NULL THEN
        v_flag := 'MISSING_DEPTH ';
    END IF;
    IF :NEW.magnitude IS NULL THEN
        v_flag := v_flag || 'MISSING_MAGNITUDE';
    END IF;
    :NEW.data_flag := TRIM(v_flag);
END;
/

-- 2. Rule 7: create an alert when magnitude reaches the threshold
CREATE OR REPLACE TRIGGER trg_quake_alert
AFTER INSERT OR UPDATE OF magnitude ON earthquakes
FOR EACH ROW
BEGIN
    INSERT INTO alerts (quake_id, rule_id)
    SELECT :NEW.quake_id, r.rule_id
      FROM alert_rules r
     WHERE r.is_active = 'Y'
       AND :NEW.magnitude >= r.min_magnitude
       AND NOT EXISTS (SELECT 1 FROM alerts a
                        WHERE a.quake_id = :NEW.quake_id
                          AND a.rule_id = r.rule_id);
END;
/

-- 3. Block changes to closed alerts and fill the closing time
CREATE OR REPLACE TRIGGER trg_alert_status
BEFORE UPDATE ON alerts
FOR EACH ROW
BEGIN
    IF pkg_context.g_user IS NULL THEN
        RAISE_APPLICATION_ERROR(-20013,
            'Change alerts through pkg_alerts so your role is checked.');
    END IF;
    IF :OLD.status = 'CLOSED' THEN
        RAISE_APPLICATION_ERROR(-20014,
            'This alert is closed and cannot be changed.');
    END IF;
    IF :NEW.status = 'CLOSED' THEN
        :NEW.closed_at := SYSTIMESTAMP;
    END IF;
END;
/

-- 4. Block notes on closed alerts
CREATE OR REPLACE TRIGGER trg_note_block
BEFORE INSERT ON response_notes
FOR EACH ROW
DECLARE
    v_status alerts.status%TYPE;
BEGIN
    SELECT status INTO v_status FROM alerts WHERE alert_id = :NEW.alert_id;
    IF v_status = 'CLOSED' THEN
        RAISE_APPLICATION_ERROR(-20015,
            'Notes cannot be added to a closed alert.');
    END IF;
END;
/

-- 5. Deactivating an event closes its alerts
CREATE OR REPLACE TRIGGER trg_quake_deactivate
AFTER UPDATE OF is_active ON earthquakes
FOR EACH ROW
WHEN (NEW.is_active = 'N' AND OLD.is_active = 'Y')
BEGIN
    UPDATE alerts SET status = 'CLOSED'
     WHERE quake_id = :NEW.quake_id AND status <> 'CLOSED';
END;
/

-- 6. Events are changed only through packages and never deleted
CREATE OR REPLACE TRIGGER trg_quake_guard
BEFORE UPDATE OR DELETE ON earthquakes
BEGIN
    IF DELETING THEN
        RAISE_APPLICATION_ERROR(-20016,
            'Events are never deleted. Deactivate them instead.');
    END IF;
    IF pkg_context.g_user IS NULL THEN
        RAISE_APPLICATION_ERROR(-20017,
            'Rule 5: only an administrator may correct events (pkg_admin).');
    END IF;
END;
/

-- =========================================================
-- HISTORY
-- =========================================================

CREATE OR REPLACE TRIGGER trg_audit_quake
AFTER UPDATE ON earthquakes
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, action, record_key, old_value,
                           new_value, changed_by)
    VALUES ('EARTHQUAKES', 'UPDATE', :OLD.event_id,
            'magnitude=' || :OLD.magnitude || ' active=' || :OLD.is_active,
            'magnitude=' || :NEW.magnitude || ' active=' || :NEW.is_active,
            NVL(pkg_context.g_user, USER));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_alert
AFTER INSERT OR UPDATE ON alerts
FOR EACH ROW
DECLARE
    v_action VARCHAR2(10) := 'UPDATE';
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
    END IF;
    INSERT INTO audit_log (table_name, action, record_key, old_value,
                           new_value, changed_by)
    VALUES ('ALERTS', v_action, TO_CHAR(:NEW.alert_id), :OLD.status,
            :NEW.status, NVL(pkg_context.g_user, USER));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_user
AFTER INSERT OR UPDATE ON app_users
FOR EACH ROW
DECLARE
    v_action VARCHAR2(10) := 'UPDATE';
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
    END IF;
    INSERT INTO audit_log (table_name, action, record_key, old_value,
                           new_value, changed_by)
    VALUES ('APP_USERS', v_action, :NEW.username,
            'active=' || :OLD.is_active, 'active=' || :NEW.is_active,
            NVL(pkg_context.g_user, USER));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_rule
AFTER INSERT OR UPDATE ON alert_rules
FOR EACH ROW
DECLARE
    v_action VARCHAR2(10) := 'UPDATE';
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
    END IF;
    INSERT INTO audit_log (table_name, action, record_key, old_value,
                           new_value, changed_by)
    VALUES ('ALERT_RULES', v_action, :NEW.rule_name,
            TO_CHAR(:OLD.min_magnitude), TO_CHAR(:NEW.min_magnitude),
            NVL(pkg_context.g_user, USER));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_note
AFTER INSERT ON response_notes
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, action, record_key, new_value,
                           changed_by)
    VALUES ('RESPONSE_NOTES', 'INSERT', TO_CHAR(:NEW.alert_id),
            SUBSTR(:NEW.note_text, 1, 1000),
            NVL(pkg_context.g_user, USER));
END;
/

-- =========================================================
-- ADMINISTRATOR ACTIONS
-- =========================================================

CREATE OR REPLACE PACKAGE pkg_admin AS
    PROCEDURE add_user(p_admin VARCHAR2, p_username VARCHAR2,
                       p_full_name VARCHAR2, p_role VARCHAR2);
    PROCEDURE set_user_active(p_admin VARCHAR2, p_username VARCHAR2,
                              p_active VARCHAR2);
    PROCEDURE set_threshold(p_admin VARCHAR2, p_min_magnitude NUMBER);
    PROCEDURE add_event(p_admin VARCHAR2, p_event_id VARCHAR2,
                        p_latitude NUMBER, p_longitude NUMBER,
                        p_depth NUMBER, p_magnitude NUMBER,
                        p_region VARCHAR2);
    PROCEDURE correct_magnitude(p_admin VARCHAR2, p_event_id VARCHAR2,
                                p_magnitude NUMBER);
    PROCEDURE deactivate_event(p_admin VARCHAR2, p_event_id VARCHAR2);
END pkg_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

    PROCEDURE start_action(p_admin VARCHAR2) IS
    BEGIN
        pkg_security.require_role(p_admin, 'ADMIN');
        pkg_context.g_user := UPPER(p_admin);
    END start_action;

    PROCEDURE end_action IS
    BEGIN
        pkg_context.g_user := NULL;
    END end_action;

    PROCEDURE add_user(p_admin VARCHAR2, p_username VARCHAR2,
                       p_full_name VARCHAR2, p_role VARCHAR2) IS
    BEGIN
        start_action(p_admin);
        INSERT INTO app_users (username, full_name, role_id)
        SELECT UPPER(p_username), p_full_name, role_id
          FROM roles WHERE role_name = UPPER(p_role);
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20020, 'Unknown role: ' || p_role);
        END IF;
        end_action;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            end_action;
            RAISE_APPLICATION_ERROR(-20021, 'Username already exists.');
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END add_user;

    PROCEDURE set_user_active(p_admin VARCHAR2, p_username VARCHAR2,
                              p_active VARCHAR2) IS
    BEGIN
        start_action(p_admin);
        UPDATE app_users SET is_active = UPPER(p_active)
         WHERE username = UPPER(p_username);
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20022, 'User not found.');
        END IF;
        end_action;
    EXCEPTION
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END set_user_active;

    PROCEDURE set_threshold(p_admin VARCHAR2, p_min_magnitude NUMBER) IS
    BEGIN
        start_action(p_admin);
        UPDATE alert_rules SET min_magnitude = p_min_magnitude
         WHERE rule_name = 'HIGH PRIORITY';
        end_action;
    EXCEPTION
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END set_threshold;

    PROCEDURE add_event(p_admin VARCHAR2, p_event_id VARCHAR2,
                        p_latitude NUMBER, p_longitude NUMBER,
                        p_depth NUMBER, p_magnitude NUMBER,
                        p_region VARCHAR2) IS
        v_import_id data_imports.import_id%TYPE;
        v_region_id regions.region_id%TYPE;
    BEGIN
        start_action(p_admin);

        INSERT INTO data_imports (imported_by, rows_read, rows_loaded)
        VALUES (pkg_security.get_user_id(p_admin), 1, 1)
        RETURNING import_id INTO v_import_id;

        BEGIN
            SELECT region_id INTO v_region_id
              FROM regions WHERE region_name = p_region;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                INSERT INTO regions (region_name) VALUES (p_region)
                RETURNING region_id INTO v_region_id;
        END;

        INSERT INTO earthquakes (event_id, event_time, latitude, longitude,
            depth_km, magnitude, region_id, place, status, import_id)
        VALUES (p_event_id, SYSTIMESTAMP, p_latitude, p_longitude,
            p_depth, p_magnitude, v_region_id, p_region, 'manual',
            v_import_id);
        end_action;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            end_action;
            RAISE_APPLICATION_ERROR(-20023,
                'Rule 1: this event ID already exists.');
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END add_event;

    PROCEDURE correct_magnitude(p_admin VARCHAR2, p_event_id VARCHAR2,
                                p_magnitude NUMBER) IS
    BEGIN
        start_action(p_admin);
        UPDATE earthquakes SET magnitude = p_magnitude
         WHERE event_id = p_event_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20024, 'Event not found.');
        END IF;
        end_action;
    EXCEPTION
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END correct_magnitude;

    PROCEDURE deactivate_event(p_admin VARCHAR2, p_event_id VARCHAR2) IS
    BEGIN
        start_action(p_admin);
        UPDATE earthquakes SET is_active = 'N'
         WHERE event_id = p_event_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20024, 'Event not found.');
        END IF;
        end_action;
    EXCEPTION
        WHEN OTHERS THEN
            end_action;
            RAISE;
    END deactivate_event;

END pkg_admin;
/

-- =========================================================
-- ALERT ACTIONS (rule 6)
-- =========================================================

CREATE OR REPLACE PACKAGE pkg_alerts AS
    PROCEDURE create_alert(p_officer VARCHAR2, p_quake_id NUMBER);
    PROCEDURE publish_alert(p_officer VARCHAR2, p_alert_id NUMBER);
    PROCEDURE close_alert(p_officer VARCHAR2, p_alert_id NUMBER);
    PROCEDURE add_note(p_officer VARCHAR2, p_alert_id NUMBER,
                       p_note VARCHAR2);
    PROCEDURE show_published(p_username VARCHAR2);
END pkg_alerts;
/

CREATE OR REPLACE PACKAGE BODY pkg_alerts AS

    PROCEDURE change_status(p_officer VARCHAR2, p_alert_id NUMBER,
                            p_status VARCHAR2) IS
        e_not_found EXCEPTION;
    BEGIN
        pkg_security.require_role(p_officer, 'OFFICER');
        pkg_context.g_user := UPPER(p_officer);

        UPDATE alerts
           SET status = p_status,
               updated_by = pkg_security.get_user_id(p_officer)
         WHERE alert_id = p_alert_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE e_not_found;
        END IF;
        pkg_context.g_user := NULL;
    EXCEPTION
        WHEN e_not_found THEN
            pkg_context.g_user := NULL;
            RAISE_APPLICATION_ERROR(-20030, 'Alert not found.');
        WHEN OTHERS THEN
            pkg_context.g_user := NULL;
            RAISE;
    END change_status;

    PROCEDURE create_alert(p_officer VARCHAR2, p_quake_id NUMBER) IS
    BEGIN
        pkg_security.require_role(p_officer, 'OFFICER');
        pkg_context.g_user := UPPER(p_officer);
        INSERT INTO alerts (quake_id, rule_id)
        SELECT p_quake_id, rule_id FROM alert_rules
         WHERE rule_name = 'HIGH PRIORITY';
        pkg_context.g_user := NULL;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            pkg_context.g_user := NULL;
            RAISE_APPLICATION_ERROR(-20031,
                'Rule 7: an alert already exists for this event.');
        WHEN OTHERS THEN
            pkg_context.g_user := NULL;
            RAISE;
    END create_alert;

    PROCEDURE publish_alert(p_officer VARCHAR2, p_alert_id NUMBER) IS
    BEGIN
        change_status(p_officer, p_alert_id, 'PUBLISHED');
    END publish_alert;

    PROCEDURE close_alert(p_officer VARCHAR2, p_alert_id NUMBER) IS
    BEGIN
        change_status(p_officer, p_alert_id, 'CLOSED');
    END close_alert;

    PROCEDURE add_note(p_officer VARCHAR2, p_alert_id NUMBER,
                       p_note VARCHAR2) IS
    BEGIN
        pkg_security.require_role(p_officer, 'OFFICER');
        pkg_context.g_user := UPPER(p_officer);
        INSERT INTO response_notes (alert_id, officer_id, note_text)
        VALUES (p_alert_id, pkg_security.get_user_id(p_officer), p_note);
        pkg_context.g_user := NULL;
    EXCEPTION
        WHEN OTHERS THEN
            pkg_context.g_user := NULL;
            RAISE;
    END add_note;

    PROCEDURE show_published(p_username VARCHAR2) IS
        v_active app_users.is_active%TYPE;
        CURSOR c_alerts IS
            SELECT a.alert_id, e.event_time, e.magnitude, e.place
              FROM alerts a
              JOIN earthquakes e ON e.quake_id = a.quake_id
             WHERE a.status = 'PUBLISHED'
             ORDER BY e.event_time DESC
             FETCH FIRST 20 ROWS ONLY;
    BEGIN
        SELECT is_active INTO v_active
          FROM app_users WHERE username = UPPER(p_username);
        IF v_active = 'N' THEN
            RAISE_APPLICATION_ERROR(-20002, 'This account is inactive.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('PUBLISHED ALERTS');
        FOR r IN c_alerts LOOP
            DBMS_OUTPUT.PUT_LINE('#' || r.alert_id || '  ' ||
                TO_CHAR(r.event_time, 'YYYY-MM-DD HH24:MI') ||
                '  M' || r.magnitude || '  ' || r.place);
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Unknown user: ' || p_username);
    END show_published;

END pkg_alerts;
/

-- Alerts for the events that were loaded before the trigger existed
INSERT INTO alerts (quake_id, rule_id)
SELECT e.quake_id, r.rule_id
  FROM earthquakes e
  JOIN alert_rules r ON e.magnitude >= r.min_magnitude
 WHERE r.is_active = 'Y'
   AND e.is_active = 'Y'
   AND NOT EXISTS (SELECT 1 FROM alerts a
                    WHERE a.quake_id = e.quake_id AND a.rule_id = r.rule_id);
COMMIT;

-- =========================================================
-- TESTS
-- =========================================================

DECLARE
    v_alert_id alerts.alert_id%TYPE;
BEGIN
    SELECT MIN(alert_id) INTO v_alert_id FROM alerts WHERE status = 'OPEN';

    pkg_alerts.publish_alert('OFFICER1', v_alert_id);
    pkg_alerts.add_note('OFFICER1', v_alert_id, 'Field team informed.');
    COMMIT;
    pkg_alerts.show_published('PUBLIC1');

    BEGIN
        pkg_alerts.close_alert('PUBLIC1', v_alert_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('TEST 1 blocked: ' || SQLERRM);
    END;

    BEGIN
        pkg_admin.add_event('ADMIN1', 'test-bad', 120, 30, 10, 5, 'Test');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('TEST 2 blocked: ' || SQLERRM);
    END;
    ROLLBACK;

    BEGIN
        UPDATE earthquakes SET magnitude = 9 WHERE ROWNUM = 1;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('TEST 3 blocked: ' || SQLERRM);
    END;
END;
/

SELECT COUNT(*) AS total_alerts FROM alerts;

-- Should return no rows
SELECT name, type, line, text FROM user_errors;
