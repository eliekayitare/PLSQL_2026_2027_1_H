-- =====================================================================
-- Assignment 4 - Registrar Module
-- Script  : 03_procedures.sql   (Phase 2 - core procedures)
-- Purpose : the procedures that change data. They never COMMIT or
--           ROLLBACK (R9): the calling program decides.
-- Order   : pr_log_action and pr_round_score first, because the other
--           procedures call them.
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET AUTOCOMMIT OFF
SET LINESIZE 200
SET PAGESIZE 100

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes ONE row into REGISTRAR_LOG (the single place where
--           logging happens; every other procedure calls this one)
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE    DEFAULT NULL
-- Returns : n/a (procedure). logged_by (USER) and logged_at (SYSDATE)
--           are filled by the column defaults of the table.
-- Rules   : R8 (R9: no COMMIT / ROLLBACK)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
    c_max_details CONSTANT PLS_INTEGER := 400;   -- size of the details column
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, c_max_details));
END pr_log_action;
/
SHOW ERRORS

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 and hands it back in the
--           same parameter (87.3 -> 87.5, 91.2 -> 91, 87.25 -> 87.5)
-- Params  : p_score IN OUT NUMBER   (NULL stays NULL)
-- Returns : n/a (procedure) - the result comes back through p_score
-- Rules   : R5 (rounding part)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
    c_step CONSTANT NUMBER := 0.5;
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score / c_step) * c_step;
    END IF;
END pr_round_score;
/
SHOW ERRORS

-- Short test block for 2.2: a variable holding 87.3 must hold 87.5 afterwards
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before pr_round_score : ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After  pr_round_score : ' || v_score);

    -- more cases: tie, round down, boundaries, NULL
    FOR r IN (SELECT 91.2 AS x FROM dual UNION ALL SELECT 87.25 FROM dual
              UNION ALL SELECT 87.2 FROM dual UNION ALL SELECT 0 FROM dual
              UNION ALL SELECT 99.8 FROM dual UNION ALL SELECT 100 FROM dual) LOOP
        v_score := r.x;
        pr_round_score(v_score);
        DBMS_OUTPUT.PUT_LINE(RPAD(r.x, 8) || ' -> ' || v_score);
    END LOOP;

    v_score := NULL;
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('NULL     -> ' || NVL(TO_CHAR(v_score), 'NULL'));
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if fn_can_enroll says 'OK'.
--           Otherwise nothing is inserted. Either way the attempt is
--           logged through pr_log_action.
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
--                        'Enrolled: [student name] in [course code]' or
--                        'Rejected: [reason]'
-- Returns : n/a (procedure)
-- Rules   : R1, R2, R3, R4 (all through fn_can_enroll), R8, R9
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result VARCHAR2(30);
    v_code   courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        BEGIN
            INSERT INTO enrollments
                   (enrollment_id, student_id, course_id,
                    enrollment_date, grade, score, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    TRUNC(SYSDATE), NULL, NULL, 'Active');
        EXCEPTION
            WHEN DUP_VAL_ON_INDEX THEN
                -- another session enrolled the same student between the
                -- check and the insert: treat it as rule R2
                v_result := 'ALREADY ENROLLED';
        END;
    END IF;

    IF v_result = 'OK' THEN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_code);
        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
        p_message := 'Rejected: ' || v_result;
    END IF;
END pr_enroll_student;
/
SHOW ERRORS

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its letter grade
--           for one enrollment, and logs the outcome.
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  enrollments.score%TYPE
--           p_message       OUT VARCHAR2
--                           e.g. 'Score saved: 87.5 (B)' or
--                           'Rejected: ...'
-- Returns : n/a (procedure)
-- Rules   : R5 (0-100, rounded with pr_round_score), R6 (via
--           fn_letter_grade), R8 (via pr_log_action), R9
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    c_min_score CONSTANT NUMBER := 0;
    c_max_score CONSTANT NUMBER := 100;

    v_score     enrollments.score%TYPE;
    v_old_score enrollments.score%TYPE;
    v_grade     enrollments.grade%TYPE;
    v_student   enrollments.student_id%TYPE;
    v_course    enrollments.course_id%TYPE;

    -- 87.5 instead of 87.50, 91 instead of 91. (NULL -> 'none')
    FUNCTION fmt (p_n IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(RTRIM(TO_CHAR(p_n, 'FM9990.99'), '.'), 'none');
    END fmt;
BEGIN
    -- Look up student, course and old score for the log. An aggregate
    -- query never raises NO_DATA_FOUND: unknown enrollment -> NULLs.
    SELECT MAX(student_id), MAX(course_id), MAX(score)
    INTO   v_student, v_course, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    -- R5: score must be present and between 0 and 100
    IF p_score IS NULL OR p_score < c_min_score OR p_score > c_max_score THEN
        pr_log_action('SCORE_REJECTED', v_student, v_course,
                      'Enrollment ' || p_enrollment_id || ': invalid score '
                      || fmt(p_score) || ' (allowed ' || c_min_score || '-'
                      || c_max_score || ')');
        p_message := 'Rejected: score must be between ' || c_min_score
                     || ' and ' || c_max_score || ', score unchanged';
        RETURN;
    END IF;

    v_score := p_score;
    pr_round_score(v_score);                 -- R5: nearest 0.5
    v_grade := fn_letter_grade(v_score);     -- R6

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected: enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student, v_course,
                      'Enrollment ' || p_enrollment_id || ': old score '
                      || fmt(v_old_score) || ', new score ' || fmt(v_score)
                      || ' (' || v_grade || ')');
        p_message := 'Score saved: ' || fmt(v_score) || ' (' || v_grade || ')';
    END IF;
END pr_record_score;
/
SHOW ERRORS

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates the GPA of one student from fn_student_average
--           (GPA = average / 25, 2 decimals, max 4.00). Updates STUDENTS
--           and logs 'GPA_UPDATE' only when the value really changes.
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE   GPA before the call
--           p_new_gpa    OUT students.gpa%TYPE   GPA after the call
--           No graded course (or unknown student): nothing changes and
--           both OUT parameters hold the current GPA (NULL for an
--           unknown student).
-- Returns : n/a (procedure)
-- Rules   : R7, R8 (via pr_log_action), R9
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    c_divisor CONSTANT NUMBER := 25;
    c_max_gpa CONSTANT NUMBER := 4;

    v_current students.gpa%TYPE;
    v_new     students.gpa%TYPE;
    v_average NUMBER;
BEGIN
    p_old_gpa := NULL;
    p_new_gpa := NULL;

    SELECT gpa
    INTO   v_current
    FROM   students
    WHERE  student_id = p_student_id;        -- unknown student: handler below

    p_old_gpa := v_current;
    p_new_gpa := v_current;

    v_average := fn_student_average(p_student_id);

    IF v_average IS NOT NULL THEN            -- R7: only with a graded course
        v_new := LEAST(ROUND(v_average / c_divisor, 2), c_max_gpa);

        IF v_current IS NULL OR v_new <> v_current THEN
            UPDATE students
            SET    gpa = v_new
            WHERE  student_id = p_student_id;

            pr_log_action('GPA_UPDATE', p_student_id, NULL,
                          'GPA changed from '
                          || NVL(TO_CHAR(v_current, 'FM0.00'), 'none')
                          || ' to ' || TO_CHAR(v_new, 'FM0.00'));
            p_new_gpa := v_new;
        END IF;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL;                                -- OUT parameters stay NULL
END pr_recalculate_gpa;
/
SHOW ERRORS

-- Status of everything created so far
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER  BY object_type, object_name;