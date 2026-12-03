-- =====================================================================
-- Assignment 6 | Phase 1 : trg_support_pkg
-- Error codes, standard error messages and maintenance mode (R10)
-- Author : [kibibi consolee] | ID: [20251sen208]
-- =====================================================================
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  -- error-code constants (one per error in the rules table)
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  -- one single place where trigger errors are raised
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- maintenance mode (R10)
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

  -- private flag: can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- private: standard text for each code
  FUNCTION std_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score (must be between 0 and 100)'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed directly, change the score'
             WHEN c_err_course_in_use      THEN 'Course still has enrollments and cannot be deleted'
             WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the current Active enrollments'
             WHEN c_err_maintenance_mode   THEN 'Enrollments are locked: maintenance mode is ON'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
             ELSE 'Unknown registrar error'
           END;
  END std_message;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    RAISE_APPLICATION_ERROR(
      p_code,
      'ORA' || TO_CHAR(p_code) || ': ' || std_message(p_code) ||
      CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
  END raise_error;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance := NVL(p_on, FALSE);
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance;
  END is_maintenance_mode;

END trg_support_pkg;
/
SHOW ERRORS

-- ---------------------------------------------------------------------
-- Test block (before any trigger is written)
-- ---------------------------------------------------------------------
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- raise_error tests ---');

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | SQLERRM = ' || SQLERRM);
    IF SQLCODE = trg_support_pkg.c_err_course_full THEN
      DBMS_OUTPUT.PUT_LINE('PASS: course_full');
    ELSE
      DBMS_OUTPUT.PUT_LINE('FAIL: course_full');
    END IF;
  END;

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | SQLERRM = ' || SQLERRM);
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
      DBMS_OUTPUT.PUT_LINE('PASS: invalid_score');
    ELSE
      DBMS_OUTPUT.PUT_LINE('FAIL: invalid_score');
    END IF;
  END;

  DBMS_OUTPUT.PUT_LINE('--- maintenance mode ---');
  DBMS_OUTPUT.PUT_LINE('default is ON? ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('after set TRUE: ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('after set FALSE: ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);

  DBMS_OUTPUT.PUT_LINE('--- Assignment 5 helpers still work ---');
  DBMS_OUTPUT.PUT_LINE('letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
  DBMS_OUTPUT.PUT_LINE('letter_grade(85)   = ' || reg_util_pkg.letter_grade(85));
  DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5));
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
  DBMS_OUTPUT.PUT_LINE('round_score(87.8)  = ' || reg_util_pkg.round_score(87.8));
END;
/