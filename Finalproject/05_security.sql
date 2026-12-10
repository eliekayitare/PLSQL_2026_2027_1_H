-- =====================================================================
-- ACCESS CONTROL (users, roles, login, activation, audit)
-- Run as wpdx_app with Run Script (F5). Safe to run more than once.
-- =====================================================================

-- ---------- 1. Table changes ----------
-- New accounts start INACTIVE: only an admin can switch them on.
ALTER TABLE app_user MODIFY (is_active DEFAULT 'N');

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE app_user ADD (password_hash VARCHAR2(64))';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1430 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE app_user ADD (activated_by NUMBER REFERENCES app_user(user_id))';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1430 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE app_user ADD (activated_at DATE)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -1430 THEN RAISE; END IF;
END;
/

-- ---------- 2. The four roles ----------
INSERT INTO app_role (role_name, description)
SELECT v.n, v.d FROM (
  SELECT 'ADMIN' n,            'Manages users: activates accounts, assigns roles' d FROM dual UNION ALL
  SELECT 'DISTRICT_OFFICER',   'Assigns technicians, approves work, sets priorities in own district' FROM dual UNION ALL
  SELECT 'TECHNICIAN',         'Views assigned tasks and reports work done' FROM dual UNION ALL
  SELECT 'REPORTER',           'Community member: reports faults and views own cases' FROM dual
) v
WHERE NOT EXISTS (SELECT 1 FROM app_role r WHERE r.role_name = v.n);
COMMIT;

-- ---------- 3. Package specification ----------
CREATE OR REPLACE PACKAGE pkg_security AS
  e_not_logged_in  EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_logged_in,  -20101);
  e_inactive_user  EXCEPTION; PRAGMA EXCEPTION_INIT(e_inactive_user,  -20102);
  e_not_authorized EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_authorized, -20103);
  e_bad_login      EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_login,      -20104);
  e_invalid_input  EXCEPTION; PRAGMA EXCEPTION_INIT(e_invalid_input,  -20105);

  PROCEDURE login(p_username VARCHAR2, p_password VARCHAR2);
  PROCEDURE logout;

  FUNCTION  who          RETURN VARCHAR2;
  FUNCTION  get_user_id  RETURN NUMBER;
  FUNCTION  get_role     RETURN VARCHAR2;
  FUNCTION  get_district RETURN NUMBER;

  PROCEDURE require_login;
  PROCEDURE require_role(p_allowed VARCHAR2);

  PROCEDURE register_user(p_username VARCHAR2, p_full_name VARCHAR2,
                          p_email VARCHAR2, p_password VARCHAR2,
                          p_district_id NUMBER DEFAULT NULL);
  PROCEDURE activate_user(p_username VARCHAR2);
  PROCEDURE deactivate_user(p_username VARCHAR2);
  PROCEDURE assign_role(p_username VARCHAR2, p_role_name VARCHAR2,
                        p_district_id NUMBER DEFAULT NULL);
END pkg_security;
/

