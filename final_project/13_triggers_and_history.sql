
-- Shared session context (who is acting, and an admin override flag)
CREATE OR REPLACE PACKAGE pkg_ctx AS
  g_user_id  NUMBER;
  g_override BOOLEAN := FALSE;
END pkg_ctx;
/
-- pkg_access body again, with one new line so history knows the acting user
CREATE OR REPLACE PACKAGE BODY pkg_access AS
  g_role   VARCHAR2(30);
  g_agency NUMBER;

  FUNCTION can_do(p_role IN VARCHAR2, p_action IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    IF p_action IN ('SUBMIT_REQUEST','CLOSE_REQUEST') THEN
      RETURN p_role = 'AGENCY_OFFICER' OR p_role = 'ADMIN';
    ELSIF p_action = 'VIEW_REPORTS' THEN
      RETURN p_role = 'ANALYST' OR p_role = 'ADMIN' OR p_role = 'AGENCY_OFFICER';
    ELSIF p_action IN ('REOPEN_REQUEST','MANAGE_USERS','RUN_LOAD') THEN
      RETURN p_role = 'ADMIN';
    END IF;
    RETURN FALSE;
  END can_do;

  FUNCTION user_id_of(p_username IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT user_id INTO v FROM users WHERE username = p_username;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20003, 'User "' || p_username || '" does not exist.');
  END user_id_of;

  PROCEDURE check_access(p_user_id IN NUMBER, p_action IN VARCHAR2) IS
    v_role VARCHAR2(30); v_active CHAR(1); v_agency NUMBER;
  BEGIN
    BEGIN
      SELECT r.role_name, u.is_active, u.agency_id INTO v_role, v_active, v_agency
      FROM users u JOIN roles r ON r.role_id = u.role_id
      WHERE u.user_id = p_user_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' does not exist.');
    END;
    IF v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the administrator (rule R7).');
    END IF;
    IF NOT can_do(v_role, p_action) THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role ' || v_role || ' cannot perform ' || p_action || ' (rule R8).');
    END IF;
    g_role := v_role;
    g_agency := v_agency;
    pkg_ctx.g_user_id := p_user_id;
  END check_access;

  FUNCTION get_role   RETURN VARCHAR2 IS BEGIN RETURN g_role;   END;
  FUNCTION get_agency RETURN NUMBER   IS BEGIN RETURN g_agency; END;
END pkg_access;
/
-- Automatic action 1: calculate resolution time
CREATE OR REPLACE TRIGGER trg_req_resolution_hours
BEFORE INSERT OR UPDATE OF closed_at, requested_at ON service_requests
FOR EACH ROW
BEGIN
  IF :NEW.closed_at IS NOT NULL THEN
    :NEW.resolution_hours := ROUND((CAST(:NEW.closed_at AS DATE) - CAST(:NEW.requested_at AS DATE)) * 24, 2);
  ELSE
    :NEW.resolution_hours := NULL;
  END IF;
END;
/
-- Automatic action 2: stamp the last update time
CREATE OR REPLACE TRIGGER trg_req_updated_at
BEFORE UPDATE ON service_requests
FOR EACH ROW
BEGIN
  :NEW.updated_at := SYS_EXTRACT_UTC(SYSTIMESTAMP);
END;
/
-- Automatic action 3: block actions that break rules R9 and R3
CREATE OR REPLACE TRIGGER trg_req_lock_closed
BEFORE UPDATE OR DELETE ON service_requests
FOR EACH ROW
DECLARE
  v_closed NUMBER;
BEGIN
  SELECT status_id INTO v_closed FROM request_statuses WHERE status_name = 'Closed';
  IF :OLD.status_id = v_closed AND NOT pkg_ctx.g_override THEN
    RAISE_APPLICATION_ERROR(-20012, 'Request ' || :OLD.request_id ||
      ' is closed and locked. Only an administrator can reopen it (rule R9).');
  END IF;
  IF UPDATING AND :NEW.closed_at IS NOT NULL AND :NEW.closed_at < :NEW.requested_at THEN
    RAISE_APPLICATION_ERROR(-20015, 'The closing date cannot be earlier than the request date (rule R3).');
  END IF;
