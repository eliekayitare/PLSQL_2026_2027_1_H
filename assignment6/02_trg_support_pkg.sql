-- ============================================================================
-- File    : 02_trg_support_pkg.sql (PHASE 1)
-- Package : trg_support_pkg  - error codes, raise_error, maintenance mode
-- Author  : Chrissie | ID: 20251SEN068
-- ============================================================================

-- 1.1 Specification (constants, raise_error, maintenance procedures)
CREATE OR REPLACE PACKAGE trg_support_pkg AS
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  c_restricted_level       CONSTANT PLS_INTEGER := 5;
  c_min_gpa_restricted     CONSTANT NUMBER      := 3.0;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;

  FUNCTION has_changed(p_old IN NUMBER,   p_new IN NUMBER)   RETURN BOOLEAN;
  FUNCTION has_changed(p_old IN VARCHAR2, p_new IN VARCHAR2) RETURN BOOLEAN;
  FUNCTION course_level(p_course_code IN VARCHAR2)           RETURN PLS_INTEGER;
END trg_support_pkg;
/

-- 1.2 Body (private message function, private flag, helpers)
CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
g_maintenance BOOLEAN := FALSE;          -- private flag

FUNCTION standard_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS   -- private
BEGIN
RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'A grade cannot be changed directly; change the score instead'
             WHEN c_err_course_in_use      THEN 'Course is in use and cannot be deleted'
             WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the current number of active enrollments'
             WHEN c_err_maintenance_mode   THEN 'Enrollments are locked: maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for this course level'
             ELSE 'Registrar rule violated'
           END;
END standard_text;

PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
BEGIN
RAISE_APPLICATION_ERROR(p_code,
standard_text(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
END raise_error;

PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
BEGIN
g_maintenance := NVL(p_on, FALSE);
END set_maintenance_mode;

FUNCTION is_maintenance_mode RETURN BOOLEAN IS
BEGIN
RETURN g_maintenance;
END is_maintenance_mode;

FUNCTION has_changed(p_old IN NUMBER, p_new IN NUMBER) RETURN BOOLEAN IS
BEGIN
IF p_old IS NULL AND p_new IS NULL THEN RETURN FALSE;
ELSIF p_old IS NULL OR p_new IS NULL THEN RETURN TRUE;
END IF;
RETURN p_old <> p_new;
END has_changed;
FUNCTION has_changed(p_old IN VARCHAR2, p_new IN VARCHAR2) RETURN BOOLEAN IS
BEGIN
IF p_old IS NULL AND p_new IS NULL THEN RETURN FALSE;
ELSIF p_old IS NULL OR p_new IS NULL THEN RETURN TRUE;
END IF;
RETURN p_old <> p_new;
END has_changed;
FUNCTION course_level(p_course_code IN VARCHAR2) RETURN PLS_INTEGER IS
v_digits VARCHAR2(10);
BEGIN
v_digits := REGEXP_SUBSTR(p_course_code, '[0-9]+');
IF v_digits IS NULL THEN RETURN NULL; END IF;
RETURN TRUNC(TO_NUMBER(v_digits) / 100);
END course_level;
END trg_support_pkg;
/

SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
PROCEDURE check_code(p_label VARCHAR2, p_expected PLS_INTEGER) IS
BEGIN
DBMS_OUTPUT.PUT_LINE(p_label || ': SQLCODE=' || SQLCODE || '  SQLERRM=' || SQLERRM);
DBMS_OUTPUT.PUT_LINE(p_label || CASE WHEN SQLCODE = p_expected
    THEN ' -> PASS' ELSE ' -> FAIL' END);
  END;
BEGIN
BEGIN   -- test 1
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
EXCEPTION WHEN OTHERS THEN check_code('T1 course_full', trg_support_pkg.c_err_course_full);
END;

BEGIN   -- test 2
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
EXCEPTION WHEN OTHERS THEN check_code('T2 gpa_too_low', trg_support_pkg.c_err_gpa_too_low);
END;

  DBMS_OUTPUT.PUT_LINE('T3 default OFF   -> ' || CASE WHEN NOT trg_support_pkg.is_maintenance_mode THEN 'PASS' ELSE 'FAIL' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('T3 after TRUE    -> ' || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'PASS' ELSE 'FAIL' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('T3 after FALSE   -> ' || CASE WHEN NOT trg_support_pkg.is_maintenance_mode THEN 'PASS' ELSE 'FAIL' END);

  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(95)   = ' || reg_util_pkg.letter_grade(95)   || CASE WHEN reg_util_pkg.letter_grade(95)   = 'A' THEN '  PASS' ELSE '  FAIL' END);
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(89.5) = ' || reg_util_pkg.letter_grade(89.5) || CASE WHEN reg_util_pkg.letter_grade(89.5) = 'B' THEN '  PASS' ELSE '  FAIL' END);
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(70)   = ' || reg_util_pkg.letter_grade(70)   || CASE WHEN reg_util_pkg.letter_grade(70)   = 'C' THEN '  PASS' ELSE '  FAIL' END);
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5) || CASE WHEN reg_util_pkg.letter_grade(59.5) = 'F' THEN '  PASS' ELSE '  FAIL' END);
  DBMS_OUTPUT.PUT_LINE('T4 round_score(87.3)  = ' || reg_util_pkg.round_score(87.3)  || CASE WHEN reg_util_pkg.round_score(87.3)  = 87.5 THEN '  PASS' ELSE '  FAIL' END);
  DBMS_OUTPUT.PUT_LINE('T4 round_score(87.2)  = ' || reg_util_pkg.round_score(87.2)  || CASE WHEN reg_util_pkg.round_score(87.2)  = 87   THEN '  PASS' ELSE '  FAIL' END);
END;
/
