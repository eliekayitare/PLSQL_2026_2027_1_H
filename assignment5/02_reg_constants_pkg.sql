-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 1: reg_constants_pkg
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A14
COLUMN status      FORMAT A8

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined
--           once (grade boundaries, score range, GPA formula,
--           tuition rate, status values, log action names)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min,
--           c_grade_d_min, c_pass_mark,
--           c_score_min, c_score_max, c_score_step,
--           c_gpa_divisor, c_gpa_max, c_gpa_decimals,
--           c_min_gpa_500_level, c_restricted_level,
--           c_tuition_per_credit,
--           c_status_active,
--           c_log_enroll, c_log_enroll_rejected, c_log_score,
--           c_log_score_rejected, c_log_gpa_update
-- Note    : specification only - there is no code to run,
--           so the package needs no body.
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg
IS
    -- R6: lower bound of each letter grade (below D = F)
    c_grade_a_min        CONSTANT NUMBER := 90;
    c_grade_b_min        CONSTANT NUMBER := 80;
    c_grade_c_min        CONSTANT NUMBER := 70;
    c_grade_d_min        CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;   -- lowest passing score (D)

    -- R5: valid score range and rounding step
    c_score_min          CONSTANT NUMBER := 0;
    c_score_max          CONSTANT NUMBER := 100;
    c_score_step         CONSTANT NUMBER := 0.5;

    -- R7: GPA = average score / 25, 2 decimals, never above 4.00
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_gpa_max            CONSTANT NUMBER := 4;
    c_gpa_decimals       CONSTANT PLS_INTEGER := 2;

    -- R4: 500-level courses (first digit of the course number = 5)
    --     need a GPA of at least 3.0
    c_restricted_level   CONSTANT PLS_INTEGER := 5;
    c_min_gpa_500_level  CONSTANT NUMBER := 3.0;

    -- R10: tuition per credit in RWF
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- R1, R3, R10: status used for students and enrollments
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    -- R8: action names allowed in REGISTRAR_LOG.action
    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- ------------------------------------------------------------
-- Proof 1: only a PACKAGE exists, no PACKAGE BODY
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG'
ORDER  BY object_type;

-- ------------------------------------------------------------
-- Proof 2: the constants can be read from PL/SQL
-- (SQL cannot read package constants directly, so this is
--  an anonymous block)
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('Grade bounds  : A ' || reg_constants_pkg.c_grade_a_min
                         || ', B ' || reg_constants_pkg.c_grade_b_min
                         || ', C ' || reg_constants_pkg.c_grade_c_min
                         || ', D ' || reg_constants_pkg.c_grade_d_min
                         || ', pass ' || reg_constants_pkg.c_pass_mark);
    DBMS_OUTPUT.PUT_LINE('Score range   : ' || reg_constants_pkg.c_score_min
                         || ' - ' || reg_constants_pkg.c_score_max
                         || ', step ' || reg_constants_pkg.c_score_step);
    DBMS_OUTPUT.PUT_LINE('GPA           : avg / ' || reg_constants_pkg.c_gpa_divisor
                         || ', max ' || reg_constants_pkg.c_gpa_max
                         || ', ' || reg_constants_pkg.c_gpa_decimals || ' decimals');
    DBMS_OUTPUT.PUT_LINE('500-level     : first digit ' || reg_constants_pkg.c_restricted_level
                         || ', min GPA ' || reg_constants_pkg.c_min_gpa_500_level);
    DBMS_OUTPUT.PUT_LINE('Tuition       : ' || reg_constants_pkg.c_tuition_per_credit
                         || ' per credit');
    DBMS_OUTPUT.PUT_LINE('Status        : ' || reg_constants_pkg.c_status_active);
    DBMS_OUTPUT.PUT_LINE('Log actions   : ' || reg_constants_pkg.c_log_enroll
                         || ', ' || reg_constants_pkg.c_log_enroll_rejected
                         || ', ' || reg_constants_pkg.c_log_score
                         || ', ' || reg_constants_pkg.c_log_score_rejected
                         || ', ' || reg_constants_pkg.c_log_gpa_update);
END;
/