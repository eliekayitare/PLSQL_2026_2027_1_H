/* Task 12: Create the rules package and the access-check package.
   I put every rule limit in one place, pkg_rules, so a rule can be
   changed with one line during the demo. In pkg_access I write the
   access check that every action will call first. It looks up the
   user, stops the action if the account does not exist or is
   inactive (rule R1), and stops it if the user's role does not have
   that action in role_permissions (rule R2). Each failure raises my
   own error message instead of a raw Oracle error. */

CREATE OR REPLACE PACKAGE pkg_rules AS
  c_min_quantity         CONSTANT NUMBER := 1;
  c_min_price            CONSTANT NUMBER := 0.01;
  c_large_refund_amount  CONSTANT NUMBER := 500;
  c_high_return_rate_pct CONSTANT NUMBER := 30;
END pkg_rules;
/

CREATE OR REPLACE PACKAGE pkg_access AS
  PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2);
  FUNCTION  get_username (p_user_id IN NUMBER) RETURN VARCHAR2;
END pkg_access;
/

CREATE OR REPLACE PACKAGE BODY pkg_access AS

  PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2) IS
    v_active    app_users.is_active%TYPE;
    v_role_id   app_users.role_id%TYPE;
    v_role_name roles.role_name%TYPE;
    v_count     NUMBER;
  BEGIN
    SELECT u.is_active, u.role_id, r.role_name
      INTO v_active, v_role_id, v_role_name
      FROM app_users u
      JOIN roles r ON r.role_id = u.role_id
     WHERE u.user_id = p_user_id;

    IF v_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20002,
        'Your account is inactive. Contact the admin (rule R1)');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM role_permissions
     WHERE role_id = v_role_id AND action_name = p_action;

    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20010,
        'Role ' || v_role_name || ' cannot ' || p_action || ' (rule R2)');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001,
        'User ' || p_user_id || ' does not exist (rule R2)');
  END check_access;

  FUNCTION get_username (p_user_id IN NUMBER) RETURN VARCHAR2 IS
    v_name app_users.username%TYPE;
  BEGIN
    SELECT username INTO v_name FROM app_users WHERE user_id = p_user_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END get_username;

END pkg_access;
/

