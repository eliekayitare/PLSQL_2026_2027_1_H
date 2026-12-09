-- =====================================================================
-- CourtEdge - PKG_SECURITY body
-- Run as COURTEDGE (F5), after the pkg_rules, pkg_security and pkg_audit specs.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_user_id   app_users.user_id%TYPE;     -- CourtEdge user of this session
  g_username  app_users.username%TYPE;

  PROCEDURE check_access(p_user_id IN NUMBER, p_action IN VARCHAR2) IS
    l_username app_users.username%TYPE;
    l_status   app_users.status%TYPE;
    l_role     roles.role_code%TYPE;
    l_allowed  PLS_INTEGER;
  BEGIN
    -- 1. Does the user exist?
    BEGIN
      SELECT u.username, u.status, r.role_code
      INTO   l_username, l_status, l_role
      FROM   app_users u JOIN roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_audit.log_denied(p_user_id, p_action, 'Unknown user');
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_unknown_user,
          'Unknown user id ' || NVL(TO_CHAR(p_user_id), 'NULL') || '.');
    END;

    -- 2. Is the account active? (rule R5)
    IF l_status <> 'ACTIVE' THEN
      pkg_audit.log_denied(p_user_id, p_action, 'Account ' || l_status);
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_inactive_user,
        'User ' || l_username || ': your account is ' || LOWER(l_status) ||
        '. Contact the administrator.');
    END IF;

    -- 3. Does the role allow this action? (rule R6)
    SELECT COUNT(*) INTO l_allowed
    FROM   role_permissions p JOIN roles r ON r.role_id = p.role_id
    WHERE  r.role_code = l_role
    AND    p.action_code = UPPER(p_action);

    IF l_allowed = 0 THEN
      pkg_audit.log_denied(p_user_id, p_action, 'Role ' || l_role || ' not allowed');
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_role_not_allowed,
        'User ' || l_username || ' (role ' || l_role || ') is not allowed to ' ||
        UPPER(p_action) || '.');
    END IF;

    -- 4. Remember who is acting (used by triggers and PKG_AUDIT)
    g_user_id  := p_user_id;
    g_username := l_username;
  END check_access;

  PROCEDURE check_coach_team(p_user_id IN NUMBER, p_team_id IN NUMBER) IS
    l_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO l_count
    FROM   coach_teams
    WHERE  user_id = p_user_id AND team_id = p_team_id;

    IF l_count = 0 THEN
      pkg_audit.log_denied(p_user_id, 'RECORD_EVALUATION', 'Not assigned to team ' || p_team_id);
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_not_assigned,
        'You are not assigned to team ' || p_team_id ||
        '. Coaches may only evaluate their own teams.');
    END IF;
  END check_coach_team;

  FUNCTION has_permission(p_user_id IN NUMBER, p_action IN VARCHAR2) RETURN BOOLEAN IS
    l_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO l_count
    FROM   app_users u
    JOIN   role_permissions p ON p.role_id = u.role_id
    WHERE  u.user_id = p_user_id
    AND    u.status = 'ACTIVE'
    AND    p.action_code = UPPER(p_action);
    RETURN l_count > 0;
  END has_permission;

  FUNCTION current_user_id RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END current_user_id;

  FUNCTION current_user_name RETURN VARCHAR2 IS
  BEGIN
    RETURN g_username;
  END current_user_name;

END pkg_security;
/
