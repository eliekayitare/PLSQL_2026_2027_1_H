SET VERIFY OFF
SET SERVEROUTPUT ON
PROMPT === Step 1: the ADMIN account (used to manage users and run the import) ===
ACCEPT adm_user CHAR PROMPT 'Admin username (e.g. ADMIN): '
ACCEPT adm_pass CHAR PROMPT 'Admin password (12+ chars, letters/digits only, visible): '
PROMPT === Step 2: the account you will sign in with in the web app ===
ACCEPT new_user CHAR PROMPT 'App username (e.g. DEMOUSER): '
ACCEPT new_pass CHAR PROMPT 'App password (12+ chars, letters/digits only, visible): '
BEGIN
  cyber_security_pkg.bootstrap_admin('&&adm_user','&&adm_pass');
  cyber_ui_pkg.login('&&adm_user','&&adm_pass');
  cyber_ui_pkg.register_user('&&new_user','&&new_pass','SECURITY_ANALYST');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Created admin ' || UPPER('&&adm_user') || ' and app user ' || UPPER('&&new_user'));
END;
/
UNDEFINE adm_user
UNDEFINE adm_pass
UNDEFINE new_user
UNDEFINE new_pass
