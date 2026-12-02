-- 03_reg_util_pkg.sql (Phase 2)

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared functions used by the other packages (R5, R6)
-- Public : letter_grade, round_score, student_name (2 versions),
-- seats_left (2 versions), format_rwf
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068
-- ===========================================

-- Overloading in reg_util_pkg: student_name and seats_left each have two
-- versions with the same name. Oracle knows which one to run by looking at the
-- parameters I give in the call: how many there are and what their data types
-- are. For student_name, a call with one NUMBER (a student ID) runs version 1,
-- and a call with two VARCHAR2 values (first and last name) runs version 2. For
-- seats_left, a NUMBER (a course ID) runs version 1 and a VARCHAR2 (a course
-- code) runs version 2. Oracle decides this when the call is compiled. Two
-- versions that both take a single NUMBER parameter would not work, because
-- their signatures would be identical, so Oracle could not tell which one I
-- mean and the call would be ambiguous. Having a different return type or a
-- different parameter name is not enough to separate them, because the call
-- does not show either of those.

CREATE OR REPLACE PACKAGE reg_util_pkg IS
FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
FUNCTION student_name (p_first_name IN VARCHAR2,
p_last_name  IN VARCHAR2) RETURN VARCHAR2;
FUNCTION seats_left (p_course_id   IN NUMBER)   RETURN NUMBER;
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

-- 2.1 The body
-- Phase 2 (reg_util_pkg): I put the shared functions in this package so the
-- other packages can reuse them. Every limit and step comes from
-- reg_constants_pkg, so no fixed value is typed here. None of the functions
-- changes data, so they can be called from a SELECT. student_name and
-- seats_left are overloaded: each has two versions with different parameters.
-- The course-code version of seats_left calls the ID version, so the
-- calculation exists only once.
 CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS
-- letter_grade
-- Purpose: converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Rules  : R6
FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
BEGIN
RETURN CASE
WHEN p_score IS NULL THEN NULL
WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
ELSE 'F'
END;
END letter_grade;
-- round_score
-- Purpose: rounds a score to the nearest step (0.5)
-- Params : p_score IN NUMBER
-- Rules  : R5
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
BEGIN
RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
* reg_constants_pkg.c_score_step;
END round_score;

-- student_name (version 1)
-- Purpose: full name of a student found by ID, or 'Unknown student'
-- Params : p_student_id IN NUMBER
-- Rules  : none
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
v_name VARCHAR2(101);
BEGIN
SELECT first_name || ' ' || last_name
INTO v_name
FROM students
WHERE student_id = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
END student_name;

-- student_name (version 2)
-- Purpose: full name built from two text parts, trimmed, proper case
-- Params : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
-- Rules  : none
FUNCTION student_name (p_first_name IN VARCHAR2,
p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
BEGIN
RETURN INITCAP(TRIM(p_first_name)) || ' ' ||
INITCAP(TRIM(p_last_name));
END student_name;

-- seats_left (version 1)
-- Purpose: free seats of a course found by ID, NULL if no such course
-- Params : p_course_id IN NUMBER
-- Rules  : R3
FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
v_max courses.max_students%TYPE;
v_active NUMBER;
BEGIN
SELECT max_students
INTO v_max
FROM courses
WHERE course_id = p_course_id;
SELECT COUNT(*)
INTO v_active
FROM enrollments
WHERE course_id = p_course_id
AND status = reg_constants_pkg.c_status_active;
RETURN v_max - v_active;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;

-- seats_left (version 2)
-- Purpose: same as version 1, found by course code (calls version 1)
-- Params : p_course_code IN VARCHAR2
-- Rules  : R3
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
v_id courses.course_id%TYPE;
BEGIN
SELECT course_id
INTO v_id
FROM courses
WHERE course_code = p_course_code;
RETURN seats_left(v_id);
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN NULL;
END seats_left;

-- format_rwf
-- Purpose: shows an amount as text, e.g. 'RWF 1,500,000'
-- Params : p_amount IN NUMBER
-- Rules  : R10 (display only)
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
BEGIN
RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999');
END format_rwf;
END reg_util_pkg;
/

-- Phase 2 proof query: I call every public function of reg_util_pkg in one
-- SELECT on real rows of students, enrollments and courses, to show they work
-- inside SQL. student_name and seats_left are each used with both versions: by
-- ID and by two text parts, and by course ID and by course code. The two seats
-- columns must always match, because the code version calls the ID version.
-- letter_grade and round_score give an empty value for a missing score. For
-- format_rwf I use the tuition of each course (credits times the rate from
-- reg_constants_pkg), so the amounts are real.
SELECT s.student_id,
reg_util_pkg.student_name(s.student_id) AS name_v1,
reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
reg_util_pkg.letter_grade(e.score) AS letter,
reg_util_pkg.round_score(e.score) AS rounded,
reg_util_pkg.seats_left(e.course_id) AS seats_by_id,
reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
reg_util_pkg.format_rwf(c.credits * 150000) AS rwf
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
JOIN courses c ON c.course_id  = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1005;
