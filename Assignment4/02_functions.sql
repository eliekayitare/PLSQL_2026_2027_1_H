-- This function converts a student's score into a letter grade from A to F
-- I used CASE to check the score ranges and return the appropriate grade
-- I also handled NULL scores so that they do not receive a letter grade
-- phase1
-- fn_letter_grade
-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER (enrollments.score%TYPE)
-- Returns : VARCHAR2 (A-F) or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Ikirezi Ange Monia | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade ( p_score IN enrollments.score%TYPE ) RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    END IF;
 
    RETURN CASE
               WHEN p_score >= 90 THEN 'A'
               WHEN p_score >= 80 THEN 'B'
               WHEN p_score >= 70 THEN 'C'
               WHEN p_score >= 60 THEN 'D'
               ELSE 'F'
           END;
END fn_letter_grade;
/
SHOW ERRORS
-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns a student's first and last name
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID
--           does not exist
-- Rules   : (support function used in messages for R1-R4)
-- Author  : Ikirezi Ange Monia | ID: 20251SEN323
-- ===========================================

-- This function returns a student's full name using their student ID
-- I used SELECT INTO to retrieve the first and last names and combined them into one name
-- I also handled NO_DATA_FOUND to return 'Unknown student' when the ID does not exist
CREATE OR REPLACE FUNCTION fn_student_name ( p_student_id IN students.student_id%TYPE ) RETURN VARCHAR2
IS
v_first students.first_name%TYPE;
v_last  students.last_name%TYPE;
BEGIN
    SELECT first_name, last_name
    INTO   v_first, v_last
    FROM   students
    WHERE  student_id = p_student_id;
 
    RETURN v_first || ' ' || v_last;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/
SHOW ERRORS
-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - Active enrollments,
-- or NULL if the course does not exist
-- Rules   : R3
-- Author  : Ikirezi Ange Monia | ID: 20251SEN323
-- ===========================================
-- This function calculates how many seats are remaining in a course
-- I first retrieved the maximum capacity and counted active enrollments then subtracted them to get the available seats
-- I also handled missing courses by returning NULL
CREATE OR REPLACE FUNCTION fn_seats_left ( p_course_id IN courses.course_id%TYPE ) RETURN NUMBER
IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
BEGIN
    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = p_course_id;
 
    SELECT COUNT(*)
    INTO   v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = 'Active';
 
    RETURN v_max - v_active;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/
SHOW ERRORS
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing is graded
-- Rules   : R7 (input for the GPA calculation)
-- Author  : Ikirezi Ange Monia | ID:20251SEN323
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average ( p_student_id IN students.student_id%TYPE ) RETURN NUMBER
IS
v_avg NUMBER;
BEGIN
-- AVG over zero rows returns NULL, so no exception handling is needed
    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;
 
    RETURN v_avg;
END fn_student_average;
/
SHOW ERRORS


-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
-- p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule, in this order:
-- 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
-- 'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3 (via fn_seats_left), R4
-- Author  : Ikirezi Ange Monia | ID: 20251SEN323
-- ===========================================
-- This function checks whether a student is allowed to enroll in a course
-- I checked the student's existence and status, course existence, duplicate enrollment, available seats and GPA requirement in order
-- It returns OK when all rules are satisfied or the first reason for rejection.
CREATE OR REPLACE FUNCTION fn_can_enroll ( p_student_id IN students.student_id%TYPE, p_course_id  IN courses.course_id%TYPE ) RETURN VARCHAR2
IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_existing    NUMBER;
BEGIN
-- Student exists?
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;
-- R1: only Active students
    IF NVL(v_status, '?') <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;
 
-- Course exists?
    BEGIN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;
 
-- R2: no second enrollment in the same course
    SELECT COUNT(*)
    INTO   v_existing
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;
 
    IF v_existing > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;
 
-- R3: capacity (reuses fn_seats_left)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;
 
-- R4: 500-level course = first digit of the number in the code is 5
    IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5'
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;
 
    RETURN 'OK';
END fn_can_enroll;
/
SHOW ERRORS
-- In this query, I tested how my five functions work together inside a SELECT statement
-- I used existing enrollments and courses to display student names, letter grades, averages, available seats, and enrollment eligibility
-- This helped me verify that the functions can be reused in SQL
SELECT e.enrollment_id,
       c.course_code,
       fn_seats_left(c.course_id) AS seats_left,
       fn_student_name(e.student_id) AS student_name,
       e.score,
       fn_letter_grade(e.score) AS letter_grade,
       fn_student_average(e.student_id) AS student_avg,
       fn_can_enroll(e.student_id, c.course_id) AS can_enroll
FROM   enrollments e
JOIN   courses c ON c.course_id = e.course_id
ORDER  BY e.enrollment_id
FETCH FIRST 10 ROWS ONLY;
-- I tested different situations using DUAL, including unknown student and course IDs, NULL scores, students without graded courses and enrollment requests 
-- This helped me check whether my functions handle unusual cases correctly
-- Edge cases: unknown student / course, NULL score, a new request
SELECT fn_student_name(9999) AS unknown_student, fn_seats_left(999) AS unknown_course_seats, fn_letter_grade(NULL) AS null_grade,
fn_student_average(9999) AS no_average, fn_can_enroll(1010, 103) AS check_1010_103, fn_can_enroll(9999, 101) AS check_9999_101
FROM   dual;