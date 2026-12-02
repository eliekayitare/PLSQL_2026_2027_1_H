-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : all fixed values of the module as constants
-- Public  : c_grade_a/b/c/d, c_pass_mark, c_min_score, c_max_score, c_rounding_step, c_gpa_divisor, c_max_gpa, c_min_gpa, c_status_active, c_action_* (5 log actions)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg AS
    c_grade_a                CONSTANT NUMBER := 90;
    c_grade_b                CONSTANT NUMBER := 80;
    c_grade_c                CONSTANT NUMBER := 70;
    c_grade_d                CONSTANT NUMBER := 60;
    c_pass_mark              CONSTANT NUMBER := 60;
    c_min_score              CONSTANT NUMBER := 0;
    c_max_score              CONSTANT NUMBER := 100;
    c_rounding_step          CONSTANT NUMBER := 0.5;
    c_gpa_divisor            CONSTANT NUMBER := 25;
    c_max_gpa                CONSTANT NUMBER := 4.0;
    c_min_gpa                CONSTANT NUMBER := 3.0;
    c_status_active          CONSTANT VARCHAR2(30) := 'Active';
    c_action_enroll          CONSTANT VARCHAR2(30) := 'enroll';
    c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'enroll_rejected';
    c_action_score           CONSTANT VARCHAR2(30) := 'score';
    c_action_score_rejected  CONSTANT VARCHAR2(30) := 'score_rejected';
    c_action_gpa_update      CONSTANT VARCHAR2(30) := 'gpa_update';
END reg_constants_pkg;
/