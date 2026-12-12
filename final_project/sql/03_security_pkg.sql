-- Run under the schema owner. The owner needs CREATE ANY CONTEXT to create
-- this trusted session context (ask the Oracle DBA once, then run this file).
CREATE OR REPLACE PACKAGE cyber_security_pkg AUTHID DEFINER AS
  PROCEDURE bootstrap_admin(p_username VARCHAR2, p_password VARCHAR2);
  PROCEDURE login(p_username VARCHAR2, p_password VARCHAR2);
  PROCEDURE login_read_only(p_username VARCHAR2, p_password VARCHAR2);
  PROCEDURE logout;
  FUNCTION current_user_id RETURN NUMBER;
  FUNCTION current_username RETURN VARCHAR2;
  PROCEDURE require_role(p_role_code VARCHAR2);
  PROCEDURE require_any_role(p_role_1 VARCHAR2, p_role_2 VARCHAR2 DEFAULT NULL,
                             p_role_3 VARCHAR2 DEFAULT NULL, p_role_4 VARCHAR2 DEFAULT NULL,
                             p_role_5 VARCHAR2 DEFAULT NULL);
  FUNCTION assert_report_access RETURN NUMBER;
  FUNCTION assert_investigation_access RETURN NUMBER;
  PROCEDURE set_status_change_reason(p_reason VARCHAR2);
  PROCEDURE clear_status_change_reason;
  PROCEDURE register_user(p_username VARCHAR2, p_password VARCHAR2, p_role_code VARCHAR2);
  PROCEDURE assign_role(p_user_id NUMBER, p_role_code VARCHAR2);
  PROCEDURE revoke_role(p_user_id NUMBER, p_role_code VARCHAR2);
  PROCEDURE set_user_active(p_user_id NUMBER, p_active_flag CHAR);
END cyber_security_pkg;
/

