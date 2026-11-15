-- ============================================================
-- Script 03 - Phase 2: Core procedures
-- R9: no procedure here uses COMMIT or ROLLBACK. The caller decides.
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row into REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8, R9
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: insert one log row using REGISTRAR_LOG_SEQ. Every
-- other procedure must use it for logging.
-- My approach: a plain INSERT with registrar_log_seq.NEXTVAL. I do not
-- type USER and SYSDATE because the columns already default to them (R8).
-- The last two parameters have DEFAULT NULL, so callers can leave them out.
-- No COMMIT: the calling program decides (R9).
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE   DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: round the value it receives to the nearest 0.5 and
-- hand it back in the same parameter.
-- My approach: an IN OUT parameter is read AND written. Multiplying by 2,
-- rounding to a whole number and dividing by 2 gives the nearest 0.5
-- (87.3 -> 174.6 -> 175 -> 87.5).
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
) IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ===========================================
-- TEST 2.2: pr_round_score
-- Author :ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: show that a variable holding 87.3 contains 87.5
-- after the call.
-- My approach: print the variable before and after calling the procedure.
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if all rules pass
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE,
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: call fn_can_enroll. If 'OK' insert the enrollment,
-- log 'ENROLL' and return 'Enrolled: [name] in [code]'. Otherwise insert
-- nothing, log 'ENROLL_REJECTED' with the reason and return
-- 'Rejected: [reason]'.
-- My approach: I do NOT repeat the rules; I only call fn_can_enroll and
-- react to its answer. Logging is done with pr_log_action and names come
-- from fn_student_name. The handler for DUP_VAL_ON_INDEX is only a safety
-- net in case the unique (student, course) constraint is hit anyway.
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2
) IS
  v_result VARCHAR2(40);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    INSERT INTO enrollments
      (enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
    VALUES
      (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE), NULL, NULL, 'Active');

    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;

    pr_log_action('ENROLL', p_student_id, p_course_id,
                  p_details => 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id,
                  p_details => v_result);
    p_message := 'Rejected: ' || v_result;
  END IF;
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id,
                  p_details => 'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its letter grade
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score         IN enrollments.score%TYPE,
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: reject scores outside 0 to 100; otherwise round with
-- pr_round_score, update score and grade (with fn_letter_grade), detect a
-- missing enrollment with SQL%ROWCOUNT, log 'SCORE' (old and new score) or
-- 'SCORE_REJECTED', and return a message like 'Score saved: 87.5 (B)'.
-- My approach: first I read the student, course and old score with MAX().
-- MAX on zero rows returns NULLs instead of raising NO_DATA_FOUND, so a
-- missing enrollment does not stop the procedure. IN parameters cannot be
-- passed to an IN OUT parameter, so I copy p_score into v_score before
-- calling pr_round_score. SQL%ROWCOUNT is checked right after the UPDATE
-- (before any other SQL statement), because the next statement would
-- overwrite it.
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2
) IS
  v_student enrollments.student_id%TYPE;
  v_course  enrollments.course_id%TYPE;
  v_old     enrollments.score%TYPE;
  v_score   NUMBER;
  v_grade   enrollments.grade%TYPE;
BEGIN
  SELECT MAX(student_id), MAX(course_id), MAX(score)
  INTO   v_student, v_course, v_old
  FROM   enrollments
  WHERE  enrollment_id = p_enrollment_id;

  -- R5: score must be between 0 and 100
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    p_message := 'Rejected: score must be between 0 and 100';
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  p_details => 'Enrollment ' || p_enrollment_id ||
                               ': invalid score ' || NVL(TO_CHAR(p_score), 'NULL'));
    RETURN;
  END IF;

  v_score := p_score;
  pr_round_score(v_score);              -- R5: nearest 0.5
  v_grade := fn_letter_grade(v_score);  -- R6

  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    p_message := 'Rejected: enrollment not found';
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  p_details => 'Enrollment ' || p_enrollment_id || ' not found');
  ELSE
    pr_log_action('SCORE', v_student, v_course,
                  p_details => 'Enrollment ' || p_enrollment_id ||
                               ': old score ' || NVL(TO_CHAR(v_old), 'NULL') ||
                               ', new score ' || v_score);
    p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
  END IF;
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates a student's GPA from graded scores
-- Params  : p_student_id IN  students.student_id%TYPE,
--           p_old_gpa    OUT students.gpa%TYPE,
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8, R9
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: apply R7 using fn_student_average. With no graded
-- course, both OUT parameters return the current GPA and nothing changes.
-- If the GPA changes, update STUDENTS and log 'GPA_UPDATE' (old and new).
-- My approach: read the current GPA straight into the OUT parameter,
-- ask fn_student_average for the average, and if it is NULL return early.
-- Otherwise new GPA = ROUND(average / 25, 2), capped at 4.00 with LEAST.
-- I only UPDATE and log when the value really changed. An unknown student
-- ID gives NULL in both OUT parameters (NO_DATA_FOUND handler).
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
) IS
  v_avg NUMBER;
  v_new NUMBER;
BEGIN
  SELECT gpa
  INTO   p_old_gpa
  FROM   students
  WHERE  student_id = p_student_id;

  v_avg := fn_student_average(p_student_id);

  IF v_avg IS NULL THEN              -- nothing graded: no change
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  v_new := LEAST(ROUND(v_avg / 25, 2), 4.00);
  p_new_gpa := v_new;

  IF p_old_gpa IS NULL OR v_new <> p_old_gpa THEN
    UPDATE students
    SET    gpa = v_new
    WHERE  student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  p_details => 'Old GPA ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
                               ', new GPA ' || v_new);
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/