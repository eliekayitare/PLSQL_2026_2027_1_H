-- =====================================================================
-- 07_staff_pkg_and_secure_wrappers.sql
-- Inspector notes, admin audit view, and admin-only wrappers
-- for the prediction and the data load. Run as FOOD_ADMIN.
-- (Needs 06_prediction.sql first: run_prediction_secure calls prediction_pkg.)
-- =====================================================================

CREATE OR REPLACE PACKAGE staff_pkg AS
  e_user_not_found EXCEPTION;
  e_user_inactive  EXCEPTION;
  e_not_allowed    EXCEPTION;
  e_note_required  EXCEPTION;
  e_not_found      EXCEPTION;

  PROCEDURE add_inspection_note (p_user IN VARCHAR2, p_barcode IN VARCHAR2, p_note IN VARCHAR2);
  PROCEDURE view_audit (p_admin IN VARCHAR2, p_rows IN NUMBER DEFAULT 10);
END staff_pkg;
/

CREATE OR REPLACE PACKAGE BODY staff_pkg AS

  FUNCTION check_role (p_username IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER IS
    v_id users.user_id%TYPE; v_active users.is_active%TYPE; v_role roles.role_name%TYPE;
  BEGIN
    BEGIN
      SELECT u.user_id, u.is_active, r.role_name INTO v_id, v_active, v_role
      FROM users u JOIN roles r ON r.role_id = u.role_id
      WHERE u.username = p_username;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE e_user_not_found;
    END;
    IF v_active <> 'Y' THEN
      RAISE e_user_inactive;
    END IF;
    IF v_role <> p_role THEN
      RAISE e_not_allowed;
    END IF;
    RETURN v_id;
  END check_role;

  PROCEDURE show_error (p_msg IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || p_msg);
  END show_error;

  -- Inspector adds a note to a product
  PROCEDURE add_inspection_note (p_user IN VARCHAR2, p_barcode IN VARCHAR2, p_note IN VARCHAR2) IS
    v_uid NUMBER; v_pid NUMBER;
  BEGIN
    v_uid := check_role(p_user, 'INSPECTOR');
    IF p_note IS NULL OR TRIM(p_note) IS NULL THEN
      RAISE e_note_required;
    END IF;
    BEGIN
      SELECT product_id INTO v_pid FROM products WHERE barcode = p_barcode;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE e_not_found;
    END;
    INSERT INTO inspection_notes (product_id, inspector_id, note_text)
    VALUES (v_pid, v_uid, p_note);
    INSERT INTO audit_log (user_id, action, details)
    VALUES (v_uid, 'INSPECTION_NOTE', p_barcode);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Inspection note saved for product ' || p_barcode || '.');
  EXCEPTION
    WHEN e_user_not_found THEN show_error('User not found.');
    WHEN e_user_inactive  THEN show_error('Your account is inactive. No action is allowed.');
    WHEN e_not_allowed    THEN show_error('Your role is not allowed to do this action.');
    WHEN e_note_required  THEN show_error('The note cannot be empty.');
    WHEN e_not_found      THEN show_error('Product not found.');
  END add_inspection_note;

  -- Admin reads the latest audit history
  PROCEDURE view_audit (p_admin IN VARCHAR2, p_rows IN NUMBER DEFAULT 10) IS
    v_uid NUMBER;
  BEGIN
    v_uid := check_role(p_admin, 'ADMIN');
    DBMS_OUTPUT.PUT_LINE('--- Last ' || p_rows || ' audit entries ---');
    FOR r IN (SELECT TO_CHAR(a.action_time,'YYYY-MM-DD HH24:MI') AS at_time,
                     NVL(u.username,'system') AS who, a.action, a.details
              FROM audit_log a LEFT JOIN users u ON u.user_id = a.user_id
              ORDER BY a.log_id DESC
              FETCH FIRST p_rows ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(r.at_time || ' | ' || RPAD(r.who, 11) || ' | '
                           || RPAD(r.action, 16) || ' | ' || r.details);
    END LOOP;
    INSERT INTO audit_log (user_id, action, details)
    VALUES (v_uid, 'AUDIT_VIEWED', 'rows=' || p_rows);
    COMMIT;
  EXCEPTION
    WHEN e_user_not_found THEN show_error('User not found.');
    WHEN e_user_inactive  THEN show_error('Your account is inactive. No action is allowed.');
    WHEN e_not_allowed    THEN show_error('Your role is not allowed to do this action.');
  END view_audit;

END staff_pkg;
/

-- Admin-only wrapper: refresh the prediction
CREATE OR REPLACE PROCEDURE run_prediction_secure (p_admin IN VARCHAR2) IS
  v_role   roles.role_name%TYPE;
  v_active users.is_active%TYPE;
  v_uid    users.user_id%TYPE;
BEGIN
  SELECT u.user_id, r.role_name, u.is_active INTO v_uid, v_role, v_active
  FROM users u JOIN roles r ON r.role_id = u.role_id
  WHERE u.username = p_admin;

  IF v_active <> 'Y' THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: Your account is inactive. No action is allowed.');
  ELSIF v_role <> 'ADMIN' THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: Your role is not allowed to do this action.');
  ELSE
    prediction_pkg.run_prediction;
    INSERT INTO audit_log (user_id, action, details)
    VALUES (v_uid, 'PREDICTION_RUN', 'forecast refreshed');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Prediction refreshed.');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: User not found.');
END;
/

-- Admin-only wrapper: reload staging into the clean tables (wipes loaded data!)
CREATE OR REPLACE PROCEDURE run_load_secure (p_admin IN VARCHAR2) IS
  v_role   roles.role_name%TYPE;
  v_active users.is_active%TYPE;
  v_uid    users.user_id%TYPE;
BEGIN
  SELECT u.user_id, r.role_name, u.is_active INTO v_uid, v_role, v_active
  FROM users u JOIN roles r ON r.role_id = u.role_id
  WHERE u.username = p_admin;

  IF v_active <> 'Y' THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: Your account is inactive. No action is allowed.');
  ELSIF v_role <> 'ADMIN' THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: Your role is not allowed to do this action.');
  ELSE
    data_load_pkg.run_all;
    INSERT INTO audit_log (user_id, action, details)
    VALUES (v_uid, 'DATA_RELOAD', 'staging reloaded into clean tables');
    COMMIT;
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('ERROR: User not found.');
END;
/