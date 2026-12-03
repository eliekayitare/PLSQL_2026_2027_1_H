--Phase 3: 04_registrar_pkg.sql

--3.1 THE SPECIFICATION (6 pts)
CREATE OR REPLACE PACKAGE registrar_pkg IS
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2);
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
END registrar_pkg;
/
-- 3.4 (part 1): PRIVATE SESSION STATE 
CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  g_enrolled     NUMBER := 0;   -- students enrolled
  g_enroll_rej   NUMBER := 0;   -- enrollments rejected
  g_scores_saved NUMBER := 0;   -- scores saved
  g_scores_rej   NUMBER := 0;   -- scores rejected
  g_gpa_updates  NUMBER := 0;   -- GPAs updated
  g_start        TIMESTAMP;     -- session start time
  g_semester     VARCHAR2(50);  -- current semester (used in enroll message)

  --3.2 PRIVATE ROUTINES (8 pts)

  -- log_action (PRIVATE)
  -- Purpose : writes one row to REGISTRAR_LOG (R8)
  -- Params  : p_action, p_student_id, p_course_id, p_details (all IN)
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log
      (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES
      (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
       p_details, USER, SYSDATE);
  END log_action;

  -- can_enroll (PRIVATE)
  -- Purpose : returns 'OK' or the FIRST failing rule (R1, R2, R3, R4)
  -- Params  : p_student_id, p_course_id (IN)
  FUNCTION can_enroll(p_student_id IN NUMBER, p_course_id IN NUMBER)
    RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_exists NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;
    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;
    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;
    SELECT COUNT(*) INTO v_exists FROM enrollments
    WHERE student_id = p_student_id AND course_id = p_course_id;
    IF v_exists > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;
    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;
    IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
      RETURN 'GPA TOO LOW';
    END IF;
    RETURN 'OK';
  END can_enroll;

  -- 3.3 PUBLIC PROCEDURES (8 pts)

  -- enroll_student (by course ID)
  -- Purpose : enrolls a student if can_enroll says 'OK', else rejects (R1-R4, R8)
  -- Params  : p_student_id, p_course_id (IN), p_message (OUT)
  -- This is the ONLY place the enrollment logic exists.
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(30);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);
    IF v_result = 'OK' THEN
      INSERT INTO enrollments
        (enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
      VALUES
        (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE),
         NULL, NULL, reg_constants_pkg.c_enrollment_active);
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                 'Enrolled in ' || v_code);
      g_enrolled := g_enrolled + 1;                          -- 3.4 counter
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
    ELSE
      log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, p_course_id, v_result);
      g_enroll_rej := g_enroll_rej + 1;                      -- 3.4 counter
      p_message := 'Rejected: ' || v_result;
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
      log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, p_course_id,
                 'ERROR: ' || SUBSTR(SQLERRM, 1, 300));
      g_enroll_rej := g_enroll_rej + 1;
  END enroll_student;

  -- enroll_student (by course code)   [required by 3.2]
  -- Purpose : finds the course_id ('COURSE NOT FOUND' if none), then CALLS the ID version
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_id FROM courses
      WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, NULL,
                   'COURSE NOT FOUND: ' || p_course_code);
        g_enroll_rej := g_enroll_rej + 1;
        p_message := 'Rejected: COURSE NOT FOUND';
        RETURN;
    END;
    enroll_student(p_student_id, v_id, p_message);   -- v_id is NUMBER -> ID version
  END enroll_student;

  -- record_score
  -- Purpose : validates 0-100 (R5), rounds, sets letter grade (R6), updates, logs (R8)
  -- Params  : p_enrollment_id, p_score (IN), p_message (OUT)
  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_old     enrollments.score%TYPE;
    v_score   NUMBER;
    v_grade   VARCHAR2(2);
    FUNCTION fmt(p_n IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN NVL(RTRIM(TO_CHAR(p_n, 'FM990.9'), '.'), 'none');
    END fmt;
  BEGIN
    BEGIN
      SELECT student_id, course_id, score INTO v_student, v_course, v_old
      FROM enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;
    END;
    IF p_score IS NULL OR p_score < reg_constants_pkg.c_min_score
       OR p_score > reg_constants_pkg.c_max_score THEN
      log_action(reg_constants_pkg.c_act_score_rej, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': score ' || fmt(p_score)
                 || ' is outside ' || reg_constants_pkg.c_min_score || '-'
                 || reg_constants_pkg.c_max_score);
      g_scores_rej := g_scores_rej + 1;                      -- 3.4 counter
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_min_score
                   || ' and ' || reg_constants_pkg.c_max_score;
      RETURN;
    END IF;
    v_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_score);
    UPDATE enrollments SET score = v_score, grade = v_grade
    WHERE enrollment_id = p_enrollment_id;
    IF SQL%ROWCOUNT = 0 THEN
      log_action(reg_constants_pkg.c_act_score_rej, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ' not found');
      g_scores_rej := g_scores_rej + 1;                      -- 3.4 counter
      p_message := 'Rejected: enrollment not found';
    ELSE
      log_action(reg_constants_pkg.c_act_score, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': old=' || fmt(v_old)
                 || ' new=' || fmt(v_score));
      g_scores_saved := g_scores_saved + 1;                  -- 3.4 counter
      p_message := 'Score saved: ' || fmt(v_score) || ' (' || v_grade || ')';
    END IF;
  END record_score;

  -- recalculate_gpa
  -- Purpose : GPA = average of graded scores / divisor, max 4.00 (R7);
  --           only when at least one course is graded; logs a change (R8)
  -- Params  : p_student_id (IN), p_old_gpa, p_new_gpa (OUT)
  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg NUMBER;
    v_new NUMBER;
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    p_new_gpa := p_old_gpa;
    SELECT ROUND(AVG(score), 2) INTO v_avg FROM enrollments
    WHERE student_id = p_student_id AND score IS NOT NULL;
    IF v_avg IS NOT NULL THEN
      v_new := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                     reg_constants_pkg.c_gpa_max);
      IF v_new <> NVL(p_old_gpa, -1) THEN
        UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
        log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                   'old=' || TO_CHAR(p_old_gpa, 'FM0.00') || ' new=' || TO_CHAR(v_new, 'FM0.00'));
        g_gpa_updates := g_gpa_updates + 1;                  -- 3.4 counter
        p_new_gpa := v_new;
      END IF;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
  END recalculate_gpa;

  --3.4 (part 2): SESSION PROCEDURES 

  -- print_session_summary: prints the 5 counters and the session start time
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Session summary (started '
                         || TO_CHAR(g_start, 'YYYY-MM-DD HH24:MI:SS') || ') ---');
    DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled
                         || ', Rejected ' || g_enroll_rej
                         || ', Scores saved ' || g_scores_saved
                         || ', Scores rejected ' || g_scores_rej
                         || ', GPA updates ' || g_gpa_updates);
  END print_session_summary;

  -- reset_session: sets all counters back to zero
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0; g_enroll_rej := 0; g_scores_saved := 0;
    g_scores_rej := 0; g_gpa_updates := 0;
  END reset_session;
  

--  3.4 (part 3): INITIALIZATION SECTION
-- Runs ONCE per session, the first time the package is used.
BEGIN
  g_start := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

SET SERVEROUTPUT ON
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);     DBMS_OUTPUT.PUT_LINE(v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
  registrar_pkg.print_session_summary;
  ROLLBACK;
END;
/