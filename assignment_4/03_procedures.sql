-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Script  : 03_procedures.sql  (Phase 2)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- No procedure here does COMMIT or ROLLBACK (R9). Only my test blocks
-- roll back, so the real data stays as it was.
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : adds one row to REGISTRAR_LOG
-- Params  : p_action     IN VARCHAR2
--           p_student_id IN NUMBER
--           p_course_id  IN NUMBER DEFAULT NULL
--           p_details    IN VARCHAR2 DEFAULT NULL
-- Rules   : R8, R9
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
) AS
BEGIN
    INSERT INTO registrar_log (
        log_id, action, student_id, course_id, details, logged_by, logged_at
    ) VALUES (
        registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
        p_details, USER, SYSDATE
    );
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER (value in, rounded value out)
-- Rules   : R5
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace procedure pr_round_score(p_score in out number) is
    v_hold number;
begin
    v_hold := round(p_score * 2) / 2;
    p_score := v_hold;
end;
/

-- test for pr_round_score
declare
    nam number := 87.3;
begin
    dbms_output.put_line('Before: ' || nam);
    pr_round_score(nam);
    dbms_output.put_line('After : ' || nam);
end;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls the student when fn_can_enroll says OK,
--           otherwise logs why it was rejected
-- Params  : p_student_id IN NUMBER
--           p_course_id  IN NUMBER
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
) AS
    v_check        VARCHAR2(100);
    v_student_name VARCHAR2(100);
    v_course_code  VARCHAR2(20);
BEGIN
    -- 1. call the validation function
    v_check := fn_can_enroll(p_student_id, p_course_id);
    IF v_check = 'OK' THEN
        -- student name and course code for the message
        v_student_name := fn_student_name(p_student_id);
        SELECT course_code INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
        -- 2. insert the new active enrollment
        INSERT INTO enrollments (
            enrollment_id, student_id, course_id, enrollment_date, status, score, grade
        ) VALUES (
            enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active', NULL, NULL
        );
        -- 3. log it
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrollment successful');
        -- 4. success message
        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        -- 5. rejected: log the reason
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        -- 6. rejection message
        p_message := 'Rejected: ' || v_check;
    END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : checks a score, rounds it, then saves it with its grade
-- Params  : p_enrollment_id IN NUMBER
--           p_score         IN NUMBER
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
) AS
    v_student_id    NUMBER;
    v_course_id     NUMBER;
    v_old_score     NUMBER;
    v_rounded_score NUMBER := p_score;
    v_letter_grade  VARCHAR2(4);
BEGIN
    -- 1. R5: score must be between 0 and 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        -- get student and course for the log if the enrollment exists
        BEGIN
            SELECT student_id, course_id INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id := NULL;
        END;
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Score ' || p_score || ' is out of bounds');
        p_message := 'Rejected: Score must be between 0 and 100';
        RETURN;
    END IF;
    -- 2. get the old score and the IDs
    BEGIN
        SELECT score, student_id, course_id INTO v_old_score, v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL,
                          'Enrollment ' || p_enrollment_id || ' not found');
            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;
    -- 3. round with pr_round_score
    v_rounded_score := p_score;
    pr_round_score(v_rounded_score);
    -- 4. letter grade with fn_letter_grade
    v_letter_grade := fn_letter_grade(v_rounded_score);
    -- 5. update the table
    UPDATE enrollments
    SET score = v_rounded_score,
        grade = v_letter_grade
    WHERE enrollment_id = p_enrollment_id;
    -- 6. check that a row was really updated
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected: enrollment not found';
        RETURN;
    END IF;
    -- 7. log the new score
    pr_log_action(
        'SCORE', v_student_id, v_course_id,
        'Old score: ' || NVL(TO_CHAR(v_old_score), 'None') || ', New score: ' || v_rounded_score
    );
    -- 8. success message
    p_message := 'Score saved: ' || v_rounded_score || ' (' || v_letter_grade || ')';
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA (average / 25, max 4.00)
-- Params  : p_student_id IN NUMBER
--           p_old_gpa    OUT NUMBER
--           p_new_gpa    OUT NUMBER
-- Rules   : R7, R8, R9
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
) AS
    v_avg     NUMBER;
    v_new_gpa NUMBER;
BEGIN
    -- 1. current GPA
    SELECT gpa INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;
    -- 2. average from fn_student_average
    v_avg := fn_student_average(p_student_id);
    -- 3. R7: no graded courses, nothing changes
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;
    -- 4. R7: average / 25, 2 decimals, never above 4.00
    v_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);
    -- 5. update and log if it changed
    IF v_new_gpa <> p_old_gpa OR p_old_gpa IS NULL THEN
        p_new_gpa := v_new_gpa;
        UPDATE students
        SET gpa = v_new_gpa
        WHERE student_id = p_student_id;
        pr_log_action(
            'GPA_UPDATE', p_student_id, NULL,
            'Old GPA: ' || p_old_gpa || ', New GPA: ' || v_new_gpa
        );
    ELSE
        p_new_gpa := v_new_gpa;
    END IF;
END pr_recalculate_gpa;
/

-- My test blocks (each one ends with a ROLLBACK)
DECLARE
    v_msg VARCHAR2(200);
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    pr_enroll_student(1010, 103, v_msg);   DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(1001, 101, v_msg);   DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(3, 91.2, v_msg);       DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(5, 105, v_msg);        DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(9999, 80, v_msg);      DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new);
    ROLLBACK;
END;
/
