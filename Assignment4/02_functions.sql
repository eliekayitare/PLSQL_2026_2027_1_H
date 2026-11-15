
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN enrollments.score%TYPE
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade(
  p_score IN enrollments.score%TYPE)
  RETURN VARCHAR2 DETERMINISTIC IS
BEGIN
  RETURN CASE
           WHEN p_score IS NULL THEN NULL
           WHEN p_score >= 90   THEN 'A'
           WHEN p_score >= 80   THEN 'B'
           WHEN p_score >= 70   THEN 'C'
           WHEN p_score >= 60   THEN 'D'
           ELSE 'F'
         END;
END fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns a student's first and last name
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID does not exist
-- Rules   : none (helper used in messages)
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name(
  p_student_id IN students.student_id%TYPE)
  RETURN VARCHAR2 IS
  v_name VARCHAR2(120);
BEGIN
  SELECT first_name || ' ' || last_name
    INTO v_name
    FROM students
   WHERE student_id = p_student_id;
  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : number of free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - Active enrollments; NULL if the course does not exist
-- Rules   : R3
-- Bisage Annah Melissa  ID:29800
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left(
  p_course_id IN courses.course_id%TYPE)
  RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_taken NUMBER;
BEGIN
  BEGIN
    SELECT max_students INTO v_max
      FROM courses
     WHERE course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END;

  SELECT COUNT(*) INTO v_taken
    FROM enrollments
   WHERE course_id = p_course_id
     AND status = 'Active';

  RETURN v_max - v_taken;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals; NULL if nothing is graded
-- Rules   : R7 (input to the GPA)
-- -- Bisage Annah Melissa  ID:29800
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average(
  p_student_id IN students.student_id%TYPE)
  RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
    INTO v_avg
    FROM enrollments
   WHERE student_id = p_student_id
     AND score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK', or the FIRST failing rule in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- -- Bisage Annah Melissa  ID:29800
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll(
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE)
  RETURN VARCHAR2 IS
  c_active  CONSTANT students.status%TYPE := 'Active';
  c_min_gpa CONSTANT NUMBER := 3.0;                   -- R4
  v_status  students.status%TYPE;
  v_gpa     students.gpa%TYPE;
  v_code    courses.course_code%TYPE;
  v_count   NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
      FROM students WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
  END;

  IF NVL(v_status, 'x') <> c_active THEN                -- R1
    RETURN 'STUDENT NOT ACTIVE';
  END IF;

  BEGIN
    SELECT course_code INTO v_code
      FROM courses WHERE course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*) INTO v_count                          -- R2
    FROM enrollments
   WHERE student_id = p_student_id AND course_id = p_course_id;
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;

  IF fn_seats_left(p_course_id) <= 0 THEN               -- R3
    RETURN 'COURSE FULL';
  END IF;

  -- R4: first digit of the number in the course code is 5 (e.g. CS501)
  IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = '5'
     AND NVL(v_gpa, 0) < c_min_gpa THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/

-- Compile check (expect no rows) and status (expect 5 x VALID)
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
SELECT object_name, status FROM user_objects
 WHERE object_name LIKE 'FN\_%' ESCAPE '\' ORDER BY object_name;


SELECT course_code, course_name, max_students,
       fn_seats_left(course_id) AS seats_left
  FROM courses
 ORDER BY course_code;


SELECT s.student_id,
       fn_student_name(s.student_id)                         AS student_name,
       fn_student_average(s.student_id)                      AS avg_score,
       fn_letter_grade(fn_student_average(s.student_id))     AS avg_letter,
       fn_can_enroll(s.student_id, 110)                      AS can_join_cs501
  FROM students s
 WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;

PROMPT === edge cases ===
SELECT fn_student_name(99999)      AS unknown_student,
       fn_seats_left(999)          AS missing_course,
       fn_letter_grade(NULL)       AS null_grade,
       fn_can_enroll(99999, 101)   AS no_student,
       fn_can_enroll(1010, 999)    AS no_course,
       fn_can_enroll(1001, 101)    AS already_enrolled
  FROM dual;