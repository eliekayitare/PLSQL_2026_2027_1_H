
-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Store fixed rules for Registrar Module 2.0
-- Public  : Grade limits, score rules, GPA rules,
--           tuition rate, statuses and log actions
-- Author  : Cyuzuzo Nyayiha Arsene
-- ID      : 20251SEN176
-- ===========================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries (R6)
    c_grade_a_min CONSTANT NUMBER := 90;
    c_grade_b_min CONSTANT NUMBER := 80;
    c_grade_c_min CONSTANT NUMBER := 70;
    c_grade_d_min CONSTANT NUMBER := 60;

    -- Minimum passing score
    c_pass_mark CONSTANT NUMBER := 60;

    -- Score validation and rounding (R5)
    c_score_min  CONSTANT NUMBER := 0;
    c_score_max  CONSTANT NUMBER := 100;
    c_score_step CONSTANT NUMBER := 0.5;

    -- GPA rules (R4 and R7)
    c_gpa_divisor      CONSTANT NUMBER := 25;
    c_gpa_max          CONSTANT NUMBER := 4.00;
    c_gpa_500_min      CONSTANT NUMBER := 3.00;

    -- Tuition rule (R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Student and enrollment statuses (R1 and R10)
    c_student_active    CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Logging actions (R8)
    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/


-- Phase 1: Test package constants
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Grade A minimum: ' ||
        reg_constants_pkg.c_grade_a_min
    );

    DBMS_OUTPUT.PUT_LINE(
        'Pass mark: ' ||
        reg_constants_pkg.c_pass_mark
    );

    DBMS_OUTPUT.PUT_LINE(
        'Score step: ' ||
        reg_constants_pkg.c_score_step
    );

    DBMS_OUTPUT.PUT_LINE(
        'Minimum GPA for 500-level courses: ' ||
        reg_constants_pkg.c_gpa_500_min
    );

    DBMS_OUTPUT.PUT_LINE(
        'Tuition per credit: RWF ' ||
        reg_constants_pkg.c_tuition_per_credit
    );

    DBMS_OUTPUT.PUT_LINE(
        'Active student status: ' ||
        reg_constants_pkg.c_student_active
    );
END;
/






