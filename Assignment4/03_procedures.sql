--PHASE 2: CORE PROCEDURES
--2.1 pr_log_action 
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE   DEFAULT NULL)
IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details, USER, SYSDATE);
END pr_log_action;
/
--Checking if pr_log_action works
BEGIN
  pr_log_action('ENROLL', 1010, 103, 'Test row');
  pr_log_action('GPA_UPDATE', 1001);
END;
/
--2.2 (4 pts). pr_round_score.

CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/
--Checking if pr_round_score works:
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before the call: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After the call : ' || v_score);
END;
/
--2.3 pr_enroll_student:

CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2)
IS
  v_result VARCHAR2(30);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);
  IF v_result = 'OK' THEN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE), NULL, NULL, 'Active');
    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ERROR: ' || SUBSTR(SQLERRM, 1, 300));
END pr_enroll_student;
/

--Checking 
SET SERVEROUTPUT ON
DECLARE
  v_msg VARCHAR2(200);
BEGIN
  pr_enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE('1010 in 103: ' || v_msg);
  pr_enroll_student(1001, 101, v_msg);
  DBMS_OUTPUT.PUT_LINE('1001 in 101: ' || v_msg);
END;
/
--2.4 pr_record_score:

CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  NUMBER,
  p_message       OUT VARCHAR2)
IS
  v_student enrollments.student_id%TYPE;
  v_course  enrollments.course_id%TYPE;
  v_old     enrollments.score%TYPE;
  v_score   NUMBER;
  v_grade   VARCHAR2(2);
  FUNCTION fmt (p_n IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(RTRIM(TO_CHAR(p_n, 'FM990.9'), '.'), 'none');
  END fmt;
BEGIN
  BEGIN
    SELECT student_id, course_id, score INTO v_student, v_course, v_old
    FROM   enrollments WHERE enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ': score ' || fmt(p_score) || ' is outside 0-100');
    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;
  v_score := p_score;
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);
  UPDATE enrollments
  SET    score = v_score, grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;
  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  ELSE
    pr_log_action('SCORE', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ': old=' || fmt(v_old) || ' new=' || fmt(v_score));
    p_message := 'Score saved: ' || fmt(v_score) || ' (' || v_grade || ')';
  END IF;
END pr_record_score;
/
--2.5 pr_recalculate_gpa

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE)
IS
  v_avg NUMBER;
  v_new students.gpa%TYPE;
BEGIN
  SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
  p_new_gpa := p_old_gpa;
  v_avg := fn_student_average(p_student_id);
  IF v_avg IS NOT NULL THEN
    v_new := LEAST(ROUND(v_avg / 25, 2), 4);
    IF v_new <> NVL(p_old_gpa, -1) THEN
      UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
      pr_log_action('GPA_UPDATE', p_student_id, NULL,
                    'old=' || TO_CHAR(p_old_gpa, 'FM0.00') || ' new=' || TO_CHAR(v_new, 'FM0.00'));
      p_new_gpa := v_new;
    END IF;
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/
THIS IS FOR TESTING IF THE PROCEDURE WORKS
DECLARE
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('Student 1001: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
  pr_recalculate_gpa(9999, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('Student 9999: ' || NVL(TO_CHAR(v_old, 'FM0.00'), 'none') || ' -> ' || NVL(TO_CHAR(v_new, 'FM0.00'), 'none'));
END;
/


