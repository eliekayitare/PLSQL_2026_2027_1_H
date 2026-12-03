-- =====================================================================
-- FILE    : 02_trg_support_pkg.sql               (Phase 1)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: error codes and one
--           standard error format, maintenance mode (R10), and small
--           checks used by the triggers (R1, R11)
-- Public  : error codes      c_err_invalid_student .. c_err_gpa_too_low
--           status values    c_status_inactive, c_status_suspended,
--                            c_status_graduated, c_enrollment_dropped
--           audit actions    c_audit_insert, c_audit_update, c_audit_delete
--           raise_error, set_maintenance_mode, is_maintenance_mode,
--           is_valid_email, is_valid_student_status, is_restricted_course
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- Error codes (rules table)
    c_err_invalid_student     CONSTANT PLS_INTEGER := -20101;   -- R1
    c_err_student_not_active  CONSTANT PLS_INTEGER := -20102;   -- R3
    c_err_course_full         CONSTANT PLS_INTEGER := -20103;   -- R4
    c_err_invalid_score       CONSTANT PLS_INTEGER := -20104;   -- R5
    c_err_grade_change        CONSTANT PLS_INTEGER := -20105;   -- R6
    c_err_course_in_use       CONSTANT PLS_INTEGER := -20106;   -- R9
    c_err_capacity_too_low    CONSTANT PLS_INTEGER := -20107;   -- R9
    c_err_maintenance_mode    CONSTANT PLS_INTEGER := -20108;   -- R10
    c_err_gpa_too_low         CONSTANT PLS_INTEGER := -20109;   -- R11

    -- Student status values allowed by R1 ('Active' comes from
    -- reg_constants_pkg.c_student_active) and the R8 enrollment status
    c_status_inactive         CONSTANT VARCHAR2(20) := 'Inactive';
    c_status_suspended        CONSTANT VARCHAR2(20) := 'Suspended';
    c_status_graduated        CONSTANT VARCHAR2(20) := 'Graduated';
    c_enrollment_dropped      CONSTANT VARCHAR2(20) := 'Dropped';

    -- ENROLLMENT_AUDIT.action values (R7)
    c_audit_insert            CONSTANT CHAR(1) := 'I';
    c_audit_update            CONSTANT CHAR(1) := 'U';
    c_audit_delete            CONSTANT CHAR(1) := 'D';

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    FUNCTION  is_maintenance_mode RETURN BOOLEAN;

    FUNCTION  is_valid_email (p_email IN VARCHAR2) RETURN BOOLEAN;

    FUNCTION  is_valid_student_status (p_status IN VARCHAR2) RETURN BOOLEAN;

    FUNCTION  is_restricted_course (p_course_code IN VARCHAR2) RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    -- PRIVATE: maintenance flag (R10). Only set_maintenance_mode changes it.
    g_maintenance_mode BOOLEAN := FALSE;

    -- -----------------------------------------------------------------
    -- error_text (PRIVATE)
    -- Purpose : standard message for each error code
    -- Params  : p_code IN PLS_INTEGER
    -- -----------------------------------------------------------------
    FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student data'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade can only change through the score'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity too low'
                   WHEN c_err_maintenance_mode   THEN 'Enrollments are in maintenance mode'
                   WHEN c_err_gpa_too_low        THEN 'GPA too low'
                   ELSE 'Registrar error'
               END;
    END error_text;

    -- -----------------------------------------------------------------
    -- raise_error (PUBLIC)
    -- Purpose : raise an application error in the standard format
    --           '<standard text>: <detail>'
    -- Params  : p_code IN (one of the c_err_ constants), p_detail IN
    -- -----------------------------------------------------------------
    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        RAISE_APPLICATION_ERROR(
            p_code,
            error_text(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
    END raise_error;

    -- -----------------------------------------------------------------
    -- set_maintenance_mode (PUBLIC)
    -- Purpose : switch maintenance mode on or off for this session (R10)
    -- Params  : p_on IN BOOLEAN (NULL counts as FALSE)
    -- -----------------------------------------------------------------
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
        DBMS_OUTPUT.PUT_LINE('Maintenance mode is now '
                             || CASE WHEN g_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    END set_maintenance_mode;

    -- -----------------------------------------------------------------
    -- is_maintenance_mode (PUBLIC)
    -- Purpose : current value of the maintenance flag (R10)
    -- -----------------------------------------------------------------
    FUNCTION is_maintenance_mode RETURN BOOLEAN IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

    -- -----------------------------------------------------------------
    -- is_valid_email (PUBLIC)
    -- Purpose : R1 - contains '@' with at least one character before it
    --           and a '.' somewhere after it. NULL counts as valid
    --           (the column is optional).
    -- Params  : p_email IN VARCHAR2
    -- -----------------------------------------------------------------
    FUNCTION is_valid_email (p_email IN VARCHAR2) RETURN BOOLEAN IS
        v_at PLS_INTEGER;
    BEGIN
        IF p_email IS NULL THEN
            RETURN TRUE;
        END IF;
        v_at := INSTR(p_email, '@');
        RETURN v_at > 1 AND INSTR(p_email, '.', v_at + 1) > v_at + 1;
    END is_valid_email;

    -- -----------------------------------------------------------------
    -- is_valid_student_status (PUBLIC)
    -- Purpose : R1 - status is Active, Inactive, Suspended or Graduated
    -- Params  : p_status IN VARCHAR2
    -- -----------------------------------------------------------------
    FUNCTION is_valid_student_status (p_status IN VARCHAR2) RETURN BOOLEAN IS
    BEGIN
        RETURN p_status IN (reg_constants_pkg.c_student_active,
                            c_status_inactive,
                            c_status_suspended,
                            c_status_graduated);
    END is_valid_student_status;

    -- -----------------------------------------------------------------
    -- is_restricted_course (PUBLIC)
    -- Purpose : R11 - TRUE for a 500-level course code such as 'CS501'
    -- Params  : p_course_code IN VARCHAR2
    -- -----------------------------------------------------------------
    FUNCTION is_restricted_course (p_course_code IN VARCHAR2) RETURN BOOLEAN IS
        v_number NUMBER;
    BEGIN
        v_number := TO_NUMBER(REGEXP_SUBSTR(p_course_code, '[0-9]+'));
        RETURN TRUNC(v_number / reg_constants_pkg.c_course_level_size)
               * reg_constants_pkg.c_course_level_size = reg_constants_pkg.c_restricted_level;
    EXCEPTION
        WHEN VALUE_ERROR THEN
            RETURN FALSE;
    END is_restricted_course;

END trg_support_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'TRG_SUPPORT_PKG'
 ORDER BY object_type;

-- ---------------------------------------------------------------------
-- Package test (before any trigger exists)
-- ---------------------------------------------------------------------
BEGIN
    -- 1. raise_error with two different codes
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'student 1016 has GPA 2.7, CS501 needs 3');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low
                                      THEN 'PASS' ELSE 'FAIL' END);
    END;

    -- 2. maintenance mode can only be changed through the procedure
    DBMS_OUTPUT.PUT_LINE('Maintenance at start: '
        || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
    trg_support_pkg.set_maintenance_mode(TRUE);
    trg_support_pkg.set_maintenance_mode(FALSE);

    -- 3. helper checks
    DBMS_OUTPUT.PUT_LINE('Email jane.doe@email.com valid : '
        || CASE WHEN trg_support_pkg.is_valid_email('jane.doe@email.com') THEN 'YES' ELSE 'NO' END);
    DBMS_OUTPUT.PUT_LINE('Email jane.doe-at-email valid  : '
        || CASE WHEN trg_support_pkg.is_valid_email('jane.doe-at-email') THEN 'YES' ELSE 'NO' END);
    DBMS_OUTPUT.PUT_LINE('Status Expelled valid          : '
        || CASE WHEN trg_support_pkg.is_valid_student_status('Expelled') THEN 'YES' ELSE 'NO' END);
    DBMS_OUTPUT.PUT_LINE('CS501 restricted / CS202       : '
        || CASE WHEN trg_support_pkg.is_restricted_course('CS501') THEN 'YES' ELSE 'NO' END || ' / '
        || CASE WHEN trg_support_pkg.is_restricted_course('CS202') THEN 'YES' ELSE 'NO' END);
END;
/

-- Assignment 5 functions still return the right values
SELECT reg_util_pkg.letter_grade(95)   AS g_95,
       reg_util_pkg.letter_grade(89.5) AS g_89_5,
       reg_util_pkg.letter_grade(78.5) AS g_78_5,
       reg_util_pkg.letter_grade(60)   AS g_60,
       reg_util_pkg.letter_grade(59.5) AS g_59_5,
       reg_util_pkg.letter_grade(NULL) AS g_null,
       reg_util_pkg.round_score(87.3)  AS r_87_3,
       reg_util_pkg.round_score(87.2)  AS r_87_2,
       reg_util_pkg.round_score(79.75) AS r_79_75
  FROM dual;