-- ---------- 4. Package body ----------
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_user_id  NUMBER;
  g_username VARCHAR2(50);

  -- STANDARD_HASH is a SQL function, so it must be called through a query.
  FUNCTION hash_pw(p_user VARCHAR2, p_pw VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(64);
  BEGIN
    SELECT RAWTOHEX(STANDARD_HASH(LOWER(TRIM(p_user)) || ':' || p_pw, 'SHA256'))
    INTO   v FROM dual;
    RETURN v;
  END hash_pw;

  FUNCTION get_uid(p_username VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT user_id INTO v FROM app_user WHERE username = LOWER(TRIM(p_username));
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20105, 'User not found: ' || p_username);
  END get_uid;

  FUNCTION who RETURN VARCHAR2 IS
  BEGIN
    -- no query on purpose: triggers on app_user call this function
    RETURN NVL(g_username, SYS_CONTEXT('USERENV', 'SESSION_USER'));
  END who;

  FUNCTION get_user_id RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END get_user_id;

  FUNCTION get_role RETURN VARCHAR2 IS
    v VARCHAR2(30);
  BEGIN
    IF g_user_id IS NULL THEN RETURN NULL; END IF;
    SELECT r.role_name INTO v
    FROM   app_user u JOIN app_role r ON r.role_id = u.role_id
    WHERE  u.user_id = g_user_id;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN NULL;
  END get_role;

  FUNCTION get_district RETURN NUMBER IS
    v NUMBER;
  BEGIN
    IF g_user_id IS NULL THEN RETURN NULL; END IF;
    SELECT district_id INTO v FROM app_user WHERE user_id = g_user_id;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN NULL;
  END get_district;

  PROCEDURE login(p_username VARCHAR2, p_password VARCHAR2) IS
    v app_user%ROWTYPE;
  BEGIN
    g_user_id := NULL; g_username := NULL;
    BEGIN
      SELECT * INTO v FROM app_user WHERE username = LOWER(TRIM(p_username));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20104, 'Invalid username or password.');
    END;
    -- same message for "no such user" and "wrong password" (do not leak which)
    IF v.password_hash IS NULL OR v.password_hash <> hash_pw(v.username, p_password) THEN
      RAISE_APPLICATION_ERROR(-20104, 'Invalid username or password.');
    END IF;
    IF v.is_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20102,
        'Your account is not active. An administrator must activate it first.');
    END IF;
    g_user_id  := v.user_id;
    g_username := v.username;
    DBMS_OUTPUT.PUT_LINE('Logged in as ' || v.username || ' (' || get_role || ')');
  END login;

  PROCEDURE logout IS
  BEGIN
    g_user_id := NULL; g_username := NULL;
    DBMS_OUTPUT.PUT_LINE('Logged out.');
  END logout;

  -- Called at the start of EVERY action. Re-reads is_active, so an account
  -- an admin deactivates is blocked immediately, even mid-session.
  PROCEDURE require_login IS
    v_active CHAR(1);
  BEGIN
    IF g_user_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20101,
        'Not logged in. Call pkg_security.login(username, password) first.');
    END IF;
    SELECT is_active INTO v_active FROM app_user WHERE user_id = g_user_id;
    IF v_active <> 'Y' THEN
      g_user_id := NULL; g_username := NULL;
      RAISE_APPLICATION_ERROR(-20102,
        'Your account is not active. All actions are blocked.');
    END IF;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    g_user_id := NULL; g_username := NULL;
    RAISE_APPLICATION_ERROR(-20101, 'This user no longer exists. Log in again.');
  END require_login;

  PROCEDURE require_role(p_allowed VARCHAR2) IS
    v_role VARCHAR2(30);
  BEGIN
    require_login;
    v_role := get_role;
    IF INSTR(',' || UPPER(REPLACE(p_allowed, ' ')) || ',', ',' || v_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20103,
        'Action not allowed for role ' || v_role || '. Allowed role(s): ' || p_allowed);
    END IF;
  END require_role;

  -- Anyone may register, but only as REPORTER and only INACTIVE.
  PROCEDURE register_user(p_username VARCHAR2, p_full_name VARCHAR2,
                          p_email VARCHAR2, p_password VARCHAR2,
                          p_district_id NUMBER DEFAULT NULL) IS
    v_user    VARCHAR2(50) := LOWER(TRIM(p_username));
    v_role_id NUMBER;
    v_count   NUMBER;
    v_hash    VARCHAR2(64);
  BEGIN
    IF v_user IS NULL OR LENGTH(v_user) < 3 THEN
      RAISE_APPLICATION_ERROR(-20105, 'Username must have at least 3 characters.');
    END IF;
    IF TRIM(p_full_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20105, 'Full name is required.');
    END IF;
    IF p_password IS NULL OR LENGTH(p_password) < 8 THEN
      RAISE_APPLICATION_ERROR(-20105, 'Password must have at least 8 characters.');
    END IF;
    IF p_district_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v_count FROM district WHERE district_id = p_district_id;
      IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20105, 'District not found: ' || p_district_id);
      END IF;
    END IF;

    SELECT role_id INTO v_role_id FROM app_role WHERE role_name = 'REPORTER';
    v_hash := hash_pw(v_user, p_password);

    INSERT INTO app_user (username, full_name, email, role_id, district_id,
                          is_active, password_hash)
    VALUES (v_user, TRIM(p_full_name), p_email, v_role_id, p_district_id,
            'N', v_hash);

    DBMS_OUTPUT.PUT_LINE('Account "' || v_user || '" created as REPORTER. '
      || 'It stays inactive until an administrator activates it.');
  EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
    RAISE_APPLICATION_ERROR(-20105, 'Username already taken: ' || v_user);
  END register_user;

  -- ONLY the admin activates accounts.
  PROCEDURE activate_user(p_username VARCHAR2) IS
    v_uid NUMBER;
    v_active CHAR(1);
  BEGIN
    require_role('ADMIN');
    v_uid := get_uid(p_username);
    SELECT is_active INTO v_active FROM app_user WHERE user_id = v_uid;
    IF v_active = 'Y' THEN
      DBMS_OUTPUT.PUT_LINE('Account "' || LOWER(TRIM(p_username)) || '" is already active.');
      RETURN;
    END IF;
    UPDATE app_user
    SET    is_active = 'Y', activated_by = g_user_id, activated_at = SYSDATE
    WHERE  user_id = v_uid;
    DBMS_OUTPUT.PUT_LINE('Account "' || LOWER(TRIM(p_username)) || '" activated by ' || g_username || '.');
  END activate_user;

  PROCEDURE deactivate_user(p_username VARCHAR2) IS
    v_uid NUMBER;
  BEGIN
    require_role('ADMIN');
    v_uid := get_uid(p_username);
    IF v_uid = g_user_id THEN
      RAISE_APPLICATION_ERROR(-20105, 'You cannot deactivate your own account.');
    END IF;
    UPDATE app_user SET is_active = 'N' WHERE user_id = v_uid;
    DBMS_OUTPUT.PUT_LINE('Account "' || LOWER(TRIM(p_username)) || '" deactivated.');
  END deactivate_user;

  PROCEDURE assign_role(p_username VARCHAR2, p_role_name VARCHAR2,
                        p_district_id NUMBER DEFAULT NULL) IS
    v_uid     NUMBER;
    v_role_id NUMBER;
    v_role    VARCHAR2(30) := UPPER(TRIM(p_role_name));
    v_count   NUMBER;
  BEGIN
    require_role('ADMIN');
    v_uid := get_uid(p_username);

    BEGIN
      SELECT role_id INTO v_role_id FROM app_role WHERE role_name = v_role;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20105, 'Unknown role: ' || p_role_name ||
        '. Valid roles: ADMIN, DISTRICT_OFFICER, TECHNICIAN, REPORTER.');
    END;

    IF v_uid = g_user_id AND v_role <> 'ADMIN' THEN
      RAISE_APPLICATION_ERROR(-20105, 'You cannot remove your own admin role.');
    END IF;

    -- officers and technicians work inside one district
    IF v_role IN ('DISTRICT_OFFICER', 'TECHNICIAN') THEN
      IF p_district_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20105, 'A district is required for role ' || v_role || '.');
      END IF;
      SELECT COUNT(*) INTO v_count FROM district WHERE district_id = p_district_id;
      IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20105, 'District not found: ' || p_district_id);
      END IF;
    END IF;

    UPDATE app_user
    SET    role_id = v_role_id,
           district_id = CASE WHEN v_role = 'ADMIN' THEN NULL
                              WHEN p_district_id IS NOT NULL THEN p_district_id
                              ELSE district_id END
    WHERE  user_id = v_uid;
    DBMS_OUTPUT.PUT_LINE('"' || LOWER(TRIM(p_username)) || '" is now ' || v_role || '.');
  END assign_role;

