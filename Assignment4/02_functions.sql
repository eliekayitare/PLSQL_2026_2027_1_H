-- =====================================================================
-- Assignment 4 - Registrar Module
-- Script  : 02_functions.sql   (Phase 1 - helper functions)
-- Purpose : five read-only functions. None of them changes data, so
--           all of them can be called from SELECT statements.
-- Order   : fn_seats_left must exist before fn_can_enroll (it is called
--           by it), so the functions are created in that order.
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET AUTOCOMMIT OFF
SET LINESIZE 200
SET PAGESIZE 100

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6 (90+ A, 80-<90 B, 70-<80 C, 60-<70 D, <60 F)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2
DETERMINISTIC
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
SHOW ERRORS

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns "First Last" for a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 - first and last name, or 'Unknown student' when
--           the ID does not exist
-- Rules   : none (supports the message of R8/enrollment output)
-- Author  : Kibibi Consolee | ID: 20251SEN208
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
SHOW ERRORS

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : free places in a course = max_students minus the number of
--           Active enrollments
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER - seats left (0 or negative = no room), or NULL when
--           the course does not exist
-- Rules   : R3
-- Author  : Kibibi Consolee | ID: 20251SEN208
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
        RETURN NULL;           -- unknown course
END fn_seats_left;
/
SHOW ERRORS

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of all graded scores (score IS NOT NULL) of a
--           student, rounded to 2 decimals
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER - the average, or NULL when nothing is graded (also
--           NULL for an unknown student)
-- Rules   : R7 (this value is the input of the GPA calculation)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_avg NUMBER;
BEGIN
    -- An aggregate query always returns exactly one row, so there is no
    -- NO_DATA_FOUND here: AVG over zero rows is simply NULL.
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
-- Purpose : decides whether a student may enroll in a course and, if
--           not, says why. The checks run in a fixed order and the
--           first failing rule is returned.
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED', 'COURSE FULL' or
--           'GPA TOO LOW'
-- Rules   : R1 (Active only), R2 (no double enrollment),
--           R3 (capacity, via fn_seats_left), R4 (500-level needs GPA >= 3.0)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    c_active_status   CONSTANT students.status%TYPE := 'Active';
    c_restricted_lvl  CONSTANT NUMBER := 5;      -- 500-level courses
    c_min_gpa_lvl     CONSTANT NUMBER := 3.0;    -- GPA needed for them

    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
    v_seats  NUMBER;
BEGIN
    -- 1. student must exist
    BEGIN
        SELECT status, gpa
        INTO   v_status, v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. R1: only Active students
    IF NVL(v_status, 'none') <> c_active_status THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. course must exist
    BEGIN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. R2: not enrolled yet (any status: UNIQUE(student_id, course_id))
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. R3: room in the course (re-uses fn_seats_left)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. R4: first digit in the course code = 5  ->  GPA >= 3.0 needed
    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = c_restricted_lvl
       AND NVL(v_gpa, 0) < c_min_gpa_lvl THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/
SHOW ERRORS

-- ---------------------------------------------------------------------
-- Proof: every function called from SQL on real rows
-- ---------------------------------------------------------------------
COLUMN student_name FORMAT A20
COLUMN can_enroll_in_101 FORMAT A20

-- One SELECT that uses all five functions
SELECT e.enrollment_id,
       fn_student_name(e.student_id)                 AS student_name,
       c.course_code,
       e.score,
       fn_letter_grade(e.score)                      AS letter_grade,
       fn_seats_left(e.course_id)                    AS seats_left,
       fn_student_average(e.student_id)              AS student_average,
       fn_can_enroll(e.student_id, 101)              AS can_enroll_in_101
FROM   enrollments e
       JOIN courses c ON c.course_id = e.course_id
WHERE  e.student_id IN (1001, 1002, 1010, 1016)
ORDER  BY e.student_id, e.enrollment_id;

-- Seats left for every course (function used in the select list)
SELECT course_code, max_students, fn_seats_left(course_id) AS seats_left
FROM   courses
ORDER  BY course_code;

-- Edge cases: unknown IDs and NULL input
SELECT fn_student_name(9999)            AS unknown_student,
       fn_seats_left(999)               AS unknown_course_seats,
       fn_letter_grade(NULL)            AS grade_of_null,
       fn_student_average(1003)         AS avg_with_grades,
       fn_can_enroll(9999, 101)         AS test_no_student,
       fn_can_enroll(1030, 999)         AS test_no_course,
       fn_can_enroll(1001, 101)         AS test_already,
       fn_can_enroll(1016, 110)         AS test_gpa_low
FROM   dual;

-- Letter-grade boundaries (R6): 59.99 F | 60 D | 70 C | 80 B | 90 A
SELECT score_value, fn_letter_grade(score_value) AS grade
FROM   (SELECT 59.99 AS score_value FROM dual UNION ALL
        SELECT 60    FROM dual UNION ALL
        SELECT 70    FROM dual UNION ALL
        SELECT 80    FROM dual UNION ALL
        SELECT 90    FROM dual UNION ALL
        SELECT 100   FROM dual);