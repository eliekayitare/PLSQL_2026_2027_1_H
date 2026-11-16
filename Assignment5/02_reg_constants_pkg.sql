-- =====================================================================
-- FILE: 02_reg_constants_pkg.sql
-- PURPOSE: Phase 1 - Constants Package Specification
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS
  -- Grade boundaries (R6)
  c_grade_a            CONSTANT NUMBER := 90;
  c_grade_b            CONSTANT NUMBER := 80;
  c_grade_c            CONSTANT NUMBER := 70;
  c_grade_d            CONSTANT NUMBER := 60;
  
  -- Score limits and rounding (R5)
  c_score_min          CONSTANT NUMBER := 0;
  c_score_max          CONSTANT NUMBER := 100;
  c_rounding_step      CONSTANT NUMBER := 0.5;
  
  -- GPA settings (R4, R7)
  c_gpa_divisor        CONSTANT NUMBER := 25;
  c_gpa_max            CONSTANT NUMBER := 4.00;
  c_gpa_min_500        CONSTANT NUMBER := 3.0;
  
  -- Tuition rate (R10)
  c_tuition_per_credit CONSTANT NUMBER := 150000;
  
  -- Status values (R1)
  c_status_active      CONSTANT VARCHAR2(20) := 'Active';
  
  -- Audit Log Action Types (R8)
  c_action_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_action_enroll_reject   CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_action_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_action_score_reject    CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_action_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

