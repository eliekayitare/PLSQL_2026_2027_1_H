-- =====================================================================
-- CourtEdge - PKG_ADMIN body
-- Run as COURTEDGE (F5), after pkg_admin.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  -- Returns the role id, or raises ORA-20016 for an unknown role code
  FUNCTION role_id_of(p_role_code IN VARCHAR2) RETURN NUMBER IS
    l_id roles.role_id%TYPE;
  BEGIN
    SELECT role_id INTO l_id FROM roles WHERE role_code = UPPER(p_role_code);
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Unknown role ' || p_role_code || '. Use ADMIN, COACH, SCOUT or MANAGER.');
  END role_id_of;

  -- Raises ORA-20011 if the user does not exist; returns the username
  FUNCTION username_of(p_user_id IN NUMBER) RETURN VARCHAR2 IS
    l_name app_users.username%TYPE;
  BEGIN
    SELECT username INTO l_name FROM app_users WHERE user_id = p_user_id;
    RETURN l_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        'User ' || p_user_id || ' does not exist.');
  END username_of;

  PROCEDURE create_user(p_admin_id  IN NUMBER,
                        p_username  IN VARCHAR2,
                        p_full_name IN VARCHAR2,
                        p_role_code IN VARCHAR2,
                        p_email     IN VARCHAR2 DEFAULT NULL) IS
    l_id      app_users.user_id%TYPE;
    l_role_id roles.role_id%TYPE;
  BEGIN
    pkg_security.check_access(p_admin_id, 'MANAGE_USERS');

    IF TRIM(p_username) IS NULL OR TRIM(p_full_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input, 'Username and full name are required.');
    END IF;

    -- A private package function cannot be called inside SQL, so look it up first
    l_role_id := role_id_of(p_role_code);

    INSERT INTO app_users (username, full_name, email, role_id, status)
    VALUES (LOWER(TRIM(p_username)), TRIM(p_full_name), p_email, l_role_id, 'ACTIVE')
    RETURNING user_id INTO l_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(TRIM(p_username)) || ' created with id ' || l_id ||
                         ' and role ' || UPPER(p_role_code) || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Username ' || LOWER(TRIM(p_username)) || ' is already taken.');
  END create_user;

  PROCEDURE set_user_status(p_admin_id IN NUMBER,
                            p_user_id  IN NUMBER,
                            p_status   IN VARCHAR2) IS
    l_name app_users.username%TYPE;
  BEGIN
    pkg_security.check_access(p_admin_id, 'MANAGE_USERS');
    l_name := username_of(p_user_id);

    IF UPPER(p_status) NOT IN ('ACTIVE', 'INACTIVE', 'SUSPENDED') OR p_status IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Status must be ACTIVE, INACTIVE or SUSPENDED.');
    END IF;

    IF p_user_id = p_admin_id AND UPPER(p_status) <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'You cannot deactivate your own account.');
    END IF;

    UPDATE app_users
    SET    status = UPPER(p_status), status_changed_at = SYSTIMESTAMP
    WHERE  user_id = p_user_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || l_name || ' is now ' || UPPER(p_status) || '.');
  END set_user_status;

  PROCEDURE assign_role(p_admin_id  IN NUMBER,
                        p_user_id   IN NUMBER,
                        p_role_code IN VARCHAR2) IS
    l_name    app_users.username%TYPE;
    l_role_id roles.role_id%TYPE;
  BEGIN
    pkg_security.check_access(p_admin_id, 'MANAGE_USERS');
    l_name := username_of(p_user_id);

    IF p_user_id = p_admin_id THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'You cannot change your own role.');
    END IF;

    l_role_id := role_id_of(p_role_code);
    UPDATE app_users SET role_id = l_role_id WHERE user_id = p_user_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || l_name || ' now has role ' || UPPER(p_role_code) || '.');
  END assign_role;

  PROCEDURE assign_coach_team(p_admin_id IN NUMBER,
                              p_coach_id IN NUMBER,
                              p_team_id  IN NUMBER) IS
    l_name  app_users.username%TYPE;
    l_role  roles.role_code%TYPE;
    l_count PLS_INTEGER;
  BEGIN
    pkg_security.check_access(p_admin_id, 'MANAGE_USERS');
    l_name := username_of(p_coach_id);

    SELECT r.role_code INTO l_role
    FROM   app_users u JOIN roles r ON r.role_id = u.role_id
    WHERE  u.user_id = p_coach_id;
    IF l_role <> 'COACH' THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'User ' || l_name || ' is a ' || l_role || ', not a coach.');
    END IF;

    SELECT COUNT(*) INTO l_count FROM teams WHERE team_id = p_team_id;
    IF l_count = 0 THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        'Team ' || p_team_id || ' does not exist.');
    END IF;

    INSERT INTO coach_teams (user_id, team_id) VALUES (p_coach_id, p_team_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Coach ' || l_name || ' may now evaluate team ' || p_team_id || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      DBMS_OUTPUT.PUT_LINE('Coach ' || l_name || ' was already assigned to team ' || p_team_id || '.');
  END assign_coach_team;

END pkg_admin;
/
