-- 02_functions.sql(Phase1)

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : [Chrissie] | ID: [20251SEN068]
-- ===========================================

-- I wrote this function to turn a score into a letter grade using rule R6.
--I check for NULL first, because a missing score has no grade and every
-- comparison with NULL would otherwise fall through to 'F'. After that I
-- test the scores from the highest limit to the lowest (90, 80, 70, 60),
-- so a score is given the first grade it qualifies for. Anything below 60
-- reaches the ELSE and becomes 'F'. The function only reads its parameter
-- and never changes data, so I can call it from a SELECT statement.
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2
IS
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
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (full name), or 'Unknown student' if the ID does not exist
-- Rules   : none
-- Author  : [Chrissie] | ID: [20251SEN068]
-- ===========================================

-- I wrote this function to get the full name of a student from the ID. I
-- join the first name and last name with a space and read them into a
-- variable with SELECT INTO. If the ID does not exist, SELECT INTO raises
-- NO_DATA_FOUND, so I catch it in the EXCEPTION part and return
-- 'Unknown student' instead of letting the error stop the caller. The
-- function only reads data, so I can use it inside a SELECT
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
RETURN VARCHAR2
IS
v_name VARCHAR2(101);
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
-- Returns : NUMBER (max_students minus Active enrollments), NULL if course not found
-- Rules   : R3
-- Author  : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this function to find how many seats are still free in a course.
-- First I read max_students of the course, then I count only the Active
-- enrollments of that course, because only Active ones take a seat (R3).
-- The answer is the first number minus the second. If the course does not
-- exist, the first SELECT INTO raises NO_DATA_FOUND and I return NULL, so
-- the caller can tell a missing course from a full one (0 seats). I did not
-- hardcode any value, and the function never changes data.
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
RETURN NUMBER
IS
v_max courses.max_students%TYPE;
v_active NUMBER;
BEGIN
SELECT max_students INTO v_max
FROM courses
WHERE course_id = p_course_id;

SELECT COUNT(*) INTO v_active
FROM enrollments
WHERE course_id = p_course_id
AND status = 'Active';

RETURN v_max - v_active;

EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN NULL;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing is graded
-- Rules   : R7 (the average part)
-- Author  : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this function to give the average of the scores a student
-- already has. I only use rows where the score is not NULL, so ungraded
-- courses do not pull the average down, and I round the result to 2
-- decimals. When the student has no graded course, AVG returns NULL (it
-- does not raise an error), so the function returns NULL, which
-- pr_recalculate_gpa can use to know there is nothing to calculate. It
-- only reads data, so I can call it from a SELECT.
CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
RETURN NUMBER
IS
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
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK' or the first failing reason)
-- Rules   : R1, R2, R3, R4
-- Author  : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this function to check the enrollment rules one by one, in the
-- order given in the assignment, and to return as soon as one of them
-- fails, so the caller always gets the first reason. I return a VARCHAR2
-- and not a BOOLEAN, because the text tells the reason and because a
-- BOOLEAN cannot be used in a SQL statement. For the capacity rule I call
-- fn_seats_left instead of repeating its logic. For R4 I take the first
-- digit of the number in the course code with REGEXP_SUBSTR, so it works
-- for any code format. A missing status or GPA does not pass the rules by
-- accident, because comparing with NULL would never be true. The function
-- only reads data.
CREATE OR REPLACE FUNCTION fn_can_enroll (p_student_id IN students.student_id%TYPE,
p_course_id  IN courses.course_id%TYPE)
RETURN VARCHAR2
IS
v_status  students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
v_count NUMBER;
    
BEGIN

BEGIN
SELECT status, gpa
INTO v_status, v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'STUDENT NOT FOUND';
END;
IF v_status IS NULL OR v_status <> 'Active' THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;
BEGIN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
END;
SELECT COUNT(*)
INTO v_count
FROM enrollments
WHERE student_id = p_student_id
AND course_id  = p_course_id;
IF v_count > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF;
IF fn_seats_left(p_course_id) <= 0 THEN
RETURN 'COURSE FULL';
END IF;
IF REGEXP_SUBSTR(v_code, '[0-9]') = '5'
AND (v_gpa IS NULL OR v_gpa < 3.0) THEN
RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END fn_can_enroll;
/

-- I call each of my five functions in a SELECT statement on real rows. fn_seats_left is used on the
-- courses table to show the free seats of every course. fn_student_name and
-- fn_student_average are used on the students table to show each student's full
-- name and average score (the average is empty for students with no graded
-- course). fn_letter_grade is used on the enrollments table to show the letter
-- for each score. fn_can_enroll is used on enrollments to show what the answer
-- is for each student and course pair. None of these functions changes data, so
-- they can be called from SELECT statements.

-- fn_letter_grade
SELECT enrollment_id, score, fn_letter_grade(score) AS letter
FROM enrollments;

-- fn_student_name
SELECT student_id,
fn_student_name(student_id) AS full_name
FROM students;

-- fn_seats_left
SELECT course_code, max_students, fn_seats_left(course_id) AS seats_left
FROM courses;

-- fn_student_average
SELECT student_id,
fn_student_average(student_id) AS average_score
FROM students;

-- fn_can_enroll
SELECT student_id, course_id, fn_can_enroll(student_id, course_id) AS answer
FROM enrollments;


