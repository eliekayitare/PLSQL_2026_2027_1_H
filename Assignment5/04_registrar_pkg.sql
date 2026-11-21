-- =====================================================================
-- FILE: 04_registrar_pkg.sql
-- PURPOSE: Phase 3 - Enrollment, scores, GPA, and session state
-- PACKAGE: registrar_pkg
-- Purpose: Enrollment, scores, GPA, and session summary (R1-R9)
-- Public:  enroll_student (by course_id; by course_code), record_score,
--  recalculate_gpa, print_session_summary, reset_session
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

CREATE OR REPLACE PACKAGE registrar_pkg AS

  PROCEDURE enroll_student(
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
  );

  PROCEDURE enroll_student(
    p_student_id  IN NUMBER,
    p_course_code IN VARCHAR2,
    p_message     OUT VARCHAR2
  );

  PROCEDURE record_score(
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
  );

  PROCEDURE recalculate_gpa(
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
  );

  PROCEDURE print_session_summary;

  PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- Private session state
  g_started_at         TIMESTAMP;
  g_semester           VARCHAR2(50);
  g_enrolled_cnt       NUMBER := 0;
  g_rejected_cnt       NUMBER := 0;
  g_scores_saved_cnt   NUMBER := 0;
  g_scores_rej_cnt     NUMBER := 0;
  g_gpa_updated_cnt    NUMBER := 0;

  -- Forward declaration for private eligibility check
  FUNCTION can_enroll(
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER
  ) RETURN VARCHAR2;

  PROCEDURE log_action(
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_details    IN VARCHAR2
  ) IS
  BEGIN
    INSERT INTO registrar_log (
      log_id, action, student_id, course_id, details, logged_by, logged_at
    ) VALUES (
      registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details, USER, SYSDATE
    );
  END log_action;

  FUNCTION can_enroll(
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER
  ) RETURN VARCHAR2 IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_dup_cnt     NUMBER;
    v_seats       NUMBER;
  BEGIN
    BEGIN
      SELECT status, NVL(gpa, 0)
        INTO v_status, v_gpa
        FROM students
       WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status <> reg_constants_pkg.c_status_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code
        INTO v_course_code
        FROM courses
       WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*)
      INTO v_dup_cnt
      FROM enrollments
     WHERE student_id = p_student_id
       AND course_id = p_course_id;

    IF v_dup_cnt > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats IS NULL OR v_seats <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    IF v_course_code LIKE '___5%' THEN
      IF v_gpa < reg_constants_pkg.c_gpa_min_500 THEN
        RETURN 'GPA TOO LOW';
      END IF;
    END IF;

    RETURN 'OK';
  END can_enroll;

  PROCEDURE enroll_student(
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
  ) IS
    v_check       VARCHAR2(50);
    v_name        VARCHAR2(200);
    v_course_code courses.course_code%TYPE;
    v_next_id     NUMBER;
  BEGIN
    v_check := can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
      SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_next_id
        FROM enrollments;

      INSERT INTO enrollments (
        enrollment_id, student_id, course_id, status
      ) VALUES (
        v_next_id, p_student_id, p_course_id, reg_constants_pkg.c_status_active
      );

      v_name := reg_util_pkg.student_name(p_student_id);
      SELECT course_code
        INTO v_course_code
        FROM courses
       WHERE course_id = p_course_id;

      p_message := 'Enrolled: ' || v_name || ' in ' || v_course_code || ' (' || g_semester || ')';
      g_enrolled_cnt := g_enrolled_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll,
        p_student_id,
        p_course_id,
        p_message
      );
    ELSE
      p_message := 'Rejected: ' || v_check;
      g_rejected_cnt := g_rejected_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll_reject,
        p_student_id,
        p_course_id,
        p_message
      );
    END IF;
  END enroll_student;

  PROCEDURE enroll_student(
    p_student_id  IN NUMBER,
    p_course_code IN VARCHAR2,
    p_message     OUT VARCHAR2
  ) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
      INTO v_course_id
      FROM courses
     WHERE course_code = p_course_code;

    enroll_student(p_student_id, v_course_id, p_message);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_message := 'Rejected: COURSE NOT FOUND';
      g_rejected_cnt := g_rejected_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_enroll_reject,
        p_student_id,
        NULL,
        p_message
      );
  END enroll_student;

  PROCEDURE record_score(
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
  ) IS
    v_student_id NUMBER;
    v_course_id  NUMBER;
    v_rounded    NUMBER;
    v_grade      VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id
        INTO v_student_id, v_course_id
        FROM enrollments
       WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'rejected, score unchanged';
        g_scores_rej_cnt := g_scores_rej_cnt + 1;
        log_action(
          reg_constants_pkg.c_action_score_reject,
          NULL,
          NULL,
          'rejected, score unchanged (enrollment ' || p_enrollment_id || ' not found)'
        );
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'rejected, score unchanged';
      g_scores_rej_cnt := g_scores_rej_cnt + 1;

      log_action(
        reg_constants_pkg.c_action_score_reject,
        v_student_id,
        v_course_id,
        p_message || ' (score=' || NVL(TO_CHAR(p_score), 'NULL') || ')'
      );
      RETURN;
    END IF;

    v_rounded := reg_util_pkg.round_score(p_score);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);

    UPDATE enrollments
       SET score = v_rounded
     WHERE enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
    g_scores_saved_cnt := g_scores_saved_cnt + 1;

    log_action(
      reg_constants_pkg.c_action_score,
      v_student_id,
      v_course_id,
      p_message
    );
  END record_score;

  PROCEDURE recalculate_gpa(
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
  ) IS
    v_avg_score NUMBER;
  BEGIN
    SELECT NVL(gpa, 0)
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
      p_new_gpa := LEAST(
        ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2),
        reg_constants_pkg.c_gpa_max
      );
    END IF;

    UPDATE students
       SET gpa = p_new_gpa
     WHERE student_id = p_student_id;

    g_gpa_updated_cnt := g_gpa_updated_cnt + 1;

    log_action(
      reg_constants_pkg.c_action_gpa_update,
      p_student_id,
      NULL,
      'GPA ' || TO_CHAR(p_old_gpa, 'FM90.00') || ' -> ' || TO_CHAR(p_new_gpa, 'FM90.00')
    );
  END recalculate_gpa;

  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Session started: ' || TO_CHAR(g_started_at, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE(
      'Enrolled ' || g_enrolled_cnt ||
      ', Rejected ' || g_rejected_cnt ||
      ', Scores saved ' || g_scores_saved_cnt ||
      ', Scores rejected ' || g_scores_rej_cnt ||
      ', GPA updates ' || g_gpa_updated_cnt
    );
  END print_session_summary;

  PROCEDURE reset_session IS
  BEGIN
    g_enrolled_cnt     := 0;
    g_rejected_cnt     := 0;
    g_scores_saved_cnt := 0;
    g_scores_rej_cnt   := 0;
    g_gpa_updated_cnt  := 0;
  END reset_session;

BEGIN
  g_started_at := SYSTIMESTAMP;

  BEGIN
    SELECT semester
      INTO g_semester
      FROM courses
     WHERE semester IS NOT NULL
       AND ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      g_semester := 'Current';
  END;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

