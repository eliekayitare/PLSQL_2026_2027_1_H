-- ============================================================
-- FILE    : 02_reg_constants_pkg.sql
-- PHASE   : 1 - Constants package (10 pts)
-- ============================================================
-- PACKAGE : reg_constants_pkg
-- Purpose : the single place where every fixed value of the
--           Registrar Module is written down (R5-R10).
--           Specification only - it declares no code, so it
--           needs no body.
-- Public  : grade boundaries   c_grade_a_min .. c_grade_d_min
--           pass mark          c_pass_mark
--           score range        c_score_min, c_score_max
--           rounding step      c_round_step
--           GPA rules          c_gpa_divisor, c_gpa_max,
--                              c_min_gpa_500, c_course_level_500
--           money              c_tuition_per_credit, c_currency
--           status values      c_student_active,
--                              c_enrollment_active
--           log actions        c_action_enroll,
--                              c_action_enroll_rejected,
--                              c_action_score,
--                              c_action_score_rejected,
--                              c_action_gpa_update
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

   -- -------------------------------------------------------
   -- R6  letter grades: lower bound of each letter
   -- -------------------------------------------------------
   c_grade_a_min        CONSTANT NUMBER       := 90;
   c_grade_b_min        CONSTANT NUMBER       := 80;
   c_grade_c_min        CONSTANT NUMBER       := 70;
   c_grade_d_min        CONSTANT NUMBER       := 60;

   -- the pass mark is the lowest mark that still earns a letter
   -- other than F, so it is the D boundary
   c_pass_mark          CONSTANT NUMBER       := c_grade_d_min;

   -- -------------------------------------------------------
   -- R5  valid score range and rounding step
   -- -------------------------------------------------------
   c_score_min          CONSTANT NUMBER       := 0;
   c_score_max          CONSTANT NUMBER       := 100;
   c_round_step         CONSTANT NUMBER       := 0.5;

   -- -------------------------------------------------------
   -- R7  GPA formula:  average graded score / 25, max 4.00
   -- R4  500-level courses need at least this GPA
   -- -------------------------------------------------------
   c_gpa_divisor        CONSTANT NUMBER       := 25;
   c_gpa_max            CONSTANT NUMBER       := 4;
   c_gpa_decimals       CONSTANT NUMBER       := 2;
   c_min_gpa_500        CONSTANT NUMBER       := 3.0;
   c_course_level_500   CONSTANT NUMBER       := 500;

   -- -------------------------------------------------------
   -- R10 money
   -- -------------------------------------------------------
   c_tuition_per_credit CONSTANT NUMBER       := 150000;
   c_currency           CONSTANT VARCHAR2(5)  := 'RWF';

   -- -------------------------------------------------------
   -- R1, R3  status values used by the module
   -- -------------------------------------------------------
   c_student_active     CONSTANT VARCHAR2(20) := 'Active';
   c_enrollment_active  CONSTANT VARCHAR2(20) := 'Active';

   -- -------------------------------------------------------
   -- R8  the five log actions
   -- -------------------------------------------------------
   c_action_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
   c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
   c_action_score           CONSTANT VARCHAR2(30) := 'SCORE';
   c_action_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
   c_action_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

SHOW ERRORS PACKAGE reg_constants_pkg

PROMPT
PROMPT ==== Proof that the constants package compiled ====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_CONSTANTS_PKG';

PROMPT
PROMPT ==== The constants are readable from PL/SQL ====
SET SERVEROUTPUT ON
BEGIN
   DBMS_OUTPUT.PUT_LINE('A starts at        : ' || reg_constants_pkg.c_grade_a_min);
   DBMS_OUTPUT.PUT_LINE('Rounding step      : ' || reg_constants_pkg.c_round_step);
   DBMS_OUTPUT.PUT_LINE('GPA divisor / max  : ' || reg_constants_pkg.c_gpa_divisor
                        || ' / ' || reg_constants_pkg.c_gpa_max);
   DBMS_OUTPUT.PUT_LINE('Min GPA for 500s   : ' || reg_constants_pkg.c_min_gpa_500);
   DBMS_OUTPUT.PUT_LINE('Tuition per credit : ' || reg_constants_pkg.c_tuition_per_credit);
   DBMS_OUTPUT.PUT_LINE('Active status      : ' || reg_constants_pkg.c_student_active);
END;
/
