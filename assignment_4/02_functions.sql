-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Script  : 02_functions.sql  (Phase 1)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- These functions only read data, they never change it (R9).
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : turns a score into a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace FUNCTION fn_letter_grade(p_score in number) return varchar2 is
begin
    if p_score is null then
        return Null;
    end if;
    case
        when p_score >= 90 then return 'A';
        when p_score >= 80 then return 'B';
        when p_score >= 70 then return 'C';
        when p_score >= 60 then return 'D';
        else return 'F';
    end case;
end;
/

-- calling the function from SQL
SELECT student_id, score, fn_letter_grade(score) AS letter_grade
FROM enrollments;

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : gives the full name (first + last) of a student
-- Params  : p_student_id IN NUMBER
-- Returns : VARCHAR2 'First Last', or 'Unknown student'
--           if the ID is not in the table
-- Rules   : none directly (used for the messages)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace function fn_student_name(p_student_id in number) return varchar2 is
    v_first_name VARCHAR2(50);
    v_last_name  VARCHAR2(50);
begin
    select first_name, last_name into v_first_name, v_last_name
    from students
    where student_id = p_student_id;
    return v_first_name || ' ' || v_last_name;
EXCEPTION
    when no_data_found then
        return 'Unknown student';
end;
/

SELECT student_id, first_name, last_name, fn_student_name(student_id) AS full_name
FROM students;
SELECT fn_student_name(9999) AS missing_student FROM dual;

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : how many seats are still free in a course
-- Params  : p_course_id IN NUMBER
-- Returns : VARCHAR2 holding max_students - Active enrollments;
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace function fn_seats_left(p_course_id in number) return varchar2 is
    v_seats_available number;
begin
    select c.max_students - count(e.status) INTO v_seats_available
    from courses c
    left join enrollments e on e.course_id = c.course_id AND upper(e.status) = 'ACTIVE'
    where c.course_id = p_course_id
    group by c.max_students;
    return v_seats_available;
exception
    when no_data_found then
        return NULL;
end;
/

select course_name, fn_seats_left(course_id)
from courses
where course_id = 101;

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of the scores a student already has
-- Params  : p_student_id IN NUMBER
-- Returns : VARCHAR2 holding the average (2 decimals);
--           NULL if the student has nothing graded
-- Rules   : R7 (average part)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace function fn_student_average(p_student_id in number) return varchar2 is
    v_average number;
begin
    select round(avg(score), 2) into v_average
    from enrollments
    where student_id = p_student_id;
    return v_average;
exception
    when no_data_found then
        return NULL;
end;
/

select first_name, last_name, fn_student_average(student_id) AS average_score
from students;

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks the enrollment rules and returns the first one that fails
-- Params  : p_student_id IN NUMBER
--           p_course_id  IN NUMBER
-- Returns : VARCHAR2: 'OK' or one of 'STUDENT NOT FOUND',
--           'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER
) RETURN VARCHAR2 IS
    v_student_status students.status%TYPE;
    v_course_code    courses.course_code%TYPE;
    v_dummy          NUMBER;
    v_seats          NUMBER;
    v_gpa            NUMBER;
BEGIN
    -- 1. does the student exist? (also get status and GPA)
    BEGIN
        SELECT status, gpa INTO v_student_status, v_gpa
        FROM students WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- 2. R1: student must be Active
    IF UPPER(v_student_status) != 'ACTIVE' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. does the course exist?
    BEGIN
        SELECT course_code INTO v_course_code
        FROM courses WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- 4. R2: student must not be enrolled already
    BEGIN
        SELECT 1 INTO v_dummy
        FROM enrollments
        WHERE student_id = p_student_id AND course_id = p_course_id;
        RETURN 'ALREADY ENROLLED';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
        WHEN TOO_MANY_ROWS THEN
            RETURN 'ALREADY ENROLLED';
    END;

    -- 5. R3: course must have a free seat (fn_seats_left)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats IS NULL OR v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. R4: 500-level courses need a GPA of at least 3.0
    IF REGEXP_SUBSTR(v_course_code, '[0-9]') = '5' THEN
        IF v_gpa IS NULL OR v_gpa < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
end;
/

SELECT fn_can_enroll(1010, 103) AS enrollment_check
FROM dual;
