-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Phase 1: Helper Functions
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN student_name     FORMAT A20
COLUMN avg_letter       FORMAT A10
COLUMN can_enroll_cs501 FORMAT A20
COLUMN unknown_student  FORMAT A16
COLUMN null_score_grade FORMAT A16
COLUMN check_9999       FORMAT A18
COLUMN check_1001_101   FORMAT A18
COLUMN check_1030_999   FORMAT A18

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2
IS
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
-- Purpose : returns the full name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID
--           does not exist
-- Rules   : none (helper used in messages)
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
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
END fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : free seats in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - Active enrollments,
--           or NULL if the course does not exist
-- Rules   : R3
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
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

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, NULL if nothing is graded
-- Rules   : R7 (input to the GPA calculation)
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_avg NUMBER;
BEGIN
    -- AVG ignores NULL scores and returns NULL when no row is graded
    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id;

    RETURN v_avg;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first rule that fails, in order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3 (via fn_seats_left), R4
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    c_min_gpa_500 CONSTANT students.gpa%TYPE := 3.0;   -- R4 threshold
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count       NUMBER;
BEGIN
    -- Student exists? (R1 needs the status)
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- R1
    IF NVL(v_status, 'X') != 'Active' THEN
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

    -- R2
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- R4: first digit of the number in the course code (CS501 -> 5)
    IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5'
       AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof that the functions work inside SQL
-- ------------------------------------------------------------
SELECT s.student_id,
       fn_student_name(s.student_id)                     AS student_name,
       s.gpa,
       fn_student_average(s.student_id)                  AS avg_score,
       fn_letter_grade(fn_student_average(s.student_id)) AS avg_letter,
       fn_seats_left(110)                                AS cs501_seats_left,
       fn_can_enroll(s.student_id, 110)                  AS can_enroll_cs501
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1016
ORDER  BY s.student_id;

-- Edge cases: unknown IDs and a NULL score
SELECT fn_student_name(9999)    AS unknown_student,
       fn_seats_left(999)       AS unknown_course_seats,
       fn_letter_grade(NULL)    AS null_score_grade,
       fn_student_average(9999) AS no_grades_average,
       fn_can_enroll(9999, 101) AS check_9999,
       fn_can_enroll(1001, 101) AS check_1001_101,
       fn_can_enroll(1030, 999) AS check_1030_999
FROM   dual;