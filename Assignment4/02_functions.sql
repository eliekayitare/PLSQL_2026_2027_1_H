-- Assignment 4 | Phase 1 | Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : convert score into a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 grade A-F; NULL for NULL
-- Rules   : R6, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade(p_score IN NUMBER)
RETURN VARCHAR2 IS
BEGIN
  RETURN CASE WHEN p_score IS NULL THEN NULL
              WHEN p_score >= 90 THEN 'A'
              WHEN p_score >= 80 THEN 'B'
              WHEN p_score >= 70 THEN 'C'
              WHEN p_score >= 60 THEN 'D'
              ELSE 'F' END;
END;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : return student's full name or a fallback
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 name / 'Unknown student'
-- Rules   : R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name(
  p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2 IS
  v_name VARCHAR2(101);
BEGIN
  SELECT first_name || ' ' || last_name INTO v_name
  FROM students WHERE student_id = p_student_id;
  RETURN v_name;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : find course capacity remaining for active enrollments
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER seats remaining; NULL if course missing
-- Rules   : R3, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left(
  p_course_id IN courses.course_id%TYPE)
RETURN NUMBER IS
  v_seats courses.max_students%TYPE;
BEGIN
  SELECT c.max_students -
         (SELECT COUNT(*) FROM enrollments e
          WHERE e.course_id = c.course_id AND e.status = 'Active')
    INTO v_seats FROM courses c WHERE c.course_id = p_course_id;
  RETURN v_seats;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
END;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : calculate mean of non-NULL scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER average (2 decimals), NULL if none graded
-- Rules   : R7, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average(
  p_student_id IN students.student_id%TYPE)
RETURN NUMBER IS
  v_average NUMBER;
BEGIN
  SELECT ROUND(AVG(score),2) INTO v_average
  FROM enrollments WHERE student_id = p_student_id AND score IS NOT NULL;
  RETURN v_average;
END;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : check registration rules in required priority
-- Params  : p_student_id IN students.student_id%TYPE;
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or first failure message
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll(
  p_student_id IN students.student_id%TYPE,
  p_course_id IN courses.course_id%TYPE)
RETURN VARCHAR2 IS
  v_status students.status%TYPE;
  v_gpa students.gpa%TYPE;
  v_code courses.course_code%TYPE;
  v_count NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM students WHERE student_id = p_student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND'; END;
  IF v_status IS NULL OR v_status <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;
  BEGIN
    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND'; END;
  SELECT COUNT(*) INTO v_count FROM enrollments
  WHERE student_id = p_student_id AND course_id = p_course_id;
  IF v_count > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;
  IF fn_seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;
  -- First numeric digit in course code denotes the level (e.g. CS501).
  IF REGEXP_LIKE(v_code, '^[^0-9]*5[0-9][0-9]') AND
     (v_gpa IS NULL OR v_gpa < 3) THEN
    RETURN 'GPA TOO LOW';
  END IF;
  RETURN 'OK';
END;
/

PROMPT === PHASE 1: FUNCTION TESTS USING SELECT ===
SELECT fn_letter_grade(score) AS letter_grade FROM enrollments WHERE enrollment_id = 1;
SELECT fn_student_name(student_id) AS student_name FROM students WHERE student_id = 1001;
SELECT course_code, fn_seats_left(course_id) AS seats_left FROM courses WHERE course_id = 101;
SELECT fn_student_average(student_id) AS graded_average FROM students WHERE student_id = 1001;
SELECT fn_can_enroll(1010,103) AS enrollment_decision FROM dual;
