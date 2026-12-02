--1

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace package registral_pkg AS
pROCEDURE enroll_student(p_student_id  IN  NUMBER, 
                         p_course_id   IN  NUMBER, 
                         p_message     OUT VARCHAR2); 
PROCEDURE enroll_student(p_student_id  IN  NUMBER, 
                         p_course_code IN  VARCHAR2, 
                         p_message     OUT VARCHAR2); 
PROCEDURE record_score(p_enrollment_id IN  NUMBER, 
                       p_score         IN  NUMBER, 
                       p_message       OUT VARCHAR2); 
PROCEDURE recalculate_gpa(p_student_id IN  NUMBER, 
                          p_old_gpa    OUT NUMBER, 
                          p_new_gpa    OUT NUMBER); 
PROCEDURE print_session_summary; 
PROCEDURE reset_session; 
end registral_pkg;
/

SET SERVEROUTPUT ON;
CREATE OR REPLACE PACKAGE BODY registral_pkg AS
  g_enrolled_cnt        NUMBER := 0;
  g_enroll_rejected_cnt NUMBER := 0;
  g_scores_saved_cnt    NUMBER := 0;
  g_scores_rejected_cnt NUMBER := 0;
  g_gpa_updated_cnt     NUMBER := 0;
  g_session_start       TIMESTAMP;
  g_current_semester    VARCHAR2(50);
  FUNCTION can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
  ) RETURN VARCHAR2 IS
    v_count  NUMBER;
    v_status students.status%TYPE;
  BEGIN
    SELECT COUNT(*)
      INTO v_count
      FROM students
     WHERE student_id = p_student_id;
    IF v_count = 0 THEN
      RETURN 'STUDENT NOT FOUND';
    END IF;
    SELECT status
      INTO v_status
      FROM students
     WHERE student_id = p_student_id;
    IF v_status != reg_constants_pkg.c_status_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;
    SELECT COUNT(*)
      INTO v_count
      FROM courses
     WHERE course_id = p_course_id;
    IF v_count = 0 THEN
      RETURN 'COURSE NOT FOUND';
    END IF;
    SELECT COUNT(*)
      INTO v_count
      FROM enrollments
     WHERE student_id = p_student_id
       AND course_id  = p_course_id;
    IF v_count > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;
    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;
    RETURN 'OK';
  END can_enroll;
  PROCEDURE enroll_student (
    p_student_id IN  NUMBER,
    p_course_id  IN  NUMBER,
    p_message    OUT VARCHAR2
  ) IS
    v_check       VARCHAR2(100);
    v_course_code courses.course_code%TYPE;
    v_semester    courses.semester%TYPE;
    v_student_nm  VARCHAR2(200);
  BEGIN
    v_check := can_enroll(p_student_id, p_course_id);
    IF v_check != 'OK' THEN
      g_enroll_rejected_cnt := g_enroll_rejected_cnt + 1;
      p_message := 'Rejected: ' || v_check;
      RETURN;
    END IF;
    SELECT course_code, semester
      INTO v_course_code, v_semester
      FROM courses
     WHERE course_id = p_course_id;
    INSERT INTO enrollments (student_id, course_id)
    VALUES (p_student_id, p_course_id);
    g_enrolled_cnt := g_enrolled_cnt + 1;
    v_student_nm := reg_util_pkg.student_name(p_student_id);
    p_message := 'Enrolled: ' || v_student_nm || ' in ' || v_course_code || ' (' || NVL(v_semester, g_current_semester) || ')';
  END enroll_student;
  PROCEDURE enroll_student (
    p_student_id  IN  NUMBER,
    p_course_code IN  VARCHAR2,
    p_message     OUT VARCHAR2
  ) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
      INTO v_course_id
      FROM courses
     WHERE UPPER(course_code) = UPPER(p_course_code);
    enroll_student(
      p_student_id => p_student_id,
      p_course_id  => v_course_id,
      p_message    => p_message
    );
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      g_enroll_rejected_cnt := g_enroll_rejected_cnt + 1;
      p_message := 'Rejected: COURSE NOT FOUND';
  END enroll_student;
  PROCEDURE record_score (
    p_enrollment_id IN  NUMBER,
    p_score         IN  NUMBER,
    p_message       OUT VARCHAR2
  ) IS
    v_count         NUMBER;
    v_rounded_score NUMBER;
    v_grade         VARCHAR2(10);
  BEGIN
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
      g_scores_rejected_cnt := g_scores_rejected_cnt + 1;
      p_message := 'Rejected: INVALID SCORE';
      RETURN;
    END IF;
    SELECT COUNT(*)
      INTO v_count
      FROM enrollments
     WHERE enrollment_id = p_enrollment_id;
    IF v_count = 0 THEN
      g_scores_rejected_cnt := g_scores_rejected_cnt + 1;
      p_message := 'Rejected: ENROLLMENT NOT FOUND';
      RETURN;
    END IF;
    v_rounded_score := reg_util_pkg.round_score(p_score);
    v_grade         := reg_util_pkg.letter_grade(v_rounded_score);
    UPDATE enrollments
       SET score = v_rounded_score,
           grade = v_grade
     WHERE enrollment_id = p_enrollment_id;
    g_scores_saved_cnt := g_scores_saved_cnt + 1;
    p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
  END record_score;
  PROCEDURE recalculate_gpa (
    p_student_id IN  NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
  ) IS
    v_avg_score NUMBER;
  BEGIN
    SELECT gpa
      INTO p_old_gpa
      FROM students
     WHERE student_id = p_student_id;
    SELECT AVG(score)
      INTO v_avg_score
      FROM enrollments
     WHERE student_id = p_student_id
       AND score IS NOT NULL;
    IF v_avg_score IS NULL THEN
      p_new_gpa := p_old_gpa;
    ELSE
      p_new_gpa := ROUND(reg_util_pkg.round_score(v_avg_score) / 25, 2);
    END IF;
    UPDATE students
       SET gpa = p_new_gpa
     WHERE student_id = p_student_id;
    g_gpa_updated_cnt := g_gpa_updated_cnt + 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
  END recalculate_gpa;
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Session started: ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Students enrolled: ' || g_enrolled_cnt);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || g_enroll_rejected_cnt);
    DBMS_OUTPUT.PUT_LINE('Scores saved: ' || g_scores_saved_cnt);
    DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || g_scores_rejected_cnt);
    DBMS_OUTPUT.PUT_LINE('GPAs updated: ' || g_gpa_updated_cnt);
  END print_session_summary;
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled_cnt        := 0;
    g_enroll_rejected_cnt := 0;
    g_scores_saved_cnt    := 0;
    g_scores_rejected_cnt := 0;
    g_gpa_updated_cnt     := 0;
  END reset_session;
