-- =====================================================================
-- 03_procedures.sql                                   PHASE 2
-- BISAGE ANNAH MELISSA | ID: 29800
-- R9: no procedure here issues COMMIT or ROLLBACK.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row into REGISTRAR_LOG (the only place that does)
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules    : R8 (database user and time are stored with every row)
--  BISAGE ANNAH MELISSA | ID: 29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action(
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE   DEFAULT NULL) IS
BEGIN
  INSERT INTO registrar_log
         (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
          SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5 and returns it in the same parameter
-- Params   : p_score IN OUT enrollments.score%TYPE
-- Rules    : R5
--  BISAGE ANNAH MELISSA | ID: 29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score(
  p_score IN OUT enrollments.score%TYPE) IS
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score * 2) / 2;
  END IF;
END pr_round_score;
/

-- Short test block: 87.3 must become 87.5
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score || '  (expected 87.5)');
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student if fn_can_enroll says OK, otherwise logs the rejection
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
--              'Enrolled: [student name] in [course code]' or 'Rejected: [reason]'
-- Rules    : R1, R2, R3, R4 (through fn_can_enroll), R8
--  BISAGE ANNAH MELISSA | ID: 29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student(
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2) IS
  v_lock   courses.course_id%TYPE;
  v_reason VARCHAR2(30);
  v_code   courses.course_code%TYPE;
BEGIN
  -- Lock the course row so two clerks cannot both take the last seat (R3).
  -- A missing course is fine: fn_can_enroll reports COURSE NOT FOUND.
  BEGIN
    SELECT course_id INTO v_lock
      FROM courses WHERE course_id = p_course_id FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;

  v_reason := fn_can_enroll(p_student_id, p_course_id);

  IF v_reason = 'OK' THEN
    INSERT INTO enrollments
           (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');

    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_reason);
    p_message := 'Rejected: ' || v_reason;
  END IF;
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and stores a score and its letter grade
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
--              e.g. 'Score saved: 87.5 (B)' or 'Rejected: [reason]'
-- Rules    : R5, R6, R8
-- BISAGE ANNAH MELISSA | ID: 29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score(
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2) IS
  c_min_score  CONSTANT NUMBER := 0;                  -- R5
  c_max_score  CONSTANT NUMBER := 100;                -- R5
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      enrollments.score%TYPE;
  v_grade      enrollments.grade%TYPE;
BEGIN
  -- Owner of the enrollment, for the log. A missing ID leaves these NULL.
  BEGIN
    SELECT student_id, course_id, score
      INTO v_student_id, v_course_id, v_old_score
      FROM enrollments
     WHERE enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;

  IF p_score IS NULL OR p_score < c_min_score OR p_score > c_max_score THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': score ' ||
                  NVL(TO_CHAR(p_score), 'NULL') || ' is outside ' ||
                  c_min_score || '-' || c_max_score);
    p_message := 'Rejected: score must be between ' || c_min_score ||
                 ' and ' || c_max_score;
    RETURN;
  END IF;

  v_score := p_score;
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);

  UPDATE enrollments
     SET score = v_score,
         grade = v_grade
   WHERE enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN                              -- no such enrollment
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' does not exist');
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
    RETURN;
  END IF;

  pr_log_action('SCORE', v_student_id, v_course_id,
                'Enrollment ' || p_enrollment_id || ': score ' ||
                NVL(TO_CHAR(v_old_score), 'none') || ' -> ' || v_score ||
                ' (' || v_grade || ')');
  p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's GPA from the graded scores
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE   (GPA before the call)
--            p_new_gpa    OUT students.gpa%TYPE   (GPA after the call)
--            With no graded course both OUT values are the current GPA, nothing changes.
-- Rules    : R7, R8
--  BISAGE ANNAH MELISSA | ID: 29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE) IS
  c_max_gpa CONSTANT NUMBER := 4.00;                    -- R7
  v_avg     NUMBER;
  v_new     students.gpa%TYPE;
BEGIN
  BEGIN
    SELECT gpa INTO p_old_gpa
      FROM students WHERE student_id = p_student_id FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
      RETURN;                                           -- unknown student
  END;

  v_avg := fn_student_average(p_student_id);

  IF v_avg IS NULL THEN                                 -- nothing graded: leave GPA alone
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  v_new     := LEAST(ROUND(v_avg / 25, 2), c_max_gpa);
  p_new_gpa := v_new;

  IF p_old_gpa IS NULL OR p_old_gpa <> v_new THEN
    UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'none') ||
                  ' -> ' || TO_CHAR(v_new, 'FM0.00'));
  END IF;
END pr_recalculate_gpa;
/

-- Compile check (expect no rows) and status (expect 5 x VALID)
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
SELECT object_name, status FROM user_objects
 WHERE object_name LIKE 'PR\_%' ESCAPE '\' ORDER BY object_name;