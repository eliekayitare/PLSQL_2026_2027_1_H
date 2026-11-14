-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Phase 2: Core Procedures
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN action    FORMAT A16
COLUMN details   FORMAT A62
COLUMN logged_by FORMAT A10
COLUMN logged_at FORMAT A20

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE    DEFAULT NULL
-- Rules   : R8, R9
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id,
                               details, logged_by, logged_at)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 (87.3 -> 87.5)
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student after checking every rule
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;

        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                TRUNC(SYSDATE), NULL, NULL, 'Active');

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_course_code);
        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_course_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
        p_message := 'Rejected: ' || v_result;
    END IF;
EXCEPTION
    -- safety net: the UNIQUE(student_id, course_id) constraint fired
    WHEN DUP_VAL_ON_INDEX THEN
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id,
                      'ALREADY ENROLLED');
        p_message := 'Rejected: ALREADY ENROLLED';
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  enrollments.score%TYPE
--           p_message       OUT VARCHAR2
-- Rules   : R5 (via pr_round_score), R6 (via fn_letter_grade), R8, R9
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    v_score      enrollments.score%TYPE := p_score;
    v_old_score  enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
BEGIN
    -- Read the current row for the log. MAX() always returns one row,
    -- so a missing ID is detected later by SQL%ROWCOUNT, not here.
    SELECT MAX(score), MAX(student_id), MAX(course_id)
    INTO   v_old_score, v_student_id, v_course_id
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    -- R5: range check
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': score '
                      || NVL(TO_CHAR(p_score), 'NULL')
                      || ' is outside 0-100, score unchanged');
        p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL')
                     || ' must be between 0 and 100';
        RETURN;
    END IF;

    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': old score '
                      || NVL(TO_CHAR(v_old_score), 'NULL')
                      || ' -> new score ' || v_score || ' (' || v_grade || ')');
        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    END IF;
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates and saves one student's GPA
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7 (via fn_student_average), R8, R9
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    c_score_per_point CONSTANT NUMBER := 25;   -- R7: average / 25
    c_max_gpa         CONSTANT NUMBER := 4;    -- R7: never above 4.00
    v_avg             NUMBER;
BEGIN
    SELECT gpa
    INTO   p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;

    v_avg := fn_student_average(p_student_id);

    -- no graded course: nothing changes
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / c_score_per_point, 2), c_max_gpa);

    IF p_old_gpa IS NULL OR p_new_gpa != p_old_gpa THEN
        UPDATE students
        SET    gpa = p_new_gpa
        WHERE  student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'NULL')
                      || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN   -- unknown student: nothing to do
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- ============================================================
-- Phase 2 tests (everything is rolled back at the end)
-- ============================================================

-- 2.2 pr_round_score: 87.3 must become 87.5
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/

-- 2.1, 2.3, 2.4, 2.5 together
DECLARE
    v_msg     VARCHAR2(200);
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
    v_enr_id  enrollments.enrollment_id%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- pr_log_action (named notation, defaults used) ---');
    pr_log_action(p_action => 'ENROLL', p_student_id => 1001);
    DBMS_OUTPUT.PUT_LINE('pr_log_action called with only 2 of 4 parameters');

    DBMS_OUTPUT.PUT_LINE('--- pr_enroll_student ---');
    pr_enroll_student(1012, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('1012 in 103 : ' || v_msg);
    pr_enroll_student(1012, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('1012 in 103 : ' || v_msg);
    pr_enroll_student(p_student_id => 9999, p_course_id => 101, p_message => v_msg);
    DBMS_OUTPUT.PUT_LINE('9999 in 101 : ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- pr_record_score ---');
    SELECT enrollment_id INTO v_enr_id
    FROM   enrollments
    WHERE  student_id = 1012 AND course_id = 103;
    pr_record_score(v_enr_id, 78.8, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr_id || ' score 78.8 : ' || v_msg);
    pr_record_score(v_enr_id, -4, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr_id || ' score -4   : ' || v_msg);
    pr_record_score(9999, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment 9999 score 50      : ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- pr_recalculate_gpa ---');
    pr_recalculate_gpa(1012, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('1012 GPA: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
    pr_recalculate_gpa(9999, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('9999 GPA (unknown student): '
                         || NVL(TO_CHAR(v_old_gpa, 'FM0.00'), 'NULL') || ' -> '
                         || NVL(TO_CHAR(v_new_gpa, 'FM0.00'), 'NULL'));
END;
/

-- What the procedures wrote to the log in this test
SELECT log_id, action, student_id, course_id, details, logged_by,
       TO_CHAR(logged_at, 'YYYY-MM-DD HH24:MI:SS') AS logged_at
FROM   registrar_log
ORDER  BY log_id;

-- R9: the caller decides. Undo the test.
ROLLBACK;