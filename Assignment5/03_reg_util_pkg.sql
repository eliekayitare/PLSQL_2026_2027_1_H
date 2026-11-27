-- ============================================================
-- Script 03 - Phase 2: reg_util_pkg (shared functions, overloading)
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions used by registrar_pkg and
--           report_pkg (grades, rounding, names, seats, money format)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Rules   : R1, R3, R5, R6
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: seven public functions, none of which changes
-- data, all usable inside a SELECT. student_name and seats_left each
-- exist in two versions (overloading).
--
-- OVERLOADING NOTE (how Oracle picks the version):
-- Oracle chooses the version at compile time from the call itself: the
-- number, the order and the datatype family of the arguments.
--   student_name(1001)                 -> one NUMBER      -> version 1
--   student_name('ange', 'iturinde')   -> two VARCHAR2    -> version 2
--   seats_left(103)                    -> a NUMBER        -> version 1
--   seats_left('CS202')                -> a VARCHAR2      -> version 2
-- Two versions that both take a single NUMBER would not work: the calls
-- look exactly the same, and the parameter names or the return type do
-- not count when Oracle matches a call, so the call would be ambiguous
-- and Oracle could not decide which one to run.
CREATE OR REPLACE PACKAGE reg_util_pkg IS

  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;

  -- version 1: by student ID
  FUNCTION student_name (p_student_id IN students.student_id%TYPE)
    RETURN VARCHAR2;
  -- version 2: built from the two name parts
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  -- version 1: by course ID
  FUNCTION seats_left (p_course_id IN courses.course_id%TYPE)
    RETURN NUMBER;
  -- version 2: by course code (calls version 1)
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/
SHOW ERRORS

-- My approach for the body: every number or status comes from
-- reg_constants_pkg. No function does INSERT/UPDATE/DELETE, no COMMIT,
-- so all of them can be called from SQL (R9).
CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- ----------------------------------------------------------
  -- letter_grade
  -- Purpose : converts a score to a letter grade
  -- Params  : p_score IN NUMBER
  -- Returns : 'A'-'F', or NULL when p_score is NULL
  -- Rules   : R6
  -- ----------------------------------------------------------
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                              THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min   THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min   THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min   THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min   THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  -- ----------------------------------------------------------
  -- round_score
  -- Purpose : rounds a score to the nearest rounding step (0.5)
  -- Params  : p_score IN NUMBER
  -- Returns : NUMBER (87.3 -> 87.5), NULL when p_score is NULL
  -- Rules   : R5
  -- ----------------------------------------------------------
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  -- ----------------------------------------------------------
  -- student_name (version 1)
  -- Purpose : first and last name of a student
  -- Params  : p_student_id IN students.student_id%TYPE
  -- Returns : VARCHAR2, or 'Unknown student' if the ID does not exist
  -- ----------------------------------------------------------
  FUNCTION student_name (p_student_id IN students.student_id%TYPE)
    RETURN VARCHAR2 IS
    v_name VARCHAR2(101);
  BEGIN
    SELECT first_name || ' ' || last_name
    INTO   v_name
    FROM   students
    WHERE  student_id = p_student_id;

    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  -- ----------------------------------------------------------
  -- student_name (version 2)
  -- Purpose : builds a name from two parts, trimmed, in proper case
  -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
  -- Returns : VARCHAR2 ('  aNGE ', ' iturinde' -> 'Ange Iturinde')
  -- ----------------------------------------------------------
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
  END student_name;

  -- ----------------------------------------------------------
  -- seats_left (version 1)
  -- Purpose : max_students minus the number of Active enrollments
  -- Params  : p_course_id IN courses.course_id%TYPE
  -- Returns : NUMBER, NULL if the course does not exist
  -- Rules   : R3
  -- ----------------------------------------------------------
  FUNCTION seats_left (p_course_id IN courses.course_id%TYPE)
    RETURN NUMBER IS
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
    AND    status    = reg_constants_pkg.c_enrollment_active;

    RETURN v_max - v_taken;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- ----------------------------------------------------------
  -- seats_left (version 2)
  -- Purpose : the same as version 1, but found by course code
  -- Params  : p_course_code IN VARCHAR2
  -- Returns : NUMBER, NULL if the course code does not exist
  -- Rules   : R3 (the calculation is NOT repeated: version 1 is called)
  -- ----------------------------------------------------------
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
    INTO   v_course_id
    FROM   courses
    WHERE  course_code = UPPER(TRIM(p_course_code));

    RETURN seats_left(v_course_id);   -- v_course_id is a NUMBER: version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- ----------------------------------------------------------
  -- format_rwf
  -- Purpose : shows an amount as text, e.g. 'RWF 1,500,000'
  -- Params  : p_amount IN NUMBER
  -- Returns : VARCHAR2, NULL when p_amount is NULL
  -- ----------------------------------------------------------
  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS

-- ============================================================
-- TEST 1: all functions in ONE SELECT, on real rows
-- (proves they can be called from SQL)
-- ============================================================
SELECT e.enrollment_id,
       e.score,
       reg_util_pkg.letter_grade(e.score)                   AS grade,
       reg_util_pkg.round_score(e.score + 0.3)              AS score_plus_rounded,
       reg_util_pkg.student_name(e.student_id)              AS name_v1,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
       c.course_code,
       reg_util_pkg.seats_left(e.course_id)                 AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)               AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)          AS course_tuition
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.enrollment_id <= 10
ORDER BY e.enrollment_id;

-- ============================================================
-- TEST 2: edge cases (NULL, unknown ID, unknown code, messy name)
-- ============================================================
SELECT reg_util_pkg.letter_grade(NULL)                   AS grade_of_null,
       reg_util_pkg.round_score(87.3)                    AS round_87_3,
       reg_util_pkg.round_score(91.2)                    AS round_91_2,
       reg_util_pkg.student_name(9999)                   AS unknown_student,
       reg_util_pkg.student_name('  aNGE ', ' iturinde') AS clean_name,
       reg_util_pkg.seats_left(999)                      AS seats_bad_id,
       reg_util_pkg.seats_left('XX999')                  AS seats_bad_code,
       reg_util_pkg.format_rwf(1500000)                  AS rwf_text
FROM   dual;

-- ============================================================
-- TEST 3: the grade boundaries (R6)
-- ============================================================
SELECT score,
       reg_util_pkg.letter_grade(score) AS grade
FROM  (SELECT 100 AS score FROM dual UNION ALL SELECT 90 FROM dual
       UNION ALL SELECT 89.5 FROM dual UNION ALL SELECT 80 FROM dual
       UNION ALL SELECT 79.5 FROM dual UNION ALL SELECT 70 FROM dual
       UNION ALL SELECT 69.5 FROM dual UNION ALL SELECT 60 FROM dual
       UNION ALL SELECT 59.5 FROM dual UNION ALL SELECT 0 FROM dual)
ORDER BY score DESC;

-- ============================================================
-- Status check of the two packages built so far
-- ============================================================
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY object_name, object_type;