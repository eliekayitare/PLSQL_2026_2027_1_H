-- ============================================================
-- Script 02 - Phase 1: trg_support_pkg (error codes and maintenance mode)
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: reg_util_pkg from Assignment 5 (for the last test only)
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : one place for the error codes, the error messages and the
--           maintenance-mode flag used by every trigger
-- Public  : the nine c_err_ constants, raise_error,
--           set_maintenance_mode, is_maintenance_mode
-- Rules   : R1, R3, R4, R5, R6, R9, R10, R11 (error codes), R10 (flag)
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================

-- What the task asks: a package whose specification holds one PLS_INTEGER
-- constant per error code, the procedure raise_error, and the two
-- maintenance-mode routines. The flag must be a private variable of the
-- body, FALSE at the start.
-- My approach: the triggers never type an error number: they pass a
-- constant to raise_error, which builds the message in a standard format
-- from a private function (error_text) and calls RAISE_APPLICATION_ERROR.
-- The flag g_maintenance is private, so the only way to change it is
-- set_maintenance_mode; the only way to read it is is_maintenance_mode.
-- (BOOLEAN works here because these routines are called from PL/SQL
-- trigger bodies, never from a SELECT.)
CREATE OR REPLACE PACKAGE trg_support_pkg IS

  c_err_invalid_student   CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full       CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score     CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change      CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use     CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low  CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode  CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low       CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                         p_detail IN VARCHAR2 DEFAULT NULL);

  PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

  FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- PRIVATE: the maintenance-mode flag (R10), FALSE when the package loads
  g_maintenance BOOLEAN := FALSE;

  -- ----------------------------------------------------------
  -- error_text (PRIVATE)
  -- Purpose : the standard text of each error code
  -- Params  : p_code IN PLS_INTEGER
  -- Returns : VARCHAR2
  -- ----------------------------------------------------------
  FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'A grade cannot be changed on its own; change the score instead'
             WHEN c_err_course_in_use      THEN 'Course is in use and cannot be deleted'
             WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the number of Active enrollments'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is ON: enrollments cannot be changed'
             WHEN c_err_gpa_too_low        THEN 'GPA is too low for a 500-level course'
             ELSE 'Unknown error'
           END;
  END error_text;

  -- ----------------------------------------------------------
  -- raise_error
  -- Purpose : raises the application error p_code with the standard
  --           text, followed by ': ' and the detail when there is one
  -- Params  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
  -- Rules   : all error codes
  -- Note    : Oracle itself adds the 'ORA-20103: ' part in front of the
  --           message, so the text below does not repeat it.
  -- ----------------------------------------------------------
  PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                         p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_msg VARCHAR2(2000);
  BEGIN
    v_msg := error_text(p_code);
    IF p_detail IS NOT NULL THEN
      v_msg := v_msg || ': ' || p_detail;
    END IF;
    RAISE_APPLICATION_ERROR(p_code, SUBSTR(v_msg, 1, 2000));
  END raise_error;

  -- ----------------------------------------------------------
  -- set_maintenance_mode
  -- Purpose : switches maintenance mode on (TRUE) or off (FALSE)
  -- Params  : p_on IN BOOLEAN
  -- Rules   : R10
  -- ----------------------------------------------------------
  PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance := NVL(p_on, FALSE);
  END set_maintenance_mode;

  -- ----------------------------------------------------------
  -- is_maintenance_mode
  -- Purpose : tells whether maintenance mode is on
  -- Returns : BOOLEAN
  -- Rules   : R10
  -- ----------------------------------------------------------
  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance;
  END is_maintenance_mode;

END trg_support_pkg;
/
SHOW ERRORS

-- ============================================================
-- TEST 1: raise_error with two different codes. Each call is inside its
-- own inner block with a WHEN OTHERS handler that prints SQLCODE and
-- SQLERRM and compares SQLCODE with the constant that was passed.
-- ============================================================
BEGIN
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Test 1: SQLCODE = ' || SQLCODE || ' -> '
        || CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                THEN 'PASS' ELSE 'FAIL' END);
      DBMS_OUTPUT.PUT_LINE('        SQLERRM = ' || SQLERRM);
  END;

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);  -- no detail
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Test 2: SQLCODE = ' || SQLCODE || ' -> '
        || CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low
                THEN 'PASS' ELSE 'FAIL' END);
      DBMS_OUTPUT.PUT_LINE('        SQLERRM = ' || SQLERRM);
  END;
END;
/

-- ============================================================
-- TEST 2: maintenance mode (the flag starts FALSE and only changes
-- through the procedure)
-- ============================================================
BEGIN
  DBMS_OUTPUT.PUT_LINE('At the start      : '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('After set(TRUE)   : '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('After set(FALSE)  : '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
END;
/

-- ============================================================
-- TEST 3: the Assignment 5 helpers still work
-- (87.3 -> 87.5, 91.2 -> 91, grade of 87.5 is B, grade of NULL is NULL)
-- ============================================================
SELECT reg_util_pkg.round_score(87.3)   AS round_87_3,
       reg_util_pkg.round_score(91.2)   AS round_91_2,
       reg_util_pkg.letter_grade(87.5)  AS grade_87_5,
       reg_util_pkg.letter_grade(59.5)  AS grade_59_5,
       reg_util_pkg.letter_grade(NULL)  AS grade_null
FROM   dual;

-- Status of the packages used by the triggers
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;