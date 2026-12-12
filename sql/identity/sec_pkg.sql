-- identity: who is acting, and may they do this here?

CREATE OR REPLACE PACKAGE sec_pkg AS
  SUBTYPE t_user IS app_user%ROWTYPE;

  -- Loads the acting user and checks that the account exists, is active and
  -- holds one of the given roles (comma separated). Denials are audited.
  FUNCTION require_role(p_actor_id NUMBER, p_roles VARCHAR2, p_action VARCHAR2) RETURN t_user;

  -- Raises unless the user may act on that village (leader of it, officer
  -- over its sector or district, or admin).
  PROCEDURE require_village_scope(p_user t_user, p_village_id NUMBER, p_action VARCHAR2);

  -- The account the current call is acting as (set by require_role), for
  -- the history triggers. NULL when data is changed outside the packages.
  FUNCTION current_actor RETURN NUMBER;

  -- Same check as a yes/no answer.
  FUNCTION covers_village(p_user t_user, p_village_id NUMBER) RETURN BOOLEAN;

END sec_pkg;
/

CREATE OR REPLACE PACKAGE BODY sec_pkg AS
  g_actor NUMBER;

  FUNCTION current_actor RETURN NUMBER IS
  BEGIN
    RETURN g_actor;
  END;

  FUNCTION require_role(p_actor_id NUMBER, p_roles VARCHAR2, p_action VARCHAR2) RETURN t_user IS
    v_user t_user;
  BEGIN
    BEGIN
      SELECT * INTO v_user FROM app_user WHERE user_id = p_actor_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        audit_pkg.deny(p_actor_id, p_action, NULL, err_pkg.c_unknown_user,
             'No account with id ' || NVL(TO_CHAR(p_actor_id), '(none)') || '.');
    END;
    IF v_user.is_active <> 'Y' THEN
      audit_pkg.deny(p_actor_id, p_action, NULL, err_pkg.c_inactive_user,
           'Account ' || v_user.username || ' is inactive and cannot do anything.');
    END IF;
    IF INSTR(',' || p_roles || ',', ',' || v_user.role || ',') = 0 THEN
      audit_pkg.deny(p_actor_id, p_action, NULL, err_pkg.c_role_denied,
           'Role ' || v_user.role || ' may not ' || LOWER(REPLACE(p_action, '_', ' ')) || '.');
    END IF;
    g_actor := v_user.user_id;
    RETURN v_user;
  END;

  FUNCTION covers_village(p_user t_user, p_village_id NUMBER) RETURN BOOLEAN IS
    v_sector_id   sector.sector_id%TYPE;
    v_district_id district.district_id%TYPE;
  BEGIN
    IF p_user.role = 'ADMIN' THEN
      RETURN TRUE;
    ELSIF p_user.role IN ('VILLAGE_LEADER', 'RESIDENT') THEN
      RETURN NVL(p_user.village_id = p_village_id, FALSE);
    END IF;
    SELECT s.sector_id, s.district_id INTO v_sector_id, v_district_id
      FROM village v JOIN cell c ON c.cell_id = v.cell_id JOIN sector s ON s.sector_id = c.sector_id
     WHERE v.village_id = p_village_id;
    -- An officer has either a sector or a district; the other is NULL, and a
    -- comparison with NULL is unknown, not false, so it must be ruled out explicitly.
    RETURN (p_user.sector_id IS NOT NULL AND p_user.sector_id = v_sector_id)
        OR (p_user.district_id IS NOT NULL AND p_user.district_id = v_district_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN FALSE;
  END;

  PROCEDURE require_village_scope(p_user t_user, p_village_id NUMBER, p_action VARCHAR2) IS
  BEGIN
    IF NOT NVL(covers_village(p_user, p_village_id), FALSE) THEN
      audit_pkg.deny(p_user.user_id, p_action, 'village ' || p_village_id, err_pkg.c_out_of_scope,
           'User ' || p_user.username || ' does not cover village ' || p_village_id || '.');
    END IF;
  END;
END sec_pkg;
/