END;
/
-- Automatic action 4: create an alert when an open request is past its target
CREATE OR REPLACE TRIGGER trg_req_late_alert
AFTER INSERT OR UPDATE ON service_requests
FOR EACH ROW
DECLARE
  v_status VARCHAR2(20); v_days NUMBER; v_target TIMESTAMP;
BEGIN
  SELECT status_name INTO v_status FROM request_statuses WHERE status_id = :NEW.status_id;
  IF v_status = 'Open' THEN
    v_target := :NEW.expected_at;
    IF v_target IS NULL THEN
      SELECT target_days INTO v_days FROM service_types WHERE service_type_id = :NEW.service_type_id;
      IF v_days IS NOT NULL THEN
        v_target := :NEW.requested_at + NUMTODSINTERVAL(v_days, 'DAY');
      END IF;
    END IF;
    IF v_target IS NOT NULL AND v_target < SYS_EXTRACT_UTC(SYSTIMESTAMP) THEN
      INSERT INTO alerts (request_id, alert_type, message)
      SELECT :NEW.request_id, 'LATE_REQUEST',
             'Request ' || :NEW.request_id || ' is still open past its target time (rule R6).'
      FROM dual
      WHERE NOT EXISTS (SELECT 1 FROM alerts
                        WHERE request_id = :NEW.request_id
                          AND alert_type = 'LATE_REQUEST' AND is_resolved = 'N');
    END IF;
  END IF;
END;
/
-- History: every status change (rule R5)
CREATE OR REPLACE TRIGGER trg_req_status_history
AFTER INSERT OR UPDATE OF status_id ON service_requests
FOR EACH ROW
DECLARE
  v_old NUMBER;
BEGIN
  IF INSERTING OR :OLD.status_id <> :NEW.status_id THEN
    IF INSERTING THEN
      v_old := NULL;
    ELSE
      v_old := :OLD.status_id;
    END IF;
    INSERT INTO status_history (request_id, old_status_id, new_status_id, changed_by)
    VALUES (:NEW.request_id, v_old, :NEW.status_id, pkg_ctx.g_user_id);
  END IF;
END;
/

            
-- History: audit log of request changes (who, what, when)
CREATE OR REPLACE TRIGGER trg_req_audit
AFTER INSERT OR UPDATE OR DELETE ON service_requests
FOR EACH ROW
DECLARE
  v_action VARCHAR2(30); v_id NUMBER; v_old VARCHAR2(500); v_new VARCHAR2(500);
  v_old_name VARCHAR2(20); v_new_name VARCHAR2(20);
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT'; v_id := :NEW.request_id;
    SELECT status_name INTO v_new_name FROM request_statuses WHERE status_id = :NEW.status_id;
    v_new := 'status=' || v_new_name;
  ELSIF DELETING THEN
    v_action := 'DELETE'; v_id := :OLD.request_id;
    SELECT status_name INTO v_old_name FROM request_statuses WHERE status_id = :OLD.status_id;
    v_old := 'status=' || v_old_name;
  ELSE
    v_id := :NEW.request_id;
    SELECT status_name INTO v_old_name FROM request_statuses WHERE status_id = :OLD.status_id;
    SELECT status_name INTO v_new_name FROM request_statuses WHERE status_id = :NEW.status_id;
    v_old := 'status=' || v_old_name;
    v_new := 'status=' || v_new_name;
    IF v_old_name = 'Open' AND v_new_name = 'Closed' THEN v_action := 'CLOSE';
    ELSIF v_old_name = 'Closed' AND v_new_name = 'Open' THEN v_action := 'REOPEN';
    ELSE v_action := 'UPDATE';
    END IF;
  END IF;
  INSERT INTO audit_log (app_user_id, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_ctx.g_user_id, v_action, 'SERVICE_REQUESTS', v_id, v_old, v_new);
