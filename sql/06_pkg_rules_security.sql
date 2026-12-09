-- 06_pkg_rules_security.sql
-- Run as RTS_IMDS.
--   pkg_rules    : every business-rule limit, in one place (change one here, recompile, done)
--   pkg_security : access check called first by every action (rule R1 + role permissions)

-- 1. Business rule constants
CREATE OR REPLACE PACKAGE pkg_rules AS
  c_max_casualties        CONSTANT NUMBER := 20;    -- R3: casualties allowed per accident
  c_unpaid_critical_limit CONSTANT NUMBER := 3;     -- R5: unpaid critical tickets before suspension
  c_high_risk_pct         CONSTANT NUMBER := 0.40;  -- prediction: risk above this raises an alert
  c_blackspot_count       CONSTANT NUMBER := 50;    -- accidents on a segment to call it a blackspot
END pkg_rules;
/

-- 2. Security package
CREATE OR REPLACE PACKAGE pkg_security AS
  -- Application user of the current action. Audit triggers read it,
  -- so history shows the real person, not the database user RTS_IMDS.
  g_app_user NUMBER;

  -- Named custom exceptions (each one has its own error code and message)
  e_inactive_user  EXCEPTION;
  e_no_permission  EXCEPTION;
  e_unknown_user   EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);
  PRAGMA EXCEPTION_INIT(e_no_permission, -20002);
  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20003);

  -- Call this first in every public procedure.
  PROCEDURE check_access (p_user_id NUMBER, p_action VARCHAR2);

  -- Helpers
  FUNCTION fn_username (p_user_id NUMBER) RETURN VARCHAR2;
  FUNCTION fn_role (p_user_id NUMBER) RETURN VARCHAR2;
  FUNCTION fn_current_user RETURN NUMBER;
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

  PROCEDURE check_access (p_user_id NUMBER, p_action VARCHAR2) IS
    l_active app_users.is_active%TYPE;
    l_role   roles.role_name%TYPE;
    l_ok     NUMBER;
  BEGIN
    -- 1. Does the user exist?
    BEGIN
      SELECT u.is_active, r.role_name INTO l_active, l_role
      FROM app_users u JOIN roles r ON r.role_id = u.role_id
      WHERE u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE e_unknown_user;
    END;

    -- 2. Rule R1: inactive accounts can do nothing
    IF l_active = 'N' THEN
      RAISE e_inactive_user;
    END IF;

    -- 3. Is this action allowed for the user's role?
    SELECT COUNT(*) INTO l_ok
    FROM role_permissions p JOIN roles r ON r.role_id = p.role_id
    WHERE r.role_name = l_role
      AND p.action_code = UPPER(p_action);

    IF l_ok = 0 THEN
      RAISE e_no_permission;
    END IF;

    -- 4. Remember who is acting, for the audit triggers
    g_app_user := p_user_id;

  EXCEPTION
    WHEN e_unknown_user THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' does not exist.');
    WHEN e_inactive_user THEN
      RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the admin.');
    WHEN e_no_permission THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role ' || l_role || ' cannot ' || UPPER(p_action) || '.');
  END check_access;

  FUNCTION fn_username (p_user_id NUMBER) RETURN VARCHAR2 IS
    l_name app_users.username%TYPE;
  BEGIN
    SELECT username INTO l_name FROM app_users WHERE user_id = p_user_id;
    RETURN l_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END fn_username;

  FUNCTION fn_role (p_user_id NUMBER) RETURN VARCHAR2 IS
    l_role roles.role_name%TYPE;
  BEGIN
    SELECT r.role_name INTO l_role
    FROM app_users u JOIN roles r ON r.role_id = u.role_id
    WHERE u.user_id = p_user_id;
    RETURN l_role;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END fn_role;

  FUNCTION fn_current_user RETURN NUMBER IS
  BEGIN
    RETURN g_app_user;
  END fn_current_user;

END pkg_security;
/

SHOW ERRORS PACKAGE BODY pkg_security