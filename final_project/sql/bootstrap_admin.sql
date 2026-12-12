-- Run with SQL Developer / SQLcl script mode. The password prompt is hidden.
-- This works only while APP_USERS is empty and can succeed only once.
SET VERIFY OFF
ACCEPT admin_username CHAR PROMPT 'Initial administrator username: '
ACCEPT admin_password CHAR HIDE PROMPT 'Initial administrator password (12+ characters): '
BEGIN
  cyber_security_pkg.bootstrap_admin('&&admin_username','&&admin_password');
END;
/
UNDEFINE admin_password
UNDEFINE admin_username
