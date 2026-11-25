-- =====================================================================
-- FILE: 02_reg_constants_pkg.sql
-- PURPOSE: Phase 1 - Constants Package Specification
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

create or replace package reg_constants_pkg as
  -- Grade boundaries (R6)
  c_grade_a            constant number := 90;
  c_grade_b            constant number := 80;
  c_grade_c            constant number := 70;
  c_grade_d            constant number := 60;
  
  -- Score limits and rounding (R5)
  c_score_min          constant number := 0;
  c_score_max          constant number := 100;
  c_rounding_step      constant number := 0.5;
  
  -- GPA settings (R4, R7)
  c_gpa_divisor        constant number := 25;
  c_gpa_max            constant number := 4.00;
  c_gpa_min_500        constant number := 3.0;
  
  -- Tuition rate (R10)
  c_tuition_per_credit constant number := 150000;
  
  -- Status values (R1)
  c_status_active      constant varchar2(20) := 'Active';
  
  -- Audit Log Action Types (R8)
  c_action_enroll          constant varchar2(30) := 'ENROLL';
  c_action_enroll_reject   constant varchar2(30) := 'ENROLL_REJECTED';
  c_action_score           constant varchar2(30) := 'SCORE';
  c_action_score_reject    constant varchar2(30) := 'SCORE_REJECTED';
  c_action_gpa_update      constant varchar2(30) := 'GPA_UPDATE';
end reg_constants_pkg;
/

