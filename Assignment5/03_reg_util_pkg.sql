-- =====================================================================
-- FILE: 03_reg_util_pkg.sql
-- PACKAGE: reg_util_pkg
-- Purpose: Shared read-only helper functions and overloaded utilities
-- Public:  letter_grade, round_score, student_name (2 versions),
--  seats_left (2 versions), format_rwf
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS

  FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score(p_score NUMBER) RETURN NUMBER;
  FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    ELSIF p_score >= reg_constants_pkg.c_grade_a THEN
      RETURN 'A';
    ELSIF p_score >= reg_constants_pkg.c_grade_b THEN
      RETURN 'B';
    ELSIF p_score >= reg_constants_pkg.c_grade_c THEN
      RETURN 'C';
    ELSIF p_score >= reg_constants_pkg.c_grade_d THEN
      RETURN 'D';
    ELSE
      RETURN 'F';
    END IF;
  END letter_grade;

  FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_rounding_step) * reg_constants_pkg.c_rounding_step;
  END round_score;

  FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT first_name || ' ' || last_name
      INTO v_name
      FROM students
     WHERE student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
    v_max   courses.max_students%TYPE;
    v_taken NUMBER;
  BEGIN
    SELECT max_students
      INTO v_max
      FROM courses
     WHERE course_id = p_course_id;

    SELECT COUNT(*)
      INTO v_taken
      FROM enrollments
     WHERE course_id = p_course_id
       AND status = reg_constants_pkg.c_status_active;

    RETURN v_max - v_taken;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
      INTO v_id
      FROM courses
     WHERE course_code = p_course_code;
    RETURN seats_left(v_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TO_CHAR(ROUND(p_amount), 'FM999,999,999,999');
  END format_rwf;

END reg_util_pkg;
/

SELECT
  reg_util_pkg.student_name(s.student_id) AS name_by_id,
  reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
  c.course_code,
  e.score,
  reg_util_pkg.round_score(e.score) AS rounded,
  reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS grade,
  reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
  reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
  reg_util_pkg.format_rwf(c.credits * reg_constants_pkg.c_tuition_per_credit) AS tuition
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id
WHERE ROWNUM <= 5;

-- Oracle matches calls by parameter count and types; two single-NUMBER versions clash because Oracle cannot tell them apart.