END;
/
-- History: user deactivation and role changes
CREATE OR REPLACE TRIGGER trg_users_audit
AFTER UPDATE ON users
FOR EACH ROW
BEGIN
  IF :OLD.is_active <> :NEW.is_active OR :OLD.role_id <> :NEW.role_id THEN
    INSERT INTO audit_log (app_user_id, action, table_name, record_id, old_value, new_value)
    VALUES (pkg_ctx.g_user_id,
            CASE WHEN :NEW.is_active = 'N' THEN 'DEACTIVATE'
                 WHEN :OLD.is_active = 'N' AND :NEW.is_active = 'Y' THEN 'ACTIVATE'
                 ELSE 'ROLE_CHANGE' END,
            'USERS', :NEW.user_id,
            'active=' || :OLD.is_active || ', role=' || :OLD.role_id,
            'active=' || :NEW.is_active || ', role=' || :NEW.role_id);
  END IF;
END;
/
CREATE OR REPLACE PACKAGE pkg_admin AS
  PROCEDURE set_user_active(p_admin_id IN NUMBER, p_username IN VARCHAR2, p_active IN VARCHAR2);
  PROCEDURE reopen_request(p_admin_id IN NUMBER, p_request_id IN NUMBER, p_reason IN VARCHAR2);
END pkg_admin;
/
CREATE OR REPLACE PACKAGE BODY pkg_admin AS
  PROCEDURE set_user_active(p_admin_id IN NUMBER, p_username IN VARCHAR2, p_active IN VARCHAR2) IS
  BEGIN
    pkg_access.check_access(p_admin_id, 'MANAGE_USERS');
    IF p_active NOT IN ('Y','N') THEN
      RAISE_APPLICATION_ERROR(-20016, 'The active flag must be Y or N.');
    END IF;
    UPDATE users SET is_active = p_active WHERE username = p_username;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'User "' || p_username || '" does not exist.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_username || ' active flag set to ' || p_active || '.');
  END set_user_active;

  PROCEDURE reopen_request(p_admin_id IN NUMBER, p_request_id IN NUMBER, p_reason IN VARCHAR2) IS
    v_status VARCHAR2(20); v_open NUMBER;
  BEGIN
    pkg_access.check_access(p_admin_id, 'REOPEN_REQUEST');
    BEGIN
      SELECT s.status_name INTO v_status
      FROM service_requests r JOIN request_statuses s ON s.status_id = r.status_id
      WHERE r.request_id = p_request_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20011, 'Request ' || p_request_id || ' does not exist.');
    END;
    IF v_status <> 'Closed' THEN
      RAISE_APPLICATION_ERROR(-20017, 'Request ' || p_request_id || ' is not closed, so it cannot be reopened.');
    END IF;
    IF p_reason IS NULL OR LENGTH(TRIM(p_reason)) < pkg_rules.c_min_note_length THEN
      RAISE_APPLICATION_ERROR(-20014, 'A reason of at least ' ||
        pkg_rules.c_min_note_length || ' characters is required (rule R10).');
    END IF;
    SELECT status_id INTO v_open FROM request_statuses WHERE status_name = 'Open';
    pkg_ctx.g_override := TRUE;
    UPDATE service_requests
       SET status_id = v_open, closed_at = NULL,
           status_notes = SUBSTR('REOPENED: ' || TRIM(p_reason), 1, 1000)
     WHERE request_id = p_request_id;
    pkg_ctx.g_override := FALSE;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Request ' || p_request_id || ' reopened by administrator.');
  EXCEPTION WHEN OTHERS THEN
    pkg_ctx.g_override := FALSE;
    RAISE;
  END reopen_request;
END pkg_admin;
/





CREATE OR REPLACE TRIGGER trg_req_status_history
AFTER INSERT OR UPDATE OF status_id ON service_requests
FOR EACH ROW
DECLARE
  v_old NUMBER;
BEGIN
  IF INSERTING OR :OLD.status_id <> :NEW.status_id THEN
    IF INSERTING THEN
      v_old := NULL;
    ELSE
      v_old := :OLD.status_id;
    END IF;
    INSERT INTO status_history (request_id, old_status_id, new_status_id, changed_by)
    VALUES (:NEW.request_id, v_old, :NEW.status_id, pkg_ctx.g_user_id);
  END IF;
END;
/



