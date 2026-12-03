-- ===========================================
-- FILE: 02_trg_support_pkg.sql
-- PHASE: 1 - Trigger Support Package
-- Purpose: centralises trigger error codes/messages
--          and Registrar maintenance mode.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON

PROMPT =========================================================
PROMPT PHASE 1 - TRG_SUPPORT_PKG
PROMPT =========================================================

CREATE OR REPLACE PACKAGE trg_support_pkg IS

    -- Rule error codes required by Assignment 6.
    c_err_invalid_student      CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active   CONSTANT PLS_INTEGER := -20102;
    c_err_course_full          CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score        CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change         CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use        CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low     CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode     CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low          CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    );

    FUNCTION is_maintenance_mode
        RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

    g_maintenance_mode BOOLEAN := FALSE;

    -- --------------------------------------------------------
    -- Private function: standard text for each trigger error.
    -- The caller supplies a detail that is appended to this common message.
    -- --------------------------------------------------------
    FUNCTION standard_message(
        p_code IN PLS_INTEGER
    ) RETURN VARCHAR2
    IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student';
            WHEN c_err_student_not_active THEN
                RETURN 'Student is not Active';
            WHEN c_err_course_full THEN
                RETURN 'Course is full';
            WHEN c_err_invalid_score THEN
                RETURN 'Invalid score';
            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot be changed without changing the score';
            WHEN c_err_course_in_use THEN
                RETURN 'Course is in use';
            WHEN c_err_capacity_too_low THEN
                RETURN 'Course capacity is too low';
            WHEN c_err_maintenance_mode THEN
                RETURN 'Registrar is in maintenance mode';
            WHEN c_err_gpa_too_low THEN
                RETURN 'GPA is too low for a 500-level course';
            ELSE
                RETURN 'Registrar trigger error';
        END CASE;
    END standard_message;


    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(4000);
    BEGIN
        v_message := standard_message(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;


    PROCEDURE set_maintenance_mode(
        p_on IN BOOLEAN
    )
    IS
    BEGIN
        g_maintenance_mode := p_on;
    END set_maintenance_mode;


    FUNCTION is_maintenance_mode
        RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/

PROMPT
PROMPT Testing two error codes in separate inner blocks:
PROMPT

DECLARE
BEGIN
    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Test student'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'Test 1 SQLCODE = ' || SQLCODE
            );
            DBMS_OUTPUT.PUT_LINE(
                'Test 1 SQLERRM = ' || SQLERRM
            );

            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('Test 1: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 1: FAIL');
            END IF;
    END;

    BEGIN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'CS202 has reached capacity'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'Test 2 SQLCODE = ' || SQLCODE
            );
            DBMS_OUTPUT.PUT_LINE(
                'Test 2 SQLERRM = ' || SQLERRM
            );

            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('Test 2: PASS');
            ELSE
                DBMS_OUTPUT.PUT_LINE('Test 2: FAIL');
            END IF;
    END;
END;
/

PROMPT
PROMPT Testing Assignment 5 utility functions:
SELECT
    reg_util_pkg.letter_grade(87.3) AS letter_grade,
    reg_util_pkg.round_score(87.3) AS rounded_score
FROM dual;

PROMPT Expected: letter_grade = B, rounded_score = 87.5
