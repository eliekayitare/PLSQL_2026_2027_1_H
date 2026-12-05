
SET SERVEROUTPUT ON
DECLARE v_admin NUMBER;
BEGIN
  SELECT user_id INTO v_admin FROM users WHERE username = 'admin1';
  pkg_load.run_load(v_admin);
END;
/