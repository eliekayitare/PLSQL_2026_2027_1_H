-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 1: trg_support_pkg - error codes and maintenance mode
-- Author : Kwihangana Enock | ID: 20252SEN187
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: one error code per
--           rule, one place that builds the error messages, and
--           the maintenance-mode switch (R10)
-- Public  : c_err_invalid_student, c_err_student_not_active,
--           c_err_course_full, c_err_invalid_score,
--           c_err_grade_change, c_err_course_in_use,
--           c_err_capacity_too_low, c_err_maintenance_mode,
--           c_err_gpa_too_low,
--           raise_error, set_maintenance_mode,
--           is_maintenance_mode
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg
IS
    -- one error code per rule of the rules table
    c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;   -- R1
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;   -- R3
    c_err_course_full        CONSTANT PLS_INTEGER := -20103;   -- R4
    c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;   -- R5
    c_err_grade_change       CONSTANT PLS_INTEGER := -20105;   -- R6
    c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;   -- R9
    c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;   -- R9
    c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;   -- R10
    c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;   -- R11

    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL);

    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg
IS
    -- private: can only be changed through set_maintenance_mode
    g_maintenance_mode BOOLEAN := FALSE;

    -- ===========================================
    -- FUNCTION: error_text (private)
    -- Purpose : standard text for an error code
    -- Params  : p_code IN PLS_INTEGER (one of the c_err_ constants)
    -- Returns : VARCHAR2
    -- Rules   : R1, R3, R4, R5, R6, R9, R10, R11 (their messages)
    -- ===========================================
    FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE p_code
                   WHEN c_err_invalid_student    THEN 'Invalid student'
                   WHEN c_err_student_not_active THEN 'Student is not active'
                   WHEN c_err_course_full        THEN 'Course is full'
                   WHEN c_err_invalid_score      THEN 'Invalid score'
                   WHEN c_err_grade_change       THEN 'Grade cannot be changed without the score'
                   WHEN c_err_course_in_use      THEN 'Course is in use'
                   WHEN c_err_capacity_too_low   THEN 'Capacity too low'
                   WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on, enrollments are locked'
                   WHEN c_err_gpa_too_low        THEN 'GPA too low'
                   ELSE 'Registrar rule violated'
               END;
    END error_text;

    -- ===========================================
    -- PROCEDURE: raise_error
    -- Purpose : raises the error with the standard message, e.g.
    --           'ORA-20103: Course is full: CS202 has 25 of 25
    --            seats taken'
    -- Params  : p_code   IN PLS_INTEGER (c_err_ constant)
    --           p_detail IN VARCHAR2 DEFAULT NULL (added after ': ')
    -- Rules   : all rules with an error code
    -- ===========================================
    PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                           p_detail IN VARCHAR2 DEFAULT NULL)
    IS
    BEGIN
        IF p_detail IS NULL THEN
            RAISE_APPLICATION_ERROR(p_code, error_text(p_code));
        ELSE
            RAISE_APPLICATION_ERROR(p_code, error_text(p_code) || ': ' || p_detail);
        END IF;
    END raise_error;

    -- ===========================================
    -- PROCEDURE: set_maintenance_mode
    -- Purpose : switches maintenance mode on or off for this session
    -- Params  : p_on IN BOOLEAN (NULL is treated as FALSE)
    -- Rules   : R10
    -- ===========================================
    PROCEDURE set_maintenance_mode (p_on IN BOOLEAN)
    IS
    BEGIN
        g_maintenance_mode := NVL(p_on, FALSE);
    END set_maintenance_mode;

    -- ===========================================
    -- FUNCTION: is_maintenance_mode
    -- Purpose : tells the triggers whether maintenance mode is on
    -- Params  : none
    -- Returns : BOOLEAN
    -- Rules   : R10
    -- ===========================================
    FUNCTION is_maintenance_mode RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;
END trg_support_pkg;
/

-- ------------------------------------------------------------
-- Test 1: raise_error with two different codes. Each call is in
-- its own inner block; the handler checks that SQLCODE equals
-- the constant that was passed.
-- ------------------------------------------------------------
BEGIN
    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE = c_err_course_full');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;

    DBMS_OUTPUT.PUT_LINE('');

    BEGIN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'CS501 needs 3.0, student has 2.10');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE = c_err_gpa_too_low');
            ELSE
                DBMS_OUTPUT.PUT_LINE('FAIL');
            END IF;
    END;
END;
/

-- ------------------------------------------------------------
-- Test 2: maintenance mode starts OFF, can be switched ON and
-- OFF again (left OFF at the end)
-- ------------------------------------------------------------
DECLARE
    FUNCTION show (p_flag IN BOOLEAN) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE WHEN p_flag THEN 'ON' ELSE 'OFF' END;
    END show;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Maintenance at start    : '
                         || show(trg_support_pkg.is_maintenance_mode));
    trg_support_pkg.set_maintenance_mode(TRUE);
    DBMS_OUTPUT.PUT_LINE('After set_maintenance(TRUE) : '
                         || show(trg_support_pkg.is_maintenance_mode));
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('After set_maintenance(FALSE): '
                         || show(trg_support_pkg.is_maintenance_mode));
END;
/

-- ------------------------------------------------------------
-- Test 3: the Assignment 5 functions the triggers will reuse
-- ------------------------------------------------------------
SELECT reg_util_pkg.letter_grade(95)   AS grade_95,
       reg_util_pkg.letter_grade(88)   AS grade_88,
       reg_util_pkg.letter_grade(78.5) AS grade_78_5,
       reg_util_pkg.letter_grade(60)   AS grade_60,
       reg_util_pkg.letter_grade(59.5) AS grade_59_5,
       reg_util_pkg.letter_grade(NULL) AS grade_null,
       reg_util_pkg.round_score(87.3)  AS round_87_3,
       reg_util_pkg.round_score(87.2)  AS round_87_2,
       reg_util_pkg.round_score(89.75) AS round_89_75
FROM   dual;
