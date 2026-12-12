-- sqlplus umuganda/<pw>@//localhost/FREEPDB1 @run_tests.sql <walk-steps> <seed>
WHENEVER SQLERROR EXIT FAILURE
SET SERVEROUTPUT ON SIZE UNLIMITED FEEDBACK OFF VERIFY OFF
DECLARE n NUMBER; BEGIN SELECT COUNT(*) INTO n FROM user_tables WHERE table_name = 'TEST_RESULT';
  IF n = 0 THEN EXECUTE IMMEDIATE 'CREATE TABLE test_result (run_id NUMBER NOT NULL, name VARCHAR2(60) NOT NULL, passed CHAR(1) NOT NULL, message VARCHAR2(1000), ran_at TIMESTAMP WITH TIME ZONE DEFAULT SYSTIMESTAMP NOT NULL)'; END IF; END;
/
@@test_pkg.sql
DECLARE
  v_failed NUMBER;
BEGIN
  v_failed := test_pkg.run_all(p_walk_steps => &1, p_seed => &2);
  IF v_failed > 0 THEN
    raise_application_error(-20000, v_failed || ' test(s) failed');
  END IF;
  DBMS_OUTPUT.PUT_LINE('all tests passed');
END;
/
EXIT
