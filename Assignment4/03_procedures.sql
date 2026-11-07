-- =====================================================
-- SCRIPT: 03_procedures.sql
-- Purpose: Implements core database procedures.
-- Author: Mugisha Adore Christian  ID: 28859
-- =====================================================

-- 2.1: pr_log_action (Rule R8)
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
    INSERT INTO registrar_log (
        log_id, action, student_id, course_id, details
    ) VALUES (
        registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details
    );
END pr_log_action;
/

-- 2.2: pr_round_score (Rule R5)
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- 2.3: pr_enroll_student
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
) IS
    v_check VARCHAR2(100);
    v_name  VARCHAR2(100);
    v_code  COURSES.course_code%TYPE;
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);
    
    IF v_check = 'OK' THEN
        INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');
        
        v_name := fn_student_name(p_student_id);
        SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
        
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
        p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        p_message := 'Rejected: ' || v_check;
    END IF;
END pr_enroll_student;
/

-- 2.4: pr_record_score (Rules R5, R6)
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
) IS
    v_rounded_score NUMBER := p_score;
    v_grade         VARCHAR2(2);
    v_student_id    NUMBER;
    v_course_id     NUMBER;
    v_old_score     NUMBER;
BEGIN
    IF p_score < 0 OR p_score > 100 THEN
        BEGIN
            SELECT student_id, course_id, score INTO v_student_id, v_course_id, v_old_score
            FROM enrollments WHERE enrollment_id = p_enrollment_id;
        EXCEPTION WHEN NO_DATA_FOUND THEN 
            v_student_id := NULL; 
            v_course_id := NULL; 
        END;
        
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Score ' || p_score || ' out of bounds.');
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;
    
    pr_round_score(v_rounded_score);
    v_grade := fn_letter_grade(v_rounded_score);
    
    BEGIN
        SELECT student_id, course_id, score INTO v_student_id, v_course_id, v_old_score
        FROM enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN 
        NULL; 
    END;
    
    UPDATE enrollments
    SET score = v_rounded_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;
    
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment ID ' || p_enrollment_id || ' not found.');
        p_message := 'Rejected, enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id, 'Score updated from ' || NVL(TO_CHAR(v_old_score), 'None') || ' to ' || v_rounded_score || ' (' || v_grade || ')');
        p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
    END IF;
END pr_record_score;
/

-- 2.5: pr_recalculate_gpa (Rule R7)
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
) IS
    v_avg   NUMBER;
    v_curr  STUDENTS.gpa%TYPE;
BEGIN
    SELECT NVL(gpa, 0) INTO v_curr FROM students WHERE student_id = p_student_id;
    p_old_gpa := v_curr;
    
    v_avg := fn_student_average(p_student_id);
    
    IF v_avg IS NULL THEN
        p_new_gpa := v_curr;
        RETURN;
    END IF;
    
    p_new_gpa := ROUND(LEAST(v_avg / 25, 4.00), 2);
    
    IF p_new_gpa != v_curr THEN
        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;
        
        pr_log_action('GPA_UPDATE', p_student_id, NULL, 'GPA changed from ' || v_curr || ' to ' || p_new_gpa);
    END IF;
END pr_recalculate_gpa;
/


-- proceduer_test query:
SET SERVEROUTPUT ON;

DECLARE
    v_test_score NUMBER := 87.3;
    v_msg VARCHAR2(200);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Testing pr_round_score ---');
    DBMS_OUTPUT.PUT_LINE('Before rounding: ' || v_test_score);
    pr_round_score(v_test_score);
    DBMS_OUTPUT.PUT_LINE('After rounding: ' || v_test_score);

    DBMS_OUTPUT.PUT_LINE('--- Testing pr_enroll_student ---');
    pr_enroll_student(1001, 101, v_msg);
    DBMS_OUTPUT.PUT_LINE(v_msg);
    
    DBMS_OUTPUT.PUT_LINE('--- Testing pr_recalculate_gpa ---');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('Student 1001 GPA: ' || v_old_gpa || ' -> ' || v_new_gpa);
    
    ROLLBACK;
END;
/

