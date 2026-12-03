--Phase 1: 02_reg_constants_pkg.sql
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  -- Letter grade lower bounds (R6)
  c_grade_a_min        CONSTANT NUMBER := 90;
  c_grade_b_min        CONSTANT NUMBER := 80;
  c_grade_c_min        CONSTANT NUMBER := 70;
  c_grade_d_min        CONSTANT NUMBER := 60;
  c_pass_mark          CONSTANT NUMBER := 60;

  -- Score range and rounding (R5)
  c_min_score          CONSTANT NUMBER := 0;
  c_max_score          CONSTANT NUMBER := 100;
  c_round_step         CONSTANT NUMBER := 0.5;

  -- GPA (R7)
  c_gpa_divisor        CONSTANT NUMBER := 25;
  c_gpa_max            CONSTANT NUMBER := 4;

  -- 500-level rule (R4)
  c_advanced_level     CONSTANT VARCHAR2(1) := '5';
  c_min_gpa_advanced   CONSTANT NUMBER := 3.0;

  -- Tuition (R10)
  c_tuition_per_credit CONSTANT NUMBER := 150000;

  -- Status values (R1, R3)
  c_student_active     CONSTANT VARCHAR2(10) := 'Active';
  c_enrollment_active  CONSTANT VARCHAR2(10) := 'Active';

  -- Log actions (R8)
  c_act_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rej     CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score          CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rej      CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update     CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/