-- =====================================================
--  SCRIPT: 02_functions.sql
--  Purpose: Implements helper functions (fn_letter_grade,
--    fn_student_name, fn_seats_left,
--    fn_student_average, fn_can_enroll).
--  Author: Mugisha Adore Christian ID: 28859 
-- =====================================================

-- 1. fn_letter_grade
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2 IS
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

-- 2. fn_student_name
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN NUMBER
) RETURN VARCHAR2 IS
    v_name VARCHAR2(100);
BEGIN
    SELECT first_name || ' ' || last_name INTO v_name
    FROM students
    WHERE student_id = p_student_id;
    
    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END fn_student_name;
/

-- 3. fn_seats_left
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN NUMBER
) RETURN NUMBER IS
    v_max   COURSES.max_students%TYPE;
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

-- 4. fn_student_average
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN NUMBER
) RETURN NUMBER IS
    v_avg NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2) INTO v_avg
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;
      
    RETURN v_avg;
END fn_student_average;
/

-- 5. fn_can_enroll
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER
) RETURN VARCHAR2 IS
    v_count   NUMBER;
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_seats   NUMBER;
    v_level   CHAR(1);
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM students
    WHERE student_id = p_student_id;

    IF v_count = 0 THEN
        RETURN 'STUDENT NOT FOUND';
    END IF;

    SELECT status, NVL(gpa, 0) INTO v_status, v_gpa
    FROM students
    WHERE student_id = p_student_id;

    IF v_status != 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM courses
    WHERE course_id = p_course_id;

    IF v_count = 0 THEN
        RETURN 'COURSE NOT FOUND';
    END IF;

    SELECT course_code INTO v_code
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*) INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id  = p_course_id
      AND status     = 'Active';

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    v_seats := fn_seats_left(p_course_id);

    IF v_seats IS NOT NULL AND v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    v_level := SUBSTR(v_code, 3, 1);

    IF v_level = '5' THEN
        IF v_gpa < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- Query to Test functions: 
select
    e.enrollment_id,
    e.student_id,
    fn_student_name(e.student_id) AS student_name,
    courses.course_code,
    e.score,
    fn_letter_grade(e.score) AS letter_grade,
    fn_seats_left(e.course_id) AS seats_left,
    fn_student_average(e.student_id) AS student_average,
    fn_can_enroll(e.student_id, 110) AS can_enroll
from enrollments e
join courses c ON c.course_id = e.course_id
WHERE e.student_id BETWEEN 1001 AND 1005
ORDER BY e.student_id, c.course_code;