-- 02_reg_constants_pkg.sql (Phase 1)

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
-- c_pass_mark, c_score_min, c_score_max, c_score_step,
-- c_gpa_divisor, c_gpa_max, c_min_gpa_500, c_tuition_per_credit,
-- c_status_active, c_log_enroll, c_log_enroll_rejected,
-- c_log_score, c_log_score_rejected, c_log_gpa_update
-- Rules   : R1, R3 to R7, R10
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068
-- ===========================================
-- I wrote this package to keep every fixed value of the module in one
-- place. Each value is a CONSTANT, so it cannot be changed while the
-- program runs, and the other packages use it by name, for example
-- reg_constants_pkg.c_gpa_divisor, instead of typing the number again.
-- If a rule changes, I only edit it here. The package has only a
-- specification and no body, because constants need no code to run. I set
-- the pass mark to 60, because that is where the lowest passing grade (D)
-- starts in rule R6.

CREATE OR REPLACE PACKAGE reg_constants_pkg IS
c_grade_a_min  CONSTANT NUMBER := 90;
c_grade_b_min  CONSTANT NUMBER := 80;
c_grade_c_min  CONSTANT NUMBER := 70;
c_grade_d_min  CONSTANT NUMBER := 60;
c_pass_mark CONSTANT NUMBER := 60;

c_score_min    CONSTANT NUMBER := 0;
c_score_max    CONSTANT NUMBER := 100;
c_score_step   CONSTANT NUMBER := 0.5;

c_gpa_divisor  CONSTANT NUMBER := 25;
c_gpa_max CONSTANT NUMBER := 4.00;
c_min_gpa_500  CONSTANT NUMBER := 3.0;

c_tuition_per_credit CONSTANT NUMBER := 150000;

c_status_active CONSTANT VARCHAR2(20) := 'Active';

c_log_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
c_log_score CONSTANT VARCHAR2(30) := 'SCORE';
c_log_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- Testing the package reg_constants_pkg
SET SERVEROUTPUT ON
BEGIN
DBMS_OUTPUT.PUT_LINE('A min : ' || reg_constants_pkg.c_grade_a_min);
DBMS_OUTPUT.PUT_LINE('GPA max : ' || reg_constants_pkg.c_gpa_max);
DBMS_OUTPUT.PUT_LINE('Tuition/cr : ' || reg_constants_pkg.c_tuition_per_credit);
DBMS_OUTPUT.PUT_LINE('Active : ' || reg_constants_pkg.c_status_active);
END;
/
