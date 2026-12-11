-- Phase 4: security package (run as CROPINS)
-- Every action procedure calls these checks first:
--   check_access       -> account exists, is ACTIVE, role is allowed
--   check_farmer_scope -> farmers see only themselves, managers only their cooperative
-- Every refused attempt is written to AUDIT_LOG as 'DENIED' (autonomous transaction,
-- so the log row survives even when the calling action is rolled back).
-- Error codes: -20101 unknown user, -20102 inactive, -20103 role denied, -20104 scope denied

CREATE OR REPLACE PACKAGE auth_pkg AS
  e_unknown_user  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20101);
  e_inactive_user EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_inactive_user, -20102);
  e_role_denied   EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_role_denied,   -20103);
  e_scope_denied  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_scope_denied,  -20104);

  -- p_allowed_roles is a comma list, e.g. 'ADMIN,UNDERWRITER'
  PROCEDURE check_access (p_username IN VARCHAR2, p_allowed_roles IN VARCHAR2,
                          p_user_id OUT NUMBER, p_role OUT VARCHAR2);

  PROCEDURE check_farmer_scope (p_username IN VARCHAR2, p_farmer_id IN NUMBER);
END auth_pkg;
/

CREATE OR REPLACE PACKAGE BODY auth_pkg AS

  PROCEDURE log_denied (p_username VARCHAR2, p_reason VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, new_value, changed_by)
    VALUES ('ACCESS', NULL, 'DENIED', SUBSTR(p_reason, 1, 1000),
            SUBSTR(NVL(p_username, '(none)'), 1, 100));
    COMMIT;
  END log_denied;

  PROCEDURE check_access (p_username IN VARCHAR2, p_allowed_roles IN VARCHAR2,
                          p_user_id OUT NUMBER, p_role OUT VARCHAR2) IS
    v_active user_account.is_active%TYPE;
    v_msg    VARCHAR2(300);
  BEGIN
    BEGIN
      SELECT u.user_id, r.role_name, u.is_active
        INTO p_user_id, p_role, v_active
        FROM user_account u JOIN role r ON r.role_id = u.role_id
       WHERE u.username = p_username;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_msg := 'Unknown user: ' || NVL(p_username, '(none)');
        log_denied(p_username, v_msg);
        RAISE_APPLICATION_ERROR(-20101, v_msg);
    END;

    IF v_active <> 'Y' THEN
      v_msg := 'Account ' || p_username || ' is inactive: no action is allowed.';
      log_denied(p_username, v_msg);
      RAISE_APPLICATION_ERROR(-20102, v_msg);
    END IF;

    IF INSTR(',' || p_allowed_roles || ',', ',' || p_role || ',') = 0 THEN
      v_msg := 'Role ' || p_role || ' is not allowed to do this. Allowed roles: ' || p_allowed_roles;
      log_denied(p_username, v_msg);
      RAISE_APPLICATION_ERROR(-20103, v_msg);
    END IF;
  END check_access;

  PROCEDURE check_farmer_scope (p_username IN VARCHAR2, p_farmer_id IN NUMBER) IS
    v_role   role.role_name%TYPE;
    v_own    user_account.farmer_id%TYPE;
    v_coop   user_account.cooperative_id%TYPE;
    v_fcoop  farmer.cooperative_id%TYPE;
    v_msg    VARCHAR2(300);
  BEGIN
    SELECT r.role_name, u.farmer_id, u.cooperative_id
      INTO v_role, v_own, v_coop
      FROM user_account u JOIN role r ON r.role_id = u.role_id
     WHERE u.username = p_username;

    IF v_role = 'FARMER' THEN
      IF NVL(v_own, -1) <> p_farmer_id THEN
        v_msg := 'A farmer can only access their own data.';
        log_denied(p_username, v_msg);
        RAISE_APPLICATION_ERROR(-20104, v_msg);
      END IF;
    ELSIF v_role = 'MANAGER' THEN
      SELECT cooperative_id INTO v_fcoop FROM farmer WHERE farmer_id = p_farmer_id;
      IF NVL(v_coop, -1) <> v_fcoop THEN
        v_msg := 'A manager can only access farmers of their own cooperative.';
        log_denied(p_username, v_msg);
        RAISE_APPLICATION_ERROR(-20104, v_msg);
      END IF;
    END IF;
    -- underwriter, claims officer and admin are not limited by this check
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20101, 'Unknown user or farmer.');
  END check_farmer_scope;

END auth_pkg;
/

SHOW ERRORS PACKAGE BODY auth_pkg
