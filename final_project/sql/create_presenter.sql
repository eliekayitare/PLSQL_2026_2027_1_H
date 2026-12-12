SET VERIFY OFF
SET SERVEROUTPUT ON
ACCEPT adm_user CHAR PROMPT 'Admin username: '
ACCEPT adm_pass CHAR HIDE PROMPT 'Admin password: '
ACCEPT new_user CHAR PROMPT 'New app username to create: '
ACCEPT new_pass CHAR PROMPT 'New app password (12+ chars, visible): '
BEGIN
  cyber_ui_pkg.login('&&adm_user','&&adm_pass');
  cyber_ui_pkg.register_user('&&new_user','&&new_pass','SECURITY_ANALYST');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('User created: ' || UPPER('&&new_user'));
END;
/
UNDEFINE adm_user
UNDEFINE adm_pass
UNDEFINE new_user
UNDEFINE new_pass
