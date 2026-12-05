-- =====================================================================
-- 02_trg_support_pkg.sql   (Phase 1)
-- Package : trg_support_pkg - error codes, standard messages, maintenance mode
-- Author  : NYIRIHIRWE Mike Oneal| ID: 20251SEN107
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  -- Error-code constants (one per rule error)
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  -- Raises the application error with the standard text + optional detail
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- Maintenance mode (rule R10)
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
  -- Private flag: can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- Private: standard text for every code
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not Active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed directly; change the score'
             WHEN c_err_course_in_use      THEN 'Course still has enrollments'
             WHEN c_err_capacity_too_low   THEN 'Capacity too low'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is ON; enrollments are read-only'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
             ELSE 'Unexpected error'
           END;
  END error_text;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_msg VARCHAR2(2000) := error_text(p_code);
  BEGIN
    IF p_detail IS NOT NULL THEN
      v_msg := SUBSTR(v_msg || ': ' || p_detail, 1, 2000);
    END IF;
    -- Oracle itself prefixes the text with "ORA-20103: "
    RAISE_APPLICATION_ERROR(p_code, v_msg);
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

SHOW ERRORS PACKAGE trg_support_pkg
SHOW ERRORS PACKAGE BODY trg_support_pkg

-- ---------------------------------------------------------------------
-- Test block (take a screenshot of the output)
-- ---------------------------------------------------------------------
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- raise_error tests ---');

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'bad e-mail');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_student
                              THEN 'PASS' ELSE 'FAIL' END);
  END;

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                              THEN 'PASS' ELSE 'FAIL' END);
  END;

  DBMS_OUTPUT.PUT_LINE('--- maintenance mode ---');
  DBMS_OUTPUT.PUT_LINE('default (expect FALSE): ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('after ON  (expect TRUE) : ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('after OFF (expect FALSE): ' ||
     CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);

  DBMS_OUTPUT.PUT_LINE('--- Assignment 5 helpers ---');
  DBMS_OUTPUT.PUT_LINE('letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
  DBMS_OUTPUT.PUT_LINE('letter_grade(85)   = ' || reg_util_pkg.letter_grade(85));
  DBMS_OUTPUT.PUT_LINE('letter_grade(72)   = ' || reg_util_pkg.letter_grade(72));
  DBMS_OUTPUT.PUT_LINE('letter_grade(65)   = ' || reg_util_pkg.letter_grade(65));
  DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5));
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
  DBMS_OUTPUT.PUT_LINE('round_score(87.8)  = ' || reg_util_pkg.round_score(87.8));
  DBMS_OUTPUT.PUT_LINE('round_score(72.2)  = ' || reg_util_pkg.round_score(72.2));
END;
/