END pkg_security;
/

-- ---------- 5. History: every change to a user is recorded ----------
-- The password hash is deliberately NOT written to the log.
CREATE OR REPLACE TRIGGER trg_app_user_audit
AFTER INSERT OR UPDATE OR DELETE ON app_user
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF INSERTING THEN v_action := 'INSERT';
  ELSIF UPDATING THEN v_action := 'UPDATE';
  ELSE v_action := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    v_old := 'role_id=' || :OLD.role_id || ';district_id=' || :OLD.district_id
          || ';active=' || :OLD.is_active;
  END IF;
  IF NOT DELETING THEN
    v_new := 'role_id=' || :NEW.role_id || ';district_id=' || :NEW.district_id
          || ';active=' || :NEW.is_active;
  END IF;

  INSERT INTO audit_log (table_name, record_key, action, old_value, new_value, changed_by)
  VALUES ('APP_USER', NVL(:NEW.username, :OLD.username), v_action, v_old, v_new,
          pkg_security.who);
END;
/

-- ---------- 6. First admin (already active, so someone can activate the rest) ----------
-- Login:  username admin   password Admin#2026   (change it after your first login)
INSERT INTO app_user (username, full_name, email, role_id, is_active, password_hash)
SELECT 'admin', 'System Administrator', 'admin@example.org', r.role_id, 'Y',
       RAWTOHEX(STANDARD_HASH('admin:Admin#2026', 'SHA256'))
FROM   app_role r
WHERE  r.role_name = 'ADMIN'
AND    NOT EXISTS (SELECT 1 FROM app_user WHERE username = 'admin');
COMMIT;