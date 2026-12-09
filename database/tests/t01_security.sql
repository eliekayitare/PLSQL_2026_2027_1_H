-- =====================================================================
-- CourtEdge - tests/t01_security.sql
-- Run as COURTEDGE (F5). Shows rule R5 (inactive users blocked),
-- rule R6 (role permissions) and the history of refused attempts.
-- Each test prints PASS or FAIL.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  PROCEDURE expect_error(p_test VARCHAR2, p_user NUMBER, p_action VARCHAR2, p_code NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user, p_action);
    DBMS_OUTPUT.PUT_LINE('FAIL ' || p_test || ': no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        DBMS_OUTPUT.PUT_LINE('PASS ' || p_test);
        DBMS_OUTPUT.PUT_LINE('     ' || SQLERRM);
      ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL ' || p_test || ': ' || SQLERRM);
      END IF;
  END;

  PROCEDURE expect_ok(p_test VARCHAR2, p_user NUMBER, p_action VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user, p_action);
    DBMS_OUTPUT.PUT_LINE('PASS ' || p_test || ' (current user: ' ||
                         pkg_security.current_user_name || ')');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('FAIL ' || p_test || ': ' || SQLERRM);
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- Allowed actions ---');
  expect_ok('Admin may run the data load',          1, 'RUN_LOAD');
  expect_ok('Scout may submit a scouting report',   4, 'SUBMIT_REPORT');
  expect_ok('Manager may review scouting reports',  6, 'REVIEW_REPORT');
  expect_ok('Coach may record a team evaluation',   2, 'RECORD_EVALUATION');

  DBMS_OUTPUT.PUT_LINE('--- Refused actions ---');
  expect_error('R5 inactive coach is blocked',        3, 'VIEW_ANALYTICS', -20001);
  expect_error('R5 suspended scout is blocked',       5, 'SUBMIT_REPORT',  -20001);
  expect_error('R6 coach cannot submit a report',     2, 'SUBMIT_REPORT',  -20002);
  expect_error('R6 scout cannot review a report',     4, 'REVIEW_REPORT',  -20002);
  expect_error('R6 scout cannot run the data load',   4, 'RUN_LOAD',       -20002);
  expect_error('Unknown user is refused',            99, 'VIEW_ANALYTICS', -20004);
END;
/

-- The refused attempts above are in the history (saved by an autonomous transaction)
EXEC pkg_audit.show_history(p_user_id => 1, p_rows => 6);

-- Only users with VIEW_AUDIT may read the history: this one is refused (ORA-20002)
EXEC pkg_audit.show_history(p_user_id => 4);
