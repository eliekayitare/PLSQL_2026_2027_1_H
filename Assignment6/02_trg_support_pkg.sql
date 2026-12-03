-- ============================================================
-- FILE    : 02_trg_support_pkg.sql               (Phase 1)
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: one error code per
--           rule, one standard message format, maintenance mode
--           (R10) and the status values the triggers need.
-- Public  : c_err_invalid_student .. c_err_gpa_too_low (9 codes),
--           c_status_inactive, c_status_suspended,
--           c_status_graduated, c_status_dropped,
--           raise_error, set_maintenance_mode,
--           is_maintenance_mode, is_valid_student_status
-- Private : g_maintenance_mode (flag), error_text (messages)
-- Uses    : reg_constants_pkg (the 'Active' status)
-- Note    : no COMMIT / ROLLBACK anywhere
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

  -- one error code per rule in the rules table
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;  -- R1
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;  -- R3
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;  -- R4
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;  -- R5
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;  -- R6
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;  -- R9
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;  -- R9
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;  -- R10
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;  -- R11

  -- status values used by the triggers ('Active' itself comes
  -- from reg_constants_pkg of Assignment 5)
  c_status_inactive        CONSTANT VARCHAR2(20) := 'Inactive';
  c_status_suspended       CONSTANT VARCHAR2(20) := 'Suspended';
  c_status_graduated       CONSTANT VARCHAR2(20) := 'Graduated';
  c_status_dropped         CONSTANT VARCHAR2(20) := 'Dropped';   -- R8

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

  FUNCTION is_maintenance_mode RETURN BOOLEAN;

  FUNCTION is_valid_student_status(p_status IN VARCHAR2) RETURN BOOLEAN;

END trg_support_pkg;
/
SHOW ERRORS PACKAGE trg_support_pkg

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- private: can only be changed through set_maintenance_mode
  g_maintenance_mode BOOLEAN := FALSE;

  -- -----------------------------------------
  -- error_text                         (PRIVATE)
  -- Purpose : standard text for an error code
  -- Params  : p_code IN - one of the c_err_* constants
  -- Returns : the message, without the detail
  -- -----------------------------------------
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed on its own'
             WHEN c_err_course_in_use      THEN 'Course is in use'
             WHEN c_err_capacity_too_low   THEN 'Capacity too low'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA too low'
             ELSE 'Registrar rule violated'
           END;
  END error_text;

  -- -----------------------------------------
  -- raise_error
  -- Purpose : raise an error in the standard format
  --           '<standard text>: <detail>'
  -- Params  : p_code IN   - c_err_* constant
  --           p_detail IN - what exactly went wrong (optional)
  -- Rules   : used by every trigger (R1, R3-R6, R9-R11)
  -- -----------------------------------------
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    IF p_detail IS NULL THEN
      RAISE_APPLICATION_ERROR(p_code, error_text(p_code));
    ELSE
      RAISE_APPLICATION_ERROR(p_code, error_text(p_code) || ': ' || p_detail);
    END IF;
  END raise_error;

  -- -----------------------------------------
  -- set_maintenance_mode
  -- Purpose : switch maintenance mode on or off (this session)
  -- Params  : p_on IN - TRUE = on; NULL is treated as off
  -- Rules   : R10
  -- -----------------------------------------
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance_mode := NVL(p_on, FALSE);
    DBMS_OUTPUT.PUT_LINE('Maintenance mode is now '
                         || CASE WHEN g_maintenance_mode THEN 'ON' ELSE 'OFF' END);
  END set_maintenance_mode;

  -- -----------------------------------------
  -- is_maintenance_mode
  -- Purpose : read the flag
  -- Returns : TRUE while maintenance mode is on
  -- Rules   : R10
  -- -----------------------------------------
  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance_mode;
  END is_maintenance_mode;

  -- -----------------------------------------
  -- is_valid_student_status
  -- Purpose : is this one of the four allowed student statuses?
  -- Params  : p_status IN
  -- Returns : TRUE / FALSE (FALSE for NULL)
  -- Rules   : R1
  -- -----------------------------------------
  FUNCTION is_valid_student_status(p_status IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN p_status IN (reg_constants_pkg.c_student_active,
                        c_status_inactive,
                        c_status_suspended,
                        c_status_graduated);
  END is_valid_student_status;

END trg_support_pkg;
/
SHOW ERRORS PACKAGE BODY trg_support_pkg

PROMPT
PROMPT ===== Test trg_support_pkg before any trigger exists =====
DECLARE
  PROCEDURE show(p_label VARCHAR2, p_ok BOOLEAN) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 48) || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END);
  END show;
BEGIN
  -- test 1: course full, with a detail
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
    DBMS_OUTPUT.PUT_LINE('FAIL - no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
      show('SQLCODE = c_err_course_full', SQLCODE = trg_support_pkg.c_err_course_full);
  END;

  -- test 2: GPA too low, without a detail
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
    DBMS_OUTPUT.PUT_LINE('FAIL - no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
      show('SQLCODE = c_err_gpa_too_low', SQLCODE = trg_support_pkg.c_err_gpa_too_low);
  END;

  -- maintenance mode starts FALSE, can be switched on and off
  show('maintenance mode is off at start', NOT trg_support_pkg.is_maintenance_mode);
  trg_support_pkg.set_maintenance_mode(TRUE);
  show('maintenance mode on after set(TRUE)', trg_support_pkg.is_maintenance_mode);
  trg_support_pkg.set_maintenance_mode(FALSE);
  show('maintenance mode off after set(FALSE)', NOT trg_support_pkg.is_maintenance_mode);

  -- status check
  show('''Suspended'' is a valid status', trg_support_pkg.is_valid_student_status('Suspended'));
  show('''Expelled'' is not a valid status', NOT trg_support_pkg.is_valid_student_status('Expelled'));

  -- Assignment 5 helpers still return the right values
  show('letter_grade(95)   = A', reg_util_pkg.letter_grade(95)   = 'A');
  show('letter_grade(89.5) = B', reg_util_pkg.letter_grade(89.5) = 'B');
  show('letter_grade(59.5) = F', reg_util_pkg.letter_grade(59.5) = 'F');
  show('letter_grade(NULL) is NULL', reg_util_pkg.letter_grade(NULL) IS NULL);
  show('round_score(87.3)  = 87.5', reg_util_pkg.round_score(87.3) = 87.5);
  show('round_score(87.2)  = 87', reg_util_pkg.round_score(87.2) = 87);
END;
/
