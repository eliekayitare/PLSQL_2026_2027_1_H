-- PHASE 1: HELPER FUNCTIONS
-- ============================================================

-- ============================================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a score to a letter grade.
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2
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
-- FUNCTION: fn_student_name
-- Purpose : Returns a student's first and last name.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2; 'Unknown student' if ID does not exist
-- Rules   : R1, R2, R4 
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_first_name students.first_name%TYPE;
    v_last_name  students.last_name%TYPE;
BEGIN
    SELECT first_name, last_name
    INTO v_first_name, v_last_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_first_name || ' ' || v_last_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/

-- ============================================================
-- FUNCTION: fn_seats_left
-- Purpose : Returns course capacity minus Active enrollments.
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER; NULL if the course does not exist
-- Rules   : R3
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    v_max_students courses.max_students%TYPE;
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
-- FUNCTION: fn_student_average
-- Purpose : Returns average of a student's graded scores.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals; NULL if no graded score
-- Rules   : R7
-- Author : Uwase Helene Lissa | ID: 29009
-- ========================================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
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
-- FUNCTION: fn_can_enroll
-- Purpose : Checks whether a student can enroll in a course.
-- Params  : p_student_id IN students.student_id%TYPE ,  p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 status/rejection reason
-- Rules   : R1, R2, R3, R4
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_seats_left  NUMBER;
    v_duplicate   NUMBER;
BEGIN
    -- 1. Check whether the student exists.
    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. Student must be Active.
    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. Check whether the course exists.
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. Student must not already be enrolled in the course.
    SELECT COUNT(*)
    INTO v_duplicate
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id
      AND status = 'Active';

    IF v_duplicate > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. Course must have a seat.
    v_seats_left := fn_seats_left(p_course_id);

    IF v_seats_left <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. A 500-level course requires GPA >= 3.0.
    -- Example: CS501 -> the first digit of the numeric part is 5.
    IF SUBSTR(v_course_code, 3, 1) = '5' THEN
        IF NVL(v_gpa, 0) < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
END;
/

-- ============================================================
-- FUNCTION TESTS
-- Each required function is called at least once on real rows.
-- ============================================================

SELECT
    course_code,
    fn_seats_left(course_id) AS seats_left
FROM courses
ORDER BY course_id;

SELECT
    student_id,
    fn_student_name(student_id) AS student_name,
    fn_student_average(student_id) AS average_score
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
)
ORDER BY student_id;

SELECT
    score,
    fn_letter_grade(score) AS letter_grade
FROM enrollments
WHERE score IS NOT NULL
FETCH FIRST 10 ROWS ONLY;

SELECT
    student_id,
    fn_can_enroll(student_id, 101) AS enrollment_check
FROM students
FETCH FIRST 10 ROWS ONLY;