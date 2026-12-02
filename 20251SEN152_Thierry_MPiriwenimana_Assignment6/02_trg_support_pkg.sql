-- ===========================================
-- FILE   : 02_trg_support_pkg.sql  (Phase 1)
-- Purpose: error-code constants, raise_error, maintenance mode + test block
-- Author : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  c_err_invalid_student   CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full       CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score     CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change      CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use     CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low  CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode  CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low       CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error (
    p_code   IN PLS_INTEGER,
    p_detail IN VARCHAR2 DEFAULT NULL
  );

  PROCEDURE set_maintenance_mode (
    p_on IN BOOLEAN
  );

  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/




CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
  g_maintenance_mode BOOLEAN := FALSE;

  FUNCTION error_message (
    p_code IN PLS_INTEGER
  ) RETURN VARCHAR2 IS
  BEGIN
    CASE p_code
      WHEN c_err_invalid_student    THEN RETURN 'Invalid student';
      WHEN c_err_student_not_active THEN RETURN 'Student is not active';
      WHEN c_err_course_full        THEN RETURN 'Course is full';
      WHEN c_err_invalid_score      THEN RETURN 'Invalid score';
      WHEN c_err_grade_change       THEN RETURN 'Grade change not allowed';
      WHEN c_err_course_in_use      THEN RETURN 'Course is in use';
      WHEN c_err_capacity_too_low   THEN RETURN 'Course capacity is too low';
      WHEN c_err_maintenance_mode   THEN RETURN 'System is in maintenance mode';
      WHEN c_err_gpa_too_low        THEN RETURN 'GPA is too low';
      ELSE RETURN 'Application error';
    END CASE;
  END error_message;

  PROCEDURE raise_error (
    p_code   IN PLS_INTEGER,
    p_detail IN VARCHAR2 DEFAULT NULL
  ) IS
    v_msg VARCHAR2(500);
  BEGIN
    v_msg := error_message(p_code);
    IF p_detail IS NOT NULL THEN
      v_msg := v_msg || ': ' || p_detail;
    END IF;
    RAISE_APPLICATION_ERROR(p_code, v_msg);
  END raise_error;

  PROCEDURE set_maintenance_mode (
    p_on IN BOOLEAN
  ) IS
  BEGIN
    g_maintenance_mode := NVL(p_on, FALSE);
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance_mode;
  END is_maintenance_mode;
END trg_support_pkg;
/

SET SERVEROUTPUT ON;

BEGIN
  BEGIN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_course_full,
      'CS202 has 25 of 25 seats taken'
    );
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Test 1 SQLCODE: ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('Test 1 SQLERRM: ' || SQLERRM);
  END;

  BEGIN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_invalid_score,
      'Score must be between 0 and 100'
    );
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Test 2 SQLCODE: ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('Test 2 SQLERRM: ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('Letter grade (85): ' || reg_util_pkg.letter_grade(85));
  DBMS_OUTPUT.PUT_LINE('Rounded score (87.6): ' || reg_util_pkg.round_score(87.6));
END;
/

