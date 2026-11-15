-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- FILE : 02_functions.sql
-- PHASE 1: HELPER FUNCTIONS
-- Author: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================


-- ============================================================
-- PHASE 1.1: FUNCTION fn_letter_grade
-- Purpose:
-- Converts a student's numerical score into a letter grade.
-- Parameters: p_score IN NUMBER
-- Returns: VARCHAR2 (A, B, C, D, F) or NULL.
-- Rules: R6
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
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
END;
/


-- ============================================================
-- PHASE 1.2: FUNCTION fn_student_name
-- Purpose:
-- Retrieves a student's first name and last name.
-- Parameters: p_student_id IN students.student_id%TYPE
-- Returns: VARCHAR2 (student's full name).
-- If the student does not exist, returns Unknown student.
-- Rules: None
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_name VARCHAR2(150);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/


-- ============================================================
-- PHASE 1.3: FUNCTION fn_seats_left
-- Purpose:
-- Calculates the number of remaining seats in a course.
-- Parameters: p_course_id IN courses.course_id%TYPE
-- Returns: NUMBER (remaining seats) or NULL.
-- Rules: R3
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_max_students NUMBER;
    v_active_count NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max_students - v_active_count;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/


-- ============================================================
-- PHASE 1.4: FUNCTION fn_student_average
-- Purpose:
-- Calculates the average of a student's graded scores.
-- Parameters: p_student_id IN students.student_id%TYPE
-- Returns: NUMBER (average score rounded to 2 decimal places).
-- Returns NULL when the student has no graded courses.
-- Rules: R7
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/


-- ============================================================
-- PHASE 1.5: FUNCTION fn_can_enroll
-- Purpose:
-- Checks whether a student is eligible to enroll in a course.
-- Parameters:
-- p_student_id IN students.student_id%TYPE
-- p_course_id IN courses.course_id%TYPE
-- Returns: VARCHAR2 ('OK' or the first failed rule).
-- Rules: R1, R2, R3 and R4.
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count NUMBER;
BEGIN

    -- Check whether the student exists.

    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;


    -- Rule R1: Only active students may enroll.

    IF NVL(v_status, 'UNKNOWN') <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;


    -- Check whether the course exists.

    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;


    -- Rule R2: Prevent duplicate enrollments.

    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;


    -- Rule R3: Check available course capacity.

    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;


    -- Rule R4: 500-level courses require GPA of at least 3.0.

    IF SUBSTR(
           REGEXP_SUBSTR(v_course_code, '[0-9]+'),
           1,
           1
       ) = '5'
       AND NVL(v_gpa, 0) < 3.0
    THEN
        RETURN 'GPA TOO LOW';
    END IF;


    -- All enrollment requirements have been satisfied.

    RETURN 'OK';

END;
/


-- ============================================================
-- PHASE 1: TEST ALL FIVE HELPER FUNCTIONS
-- Description:
-- These SELECT statements call every function at least once
-- using real records from the database.
-- ============================================================


-- TEST 1: Test fn_letter_grade.

SELECT
    course_code,
    fn_letter_grade(87.3) AS letter_grade
FROM courses;


-- TEST 2: Test fn_student_name.

SELECT
    student_id,
    fn_student_name(student_id) AS student_name
FROM students;


-- TEST 3: Test fn_seats_left.

SELECT
    course_id,
    course_code,
    fn_seats_left(course_id) AS seats_left
FROM courses;


-- TEST 4: Test fn_student_average.

SELECT
    student_id,
    fn_student_average(student_id) AS average_score
FROM students;


-- TEST 5: Test fn_can_enroll.

SELECT DISTINCT
    e.student_id,
    e.course_id,
    fn_can_enroll(
        e.student_id,
        e.course_id
    ) AS enrollment_status

FROM enrollments e;


-- ============================================================
-- END OF PHASE 0 AND PHASE 1
-- ============================================================
