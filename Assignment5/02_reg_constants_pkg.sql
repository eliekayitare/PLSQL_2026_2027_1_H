-- ============================================================
-- Script 02 - Phase 1: reg_constants_pkg (specification only)
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--           c_pass_mark, c_score_min, c_score_max, c_score_step,
--           c_gpa_divisor, c_gpa_max, c_min_gpa_advanced,
--           c_advanced_level, c_tuition_per_credit,
--           c_student_active, c_enrollment_active,
--           c_act_enroll, c_act_enroll_rejected, c_act_score,
--           c_act_score_rejected, c_act_gpa_update
-- Rules   : R1, R4, R5, R6, R7, R8, R10
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: a package specification only, holding every fixed
-- value as a CONSTANT whose name starts with c_.
-- My approach: a package needs a body only when it contains code
-- (functions or procedures). Constants live completely in the
-- specification, so no body is created. Other packages read them as
-- reg_constants_pkg.c_xxx, so a value is changed in exactly one place.
-- c_advanced_level (5) is my own extra constant for the first digit of
-- a 500-level course code (R4), so that digit is not typed in the code.
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

  -- R6: lower bound of each letter grade
  c_grade_a_min         CONSTANT NUMBER := 90;
  c_grade_b_min         CONSTANT NUMBER := 80;
  c_grade_c_min         CONSTANT NUMBER := 70;
  c_grade_d_min         CONSTANT NUMBER := 60;

  -- Pass mark (the lowest score that is not an F)
  c_pass_mark           CONSTANT NUMBER := 60;

  -- R5: score range and rounding step
  c_score_min           CONSTANT NUMBER := 0;
  c_score_max           CONSTANT NUMBER := 100;
  c_score_step          CONSTANT NUMBER := 0.5;

  -- R7: GPA formula
  c_gpa_divisor         CONSTANT NUMBER := 25;
  c_gpa_max             CONSTANT NUMBER := 4;

  -- R4: 500-level courses need this GPA; first digit of the course number
  c_min_gpa_advanced    CONSTANT NUMBER := 3.0;
  c_advanced_level      CONSTANT NUMBER := 5;

  -- R10: tuition per credit (RWF)
  c_tuition_per_credit  CONSTANT NUMBER := 150000;

  -- R1: status values used by the module
  c_student_active      CONSTANT VARCHAR2(20) := 'Active';
  c_enrollment_active   CONSTANT VARCHAR2(20) := 'Active';

  -- R8: the five log action names
  c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
SHOW ERRORS

-- ============================================================
-- TEST for the report: show that the package exists, has NO body,
-- and that its constants can be read from PL/SQL.
-- (Package constants cannot be typed directly inside a SELECT, so an
-- anonymous block prints them.)
-- ============================================================
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG'
ORDER BY object_type;

BEGIN
  DBMS_OUTPUT.PUT_LINE('Grade A starts at   : ' || reg_constants_pkg.c_grade_a_min);
  DBMS_OUTPUT.PUT_LINE('Grade D starts at   : ' || reg_constants_pkg.c_grade_d_min);
  DBMS_OUTPUT.PUT_LINE('Score range         : ' || reg_constants_pkg.c_score_min
                       || ' to ' || reg_constants_pkg.c_score_max);
  DBMS_OUTPUT.PUT_LINE('Rounding step       : ' || reg_constants_pkg.c_score_step);
  DBMS_OUTPUT.PUT_LINE('GPA divisor / max   : ' || reg_constants_pkg.c_gpa_divisor
                       || ' / ' || reg_constants_pkg.c_gpa_max);
  DBMS_OUTPUT.PUT_LINE('Min GPA 500-level   : ' || reg_constants_pkg.c_min_gpa_advanced);
  DBMS_OUTPUT.PUT_LINE('Tuition per credit  : ' || reg_constants_pkg.c_tuition_per_credit);
  DBMS_OUTPUT.PUT_LINE('Active status       : ' || reg_constants_pkg.c_student_active);
  DBMS_OUTPUT.PUT_LINE('Log actions         : ' || reg_constants_pkg.c_act_enroll || ', '
                       || reg_constants_pkg.c_act_enroll_rejected || ', '
                       || reg_constants_pkg.c_act_score || ', '
                       || reg_constants_pkg.c_act_score_rejected || ', '
                       || reg_constants_pkg.c_act_gpa_update);
END;
/