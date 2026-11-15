-- ============================================================
-- Script 02 - Phase 1: Helper functions
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: return the letter grade of a score (90+ A, 80-89 B,
-- 70-79 C, 60-69 D, below 60 F) and NULL when the score is NULL.
-- My approach: an IF / ELSIF chain. The NULL test is FIRST, because a NULL
-- fails every comparison and would otherwise fall into the final ELSE ('F').
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2 IS
BEGIN
  IF p_score IS NULL THEN
    RETURN NULL;
  ELSIF p_score >= 90 THEN
    RETURN 'A';
  ELSIF p_score >= 80 THEN
    RETURN 'B';
  ELSIF p_score >= 70 THEN
    RETURN 'C';
  ELSIF p_score >= 60 THEN
    RETURN 'D';
  ELSE
    RETURN 'F';
  END IF;
END fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the full name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (first name + last name), or 'Unknown student'
--           when the ID does not exist
-- Rules   : (supports R8 messages)
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: first and last name, or 'Unknown student'.
-- My approach: SELECT INTO the concatenated name. If the ID does not exist,
-- SELECT INTO raises NO_DATA_FOUND and the handler returns the text.
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
  v_name VARCHAR2(120);
BEGIN
  SELECT first_name || ' ' || last_name
  INTO   v_name
  FROM   students
  WHERE  student_id = p_student_id;
  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still available in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments),
--           NULL when the course does not exist
-- Rules   : R3
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: max_students minus the number of Active enrollments,
-- NULL if the course does not exist.
-- My approach: first read max_students (NO_DATA_FOUND means the course does
-- not exist, so I return NULL), then COUNT only the 'Active' enrollments.
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_taken NUMBER;
BEGIN
  SELECT max_students
  INTO   v_max
  FROM   courses
  WHERE  course_id = p_course_id;

  SELECT COUNT(*)
  INTO   v_taken
  FROM   enrollments
  WHERE  course_id = p_course_id
  AND    status = 'Active';

  RETURN v_max - v_taken;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimal places), NULL if nothing is graded
-- Rules   : R7 (used by pr_recalculate_gpa)
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: average of the graded scores rounded to 2 decimals,
-- NULL if the student has no graded course.
-- My approach: AVG ignores NULL scores, and AVG over zero rows returns NULL
-- (it does not raise NO_DATA_FOUND), so no exception handler is needed.
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks all enrollment rules for a student and a course
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK' or the FIRST failed rule: 'STUDENT NOT FOUND',
--           'STUDENT NOT ACTIVE', 'COURSE NOT FOUND', 'ALREADY ENROLLED',
--           'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: return 'OK' or the first rule that fails, in the
-- order given in the assignment.
-- My approach: I check the rules in that exact order and RETURN as soon as
-- one fails, so the first failure wins. It returns VARCHAR2, not BOOLEAN,
-- so it can be used in a SELECT and can tell WHICH rule failed.
-- R3 reuses fn_seats_left (no repeated logic). For R4 the first digit of
-- the course code is found with REGEXP_SUBSTR(code, '[0-9]'); if it is 5
-- the GPA must be at least 3.0 (a NULL GPA is treated as too low).
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  v_status  students.status%TYPE;
  v_gpa     students.gpa%TYPE;
  v_code    courses.course_code%TYPE;
  v_already NUMBER;
BEGIN
  
  BEGIN
    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'STUDENT NOT FOUND';
  END;

  
  IF NVL(v_status, 'x') <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;


  BEGIN
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'COURSE NOT FOUND';
  END;

  
  SELECT COUNT(*)
  INTO   v_already
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    course_id  = p_course_id;
  IF v_already > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;

  
  IF REGEXP_SUBSTR(v_code, '[0-9]') = '5' AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- ===========================================
-- TEST: calling every function from SQL
-- Author : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: one SELECT that calls each function at least once on
-- real rows, to prove they work inside SQL.
-- My approach: one SELECT over the first 10 enrollments that uses all five
-- functions in one row (every result here should be 'ALREADY ENROLLED' for
-- fn_can_enroll because these students are already in these courses).
SELECT e.enrollment_id,
       fn_student_name(e.student_id)             AS student_name,
       e.score,
       fn_letter_grade(e.score)                  AS letter_grade,
       fn_student_average(e.student_id)           AS student_avg,
       fn_seats_left(e.course_id)                 AS seats_left,
       fn_can_enroll(e.student_id, e.course_id)   AS can_enroll
FROM   enrollments e
WHERE  e.enrollment_id <= 10
ORDER BY e.enrollment_id;


SELECT 1010 AS student_id, 103 AS course_id, fn_can_enroll(1010, 103) AS result FROM dual
UNION ALL
SELECT 1001, 101, fn_can_enroll(1001, 101) FROM dual
UNION ALL
SELECT 1030, 999, fn_can_enroll(1030, 999) FROM dual
UNION ALL
SELECT 1016, 110, fn_can_enroll(1016, 110) FROM dual;

SELECT fn_student_name(9999) AS unknown_student_test FROM dual;
SELECT 9999, 101, fn_can_enroll(9999, 101) FROM dual