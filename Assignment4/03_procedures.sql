-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params : p_action IN registrar_log.action%TYPE
-- p_student_id IN registrar_log.student_id%TYPE
-- p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
-- p_details IN registrar_log.details%TYPE    DEFAULT NULL
-- Rules : R8, R9
-- Author : Ikirezi Ange Monia | ID: 20251SEN323
-- ============================================ 
-- This procedure records actions performed in the registrar module
-- I used INSERT to save the action, student ID, course ID and details in REGISTRAR_LOG
-- The sequence generates the log ID while USER and SYSDATE record who performed the action and when
CREATE OR REPLACE PROCEDURE pr_log_action ( p_action IN registrar_log.action%TYPE, p_student_id IN registrar_log.student_id%TYPE, 
p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL, p_details    IN registrar_log.details%TYPE   DEFAULT NULL) IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES
(registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/
SHOW ERRORS
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 (87.3 -> 87.5)
-- Params  : p_score IN OUT enrollments.score%TYPE
-- Rules   : R5, R9
-- Author  : Ikirezi Ange Monia | ID: 20251SEN323
-- ===========================================
-- This procedure rounds a score to the nearest 0.5. I used the formula ROUND(score * 2) / 2 to achieve the required rounding 
-- The IN OUT parameter allows me to return the rounded score through the same variable
CREATE OR REPLACE PROCEDURE pr_round_score ( p_score IN OUT enrollments.score%TYPE)
IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/
SHOW ERRORS
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student after checking all enrollment rules
-- Params  : p_student_id IN  students.student_id%TYPE
-- p_course_id  IN  courses.course_id%TYPE
-- p_message    OUT VARCHAR2
-- Rules: R1-R4 (via fn_can_enroll), R8 (via pr_log_action), R9
-- Author:Ikirezi Ange Monia | ID:20251SEN323
-- ===========================================
-- This procedure enrolls a student after checking all enrollment rules through fn_can_enroll
-- If the request is valid, I insert a new enrollment and log the successful action
-- Otherwise, I record the rejection and return a message explaining why the enrollment failed
CREATE OR REPLACE PROCEDURE pr_enroll_student ( p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE, p_message OUT VARCHAR2)
IS
v_result VARCHAR2(30);
v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);
 
    IF v_result = 'OK' THEN
        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;
 
        INSERT INTO enrollments
            (enrollment_id, student_id, course_id, enrollment_date,
             status, grade, score)
        VALUES
            (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE),
             'Active', NULL, NULL);
 
        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_course_code);
 
        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_course_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
        p_message := 'Rejected: ' || v_result;
    END IF;
EXCEPTION
WHEN DUP_VAL_ON_INDEX THEN
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id,
                      'ALREADY ENROLLED');
        p_message := 'Rejected: ALREADY ENROLLED';
END pr_enroll_student;
/
SHOW ERRORS
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
-- p_score IN  enrollments.score%TYPE
-- p_message OUT VARCHAR2
-- Rules: R5 (via pr_round_score), R6 (via fn_letter_grade),
-- R8 (via pr_log_action), R9
-- Author: Ikirezi Ange Monia | ID: 20251SEN323
-- ==============================================
-- This procedure validates, rounds and saves a student's score
-- I first check whether the score is within 0–100 then use pr_round_score and fn_letter_grade before updating the enrollment
-- I also log successful or rejected attempts and return an appropriate message
CREATE OR REPLACE PROCEDURE pr_record_score ( p_enrollment_id IN  enrollments.enrollment_id%TYPE, p_score IN  enrollments.score%TYPE, p_message OUT VARCHAR2)
IS
    v_score      enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
BEGIN
    SELECT MAX(score), MAX(student_id), MAX(course_id)
    INTO   v_old_score, v_student_id, v_course_id
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
 
    -- R5: range check
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': score '
                      || NVL(TO_CHAR(p_score), 'NULL')
                      || ' outside 0-100, score unchanged');
        p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL')
                     || ' must be between 0 and 100, score unchanged';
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
        p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': old score '
                      || NVL(TO_CHAR(v_old_score), 'none')
                      || ' -> new score ' || v_score || ' (' || v_grade || ')');
        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    END IF;
END pr_record_score;
/
SHOW ERRORS
-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from graded scores
-- Params  : p_student_id IN  students.student_id%TYPE
-- p_old_gpa OUT students.gpa%TYPE
-- p_new_gpa OUT students.gpa%TYPE
-- Rules : R7 (via fn_student_average), R8 (via pr_log_action), R9
-- Author: Ikirezi Ange Monia | ID: 20251SEN323
-- ==============================================
-- This procedure recalculates a student's GPA using the average of graded courses
-- I used fn_student_average and applied rule R7 to obtain the new GPA
-- I update and log the GPA only when it changes while keeping the old GPA if no graded courses are available
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa ( p_student_id IN  students.student_id%TYPE, p_old_gpa OUT students.gpa%TYPE, p_new_gpa OUT students.gpa%TYPE)
IS
    v_avg NUMBER;
BEGIN
    SELECT gpa
    INTO   p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;
 
    v_avg := fn_student_average(p_student_id);
 
-- R7: no graded course -> nothing changes
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;
 
    p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4);
 
    IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
        UPDATE students
        SET    gpa = p_new_gpa
        WHERE  student_id = p_student_id;
 
        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'none')
                      || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN       -- student does not exist
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/
SHOW ERRORS
-- I tested pr_round_score using 87.3 to verify that the procedure rounds it to 87.5
-- I displayed the score before and after calling the procedure to confirm that the rounding worked correctly
DECLARE
    v_score enrollments.score%TYPE := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/