CREATE OR REPLACE PACKAGE BODY cyber_security_pkg AS
  FUNCTION hash_password(p_salt VARCHAR2, p_password VARCHAR2) RETURN VARCHAR2 IS
    l_hash VARCHAR2(64);
  BEGIN
    SELECT LOWER(RAWTOHEX(STANDARD_HASH(p_salt||':'||p_password, 'SHA256')))
      INTO l_hash FROM dual;
    RETURN l_hash;
  END;

  PROCEDURE write_action(p_code VARCHAR2, p_object_type VARCHAR2,
                         p_object_key VARCHAR2, p_details VARCHAR2) IS
  BEGIN
    INSERT INTO user_action_history(actor_user_id, action_code, object_type, object_key, details)
    VALUES (current_user_id, p_code, p_object_type, p_object_key, p_details);
  END;

  FUNCTION current_user_id RETURN NUMBER IS
    l_value VARCHAR2(80) := SYS_CONTEXT('CYBER_CTX','ACTOR_ID');
    l_active CHAR(1);
  BEGIN
    IF l_value IS NULL THEN
      RAISE_APPLICATION_ERROR(-20041, 'Please log in through CYBER_SECURITY_PKG.LOGIN before taking an action.');
    END IF;
    BEGIN
      SELECT active_flag INTO l_active FROM app_users WHERE user_id=TO_NUMBER(l_value);
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20041, 'The signed-in account no longer exists. Please log in again.');
    END;
    IF l_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20042, 'This account is inactive. Contact a system administrator.');
    END IF;
    RETURN TO_NUMBER(l_value);
  END;

  FUNCTION current_username RETURN VARCHAR2 IS
    l_name app_users.username%TYPE;
  BEGIN
    SELECT username INTO l_name FROM app_users WHERE user_id=current_user_id;
    RETURN l_name;
  END;

  PROCEDURE require_role(p_role_code VARCHAR2) IS
    l_actor NUMBER := current_user_id;
    l_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO l_count
      FROM user_role_assignments a
      JOIN app_roles r ON r.role_id=a.role_id
     WHERE a.user_id=l_actor AND r.role_code=UPPER(TRIM(p_role_code)) AND r.active_flag='Y';
    IF l_count=0 THEN
      RAISE_APPLICATION_ERROR(-20043, 'Action denied. Required role: '||UPPER(TRIM(p_role_code))||'.');
    END IF;
  END;

  PROCEDURE require_any_role(p_role_1 VARCHAR2, p_role_2 VARCHAR2 DEFAULT NULL,
                             p_role_3 VARCHAR2 DEFAULT NULL, p_role_4 VARCHAR2 DEFAULT NULL,
                             p_role_5 VARCHAR2 DEFAULT NULL) IS
    l_actor NUMBER := current_user_id;
    l_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO l_count
      FROM user_role_assignments a
      JOIN app_roles r ON r.role_id=a.role_id
     WHERE a.user_id=l_actor AND r.active_flag='Y'
       AND r.role_code IN (UPPER(TRIM(p_role_1)), UPPER(TRIM(p_role_2)),
                           UPPER(TRIM(p_role_3)), UPPER(TRIM(p_role_4)),
                           UPPER(TRIM(p_role_5)));
    IF l_count=0 THEN
      RAISE_APPLICATION_ERROR(-20043, 'Action denied. Your active account does not have a required role.');
    END IF;
  END;

  FUNCTION assert_report_access RETURN NUMBER IS
  BEGIN
    require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DECISION_MAKER','DATA_IMPORTER');
    RETURN 1;
  END;

  FUNCTION assert_investigation_access RETURN NUMBER IS
  BEGIN
    require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    RETURN 1;
  END;

  PROCEDURE set_status_change_reason(p_reason VARCHAR2) IS
  BEGIN
    require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20061,'A reason is required when changing incident status.');
    END IF;
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON',SUBSTR(TRIM(p_reason),1,900));
  END;

  PROCEDURE clear_status_change_reason IS
  BEGIN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON',NULL);
  END;

  PROCEDURE logout IS
  BEGIN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','ACTOR_ID',NULL);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','USERNAME',NULL);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON',NULL);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','BOOTSTRAP',NULL);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
  END;

  PROCEDURE login(p_username VARCHAR2, p_password VARCHAR2) IS
    l_uid NUMBER;
  BEGIN
    SAVEPOINT sp_application_login;
    login_read_only(p_username,p_password);
    require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DATA_IMPORTER','DECISION_MAKER');
    l_uid := current_user_id;
    UPDATE app_users SET last_login_at=SYSTIMESTAMP WHERE user_id=l_uid;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (l_uid,'LOGIN','USER',TO_CHAR(l_uid),'Successful login');
  EXCEPTION WHEN OTHERS THEN
    logout;
    ROLLBACK TO sp_application_login;
    RAISE;
  END;

  PROCEDURE login_read_only(p_username VARCHAR2, p_password VARCHAR2) IS
    l_user_id NUMBER;
    l_salt VARCHAR2(64);
    l_hash VARCHAR2(64);
    l_active CHAR(1);
  BEGIN
    logout;
    BEGIN
      SELECT user_id, password_salt, password_hash, active_flag
        INTO l_user_id, l_salt, l_hash, l_active
        FROM app_users WHERE username=UPPER(TRIM(p_username));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20044, 'Invalid username or password.');
    END;
    IF l_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20042, 'This account is inactive. Contact a system administrator.');
    END IF;
    IF p_password IS NULL OR hash_password(l_salt,p_password) <> l_hash THEN
      RAISE_APPLICATION_ERROR(-20044, 'Invalid username or password.');
    END IF;
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','ACTOR_ID',TO_CHAR(l_user_id));
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','USERNAME',UPPER(TRIM(p_username)));
  END;

  PROCEDURE bootstrap_admin(p_username VARCHAR2, p_password VARCHAR2) IS
    l_hash VARCHAR2(64);
    l_user_count PLS_INTEGER;
    l_role_id NUMBER;
    l_salt VARCHAR2(64);
    l_user_id NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_user_count FROM app_users;
    IF l_user_count <> 0 THEN
      RAISE_APPLICATION_ERROR(-20045, 'Bootstrap is closed because an account already exists. Use an active SYSTEM_ADMIN account.');
    END IF;
    IF LENGTH(TRIM(p_username)) < 3 OR LENGTH(p_password) < 12 THEN
      RAISE_APPLICATION_ERROR(-20046, 'Use a username of at least 3 characters and a password of at least 12 characters.');
    END IF;
    SELECT role_id INTO l_role_id FROM app_roles WHERE role_code='SYSTEM_ADMIN' AND active_flag='Y';
    l_salt := DBMS_RANDOM.STRING('X',48);
    l_hash := hash_password(l_salt,p_password);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','BOOTSTRAP','Y');
    INSERT INTO app_users(username,password_salt,password_hash)
    VALUES (UPPER(TRIM(p_username)),l_salt,l_hash)
    RETURNING user_id INTO l_user_id;
    INSERT INTO user_role_assignments(user_id,role_id,granted_by)
    VALUES (l_user_id,l_role_id,l_user_id);
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (l_user_id,'BOOTSTRAP_SYSTEM_ADMIN','APP_USER',TO_CHAR(l_user_id),'Initial administrator created.');
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','BOOTSTRAP',NULL);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Initial SYSTEM_ADMIN created. Sign in using CYBER_SECURITY_PKG.LOGIN.');
  EXCEPTION WHEN OTHERS THEN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','BOOTSTRAP',NULL);
    ROLLBACK;
    RAISE;
  END;

  PROCEDURE register_user(p_username VARCHAR2, p_password VARCHAR2, p_role_code VARCHAR2) IS
    l_hash VARCHAR2(64);
    l_salt VARCHAR2(64);
    l_user_id NUMBER;
    l_role_id NUMBER;
  BEGIN
    SAVEPOINT sp_register_user;
    require_role('SYSTEM_ADMIN');
    IF LENGTH(TRIM(p_username)) < 3 OR LENGTH(p_password) < 12 THEN
      RAISE_APPLICATION_ERROR(-20046, 'Use a username of at least 3 characters and a password of at least 12 characters.');
    END IF;
    SELECT role_id INTO l_role_id FROM app_roles
     WHERE role_code=UPPER(TRIM(p_role_code)) AND active_flag='Y';
    l_salt := DBMS_RANDOM.STRING('X',48);
    l_hash := hash_password(l_salt,p_password);
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE','Y');
    BEGIN
      INSERT INTO app_users(username,password_salt,password_hash)
      VALUES (UPPER(TRIM(p_username)),l_salt,l_hash)
      RETURNING user_id INTO l_user_id;
    EXCEPTION WHEN OTHERS THEN
      DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
      RAISE;
    END;
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    INSERT INTO user_role_assignments(user_id,role_id,granted_by)
    VALUES (l_user_id,l_role_id,current_user_id);
    write_action('REGISTER_USER','USER',TO_CHAR(l_user_id),'Role='||UPPER(TRIM(p_role_code)));
  EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    ROLLBACK TO sp_register_user;
    RAISE_APPLICATION_ERROR(-20047, 'That username already exists. Choose another username.');
  WHEN NO_DATA_FOUND THEN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    ROLLBACK TO sp_register_user;
    RAISE_APPLICATION_ERROR(-20049,'Active role was not found.');
  WHEN OTHERS THEN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    ROLLBACK TO sp_register_user;
    RAISE;
  END;

  PROCEDURE assign_role(p_user_id NUMBER, p_role_code VARCHAR2) IS
    l_role_id NUMBER;
  BEGIN
    require_role('SYSTEM_ADMIN');
    SELECT role_id INTO l_role_id FROM app_roles
     WHERE role_code=UPPER(TRIM(p_role_code)) AND active_flag='Y';
    INSERT INTO user_role_assignments(user_id,role_id,granted_by)
    VALUES (p_user_id,l_role_id,current_user_id);
  EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
    RAISE_APPLICATION_ERROR(-20048, 'This user already has that role.');
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20049, 'User or active role was not found.');
  END;

  PROCEDURE revoke_role(p_user_id NUMBER, p_role_code VARCHAR2) IS
    l_role_id NUMBER;
  BEGIN
    require_role('SYSTEM_ADMIN');
    SELECT role_id INTO l_role_id FROM app_roles
     WHERE role_code=UPPER(TRIM(p_role_code)) AND active_flag='Y';
    DELETE FROM user_role_assignments WHERE user_id=p_user_id AND role_id=l_role_id;
    IF SQL%ROWCOUNT=0 THEN
      RAISE_APPLICATION_ERROR(-20049,'User or assigned active role was not found.');
    END IF;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20049,'Active role was not found.');
  END;

  PROCEDURE set_user_active(p_user_id NUMBER, p_active_flag CHAR) IS
  BEGIN
    SAVEPOINT sp_set_user_active;
    require_role('SYSTEM_ADMIN');
    IF p_active_flag IS NULL OR p_active_flag NOT IN ('Y','N') THEN
      RAISE_APPLICATION_ERROR(-20050, 'Account active flag must be Y or N.');
    END IF;
    IF p_user_id=current_user_id AND p_active_flag='N' THEN
      RAISE_APPLICATION_ERROR(-20051,'You cannot deactivate your own signed-in account. Ask another System Administrator.');
    END IF;
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE','Y');
    BEGIN
      UPDATE app_users SET active_flag=p_active_flag WHERE user_id=p_user_id;
    EXCEPTION WHEN OTHERS THEN
      DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
      RAISE;
    END;
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    IF SQL%ROWCOUNT=0 THEN
      RAISE_APPLICATION_ERROR(-20049, 'User was not found.');
    END IF;
    write_action('SET_USER_ACTIVE','USER',TO_CHAR(p_user_id),'active_flag='||p_active_flag);
  EXCEPTION WHEN OTHERS THEN
    DBMS_SESSION.SET_CONTEXT('CYBER_CTX','APP_USER_WRITE',NULL);
    ROLLBACK TO sp_set_user_active;
    RAISE;
  END;
END cyber_security_pkg;
/

-- This requires CREATE ANY CONTEXT once from the DBA. The context can only be
-- populated by this trusted package; do not grant direct table DML to users.
CREATE OR REPLACE CONTEXT cyber_ctx USING cyber_security_pkg;
/
