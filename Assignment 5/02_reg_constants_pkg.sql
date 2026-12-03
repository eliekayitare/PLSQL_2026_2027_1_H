-- ===========================================
-- PACKAGE: reg_constants_pkg
-- Purpose: centralises all fixed values used by the
--          Registrar Module 2.0.
-- Public: constants only; no package body.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================
set serveroutput on
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- Grade boundaries (R6)
    c_grade_a              CONSTANT NUMBER := 90;
    c_grade_b              CONSTANT NUMBER := 80;
    c_grade_c              CONSTANT NUMBER := 70;
    c_grade_d              CONSTANT NUMBER := 60;
    c_pass_mark            CONSTANT NUMBER := 60;

    -- Score validation and rounding (R5)
    c_score_min            CONSTANT NUMBER := 0;
    c_score_max            CONSTANT NUMBER := 100;
    c_round_step           CONSTANT NUMBER := 0.5;

    -- GPA calculation (R7)
    c_gpa_divisor          CONSTANT NUMBER := 25;
    c_gpa_max              CONSTANT NUMBER := 4;

    -- 500-level eligibility (R4)
    c_500_level            CONSTANT NUMBER := 500;
    c_500_min_gpa          CONSTANT NUMBER := 3.0;

    -- Tuition (R10)
    c_tuition_per_credit   CONSTANT NUMBER := 150000;

    -- Status values used by the module
    c_active_status        CONSTANT VARCHAR2(20) := 'Active';

    -- Registrar log actions (R8)
    c_action_enroll        CONSTANT VARCHAR2(30) := 'ENROLL';
    c_action_enroll_rej    CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_action_score         CONSTANT VARCHAR2(30) := 'SCORE';
    c_action_score_rej     CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_action_gpa_update    CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
