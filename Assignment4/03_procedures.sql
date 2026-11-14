-- Assignment 4 | Phase 2 | Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : record a registrar action with user and timestamp
-- Params  : p_action IN registrar_log.action%TYPE;
--           p_student_id IN registrar_log.student_id%TYPE;
--           p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL;
--           p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action(
  p_action IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details IN registrar_log.details%TYPE DEFAULT NULL)
IS
BEGIN
  INSERT INTO registrar_log(log_id, action, student_id, course_id,
                            details, logged_by, logged_at)
  VALUES(registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
         p_details, USER, SYSDATE);
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : round a score to the nearest half point
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score(p_score IN OUT NUMBER) IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END;
/

PROMPT === PHASE 2: IN OUT PARAMETER DEMO ===
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('Rounded 87.3 to ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : validate enrollment, insert if permitted, log outcome
-- Params  : p_student_id IN students.student_id%TYPE;
--           p_course_id IN courses.course_id%TYPE;
--           p_message OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student(
  p_student_id IN students.student_id%TYPE,
  p_course_id IN courses.course_id%TYPE,
  p_message OUT VARCHAR2)
IS
  v_result VARCHAR2(50);
  v_code courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id,p_course_id);
  IF v_result <> 'OK' THEN
    pr_log_action('ENROLL_REJECTED',p_student_id,p_course_id,v_result);
    p_message := 'Rejected: ' || v_result;
    RETURN;
  END IF;
  SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
  INSERT INTO enrollments(enrollment_id, student_id, course_id,
                          enrollment_date, grade, score, status)
  VALUES(enrollment_seq.NEXTVAL, p_student_id, p_course_id,
         SYSDATE, NULL, NULL, 'Active');
  pr_log_action('ENROLL',p_student_id,p_course_id,'Enrollment created');
  p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN
    pr_log_action('ENROLL_REJECTED',p_student_id,p_course_id,'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validate, round, save score and grade, log outcome
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE;
--           p_score IN NUMBER; p_message OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score(
  p_enrollment_id IN enrollments.enrollment_id%TYPE,
  p_score IN NUMBER,
  p_message OUT VARCHAR2)
IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id enrollments.course_id%TYPE;
  v_old_score enrollments.score%TYPE;
  v_score NUMBER := p_score;
  v_rows NUMBER;
BEGIN
  -- Find the row before validation so rejected actions carry student/course IDs.
  BEGIN
    SELECT student_id,course_id,score
      INTO v_student_id,v_course_id,v_old_score
    FROM enrollments WHERE enrollment_id = p_enrollment_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    pr_log_action('SCORE_REJECTED',NULL,NULL,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
    RETURN;
  END;
  IF v_score IS NULL OR v_score < 0 OR v_score > 100 THEN
    pr_log_action('SCORE_REJECTED',v_student_id,v_course_id,
                  'Invalid score ' || NVL(TO_CHAR(v_score),'NULL') ||
                  ' for enrollment ' || p_enrollment_id);
    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;
  pr_round_score(v_score);
  UPDATE enrollments SET score = v_score, grade = fn_letter_grade(v_score)
  WHERE enrollment_id = p_enrollment_id;
  v_rows := SQL%ROWCOUNT;
  IF v_rows = 0 THEN
    pr_log_action('SCORE_REJECTED',v_student_id,v_course_id,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  ELSE
    pr_log_action('SCORE',v_student_id,v_course_id,
                  'Enrollment ' || p_enrollment_id || ': ' ||
                  NVL(TO_CHAR(v_old_score),'NULL') || ' -> ' || TO_CHAR(v_score));
    p_message := 'Score saved: ' || TO_CHAR(v_score) ||
                 ' (' || fn_letter_grade(v_score) || ')';
  END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : apply GPA formula only when graded courses exist
-- Params  : p_student_id IN students.student_id%TYPE;
--           p_old_gpa OUT students.gpa%TYPE;
--           p_new_gpa OUT students.gpa%TYPE
-- Rules   : R7, R8, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
  p_student_id IN students.student_id%TYPE,
  p_old_gpa OUT students.gpa%TYPE,
  p_new_gpa OUT students.gpa%TYPE)
IS
  v_average NUMBER;
BEGIN
  SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
  p_new_gpa := p_old_gpa;
  v_average := fn_student_average(p_student_id);
  IF v_average IS NULL THEN RETURN; END IF;
  p_new_gpa := LEAST(4,ROUND(v_average/25,2));
  IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
    pr_log_action('GPA_UPDATE',p_student_id,NULL,
                  NVL(TO_CHAR(p_old_gpa),'NULL') || ' -> ' || p_new_gpa);
  END IF;
EXCEPTION WHEN NO_DATA_FOUND THEN
  p_old_gpa := NULL;
  p_new_gpa := NULL;
END;
/