BEGIN
  g_session_start := SYSTIMESTAMP;
  BEGIN
    SELECT semester
      INTO g_current_semester
      FROM courses
     WHERE semester IS NOT NULL
       AND ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      g_current_semester := 'UNKNOWN';
  END;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registral_pkg;
/

SET SERVEROUTPUT ON;

DECLARE
  v_msg     VARCHAR2(200);
  v_old_gpa NUMBER;
  v_new_gpa NUMBER;
BEGIN
  -- 1. Enroll by course_id
  registral_pkg.enroll_student(
    p_student_id => 1,
    p_course_id  => 101,
    p_message    => v_msg
  );
  DBMS_OUTPUT.PUT_LINE(v_msg);

  -- 2. Enroll by course_code (overloaded)
  registral_pkg.enroll_student(
    p_student_id  => 1,
    p_course_code => 'CS101',
    p_message     => v_msg
  );
  DBMS_OUTPUT.PUT_LINE(v_msg);

  -- 3. Record score
  registral_pkg.record_score(
    p_enrollment_id => 1,
    p_score         => 87.5,
    p_message       => v_msg
  );
  DBMS_OUTPUT.PUT_LINE(v_msg);

  -- 4. Recalculate GPA
  registral_pkg.recalculate_gpa(
    p_student_id => 1,
    p_old_gpa    => v_old_gpa,
    p_new_gpa    => v_new_gpa
  );
  DBMS_OUTPUT.PUT_LINE('GPA: ' || v_old_gpa || ' -> ' || v_new_gpa);

  -- 5. Print session counters & start time
  registral_pkg.print_session_summary;

  -- 6. Reset session counters back to zero
  registral_pkg.reset_session;
END;
/