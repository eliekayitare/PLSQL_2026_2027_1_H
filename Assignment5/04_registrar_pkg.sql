-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, reject_enrollment, session counters,
--           g_start, g_semester (justify each one in your README)
-- Author  : Fiacre Mugisha | ID:26854
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg AS
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2);
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2);
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2);
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER);
  PROCEDURE print_session_summary;
  PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- private session state
  g_enrolled       NUMBER := 0;
  g_rejected       NUMBER := 0;
  g_scores_saved   NUMBER := 0;
  g_scores_reject  NUMBER := 0;
  g_gpa_updates    NUMBER := 0;
  g_start          TIMESTAMP;
  g_semester       courses.semester%TYPE;

  -- log_action: one row in REGISTRAR_LOG (R8, R9: no commit)
  PROCEDURE log_action (p_action     IN VARCHAR2,
                        p_student_id IN NUMBER,
                        p_course_id  IN NUMBER DEFAULT NULL,
                        p_details    IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            p_details, USER, SYSDATE);
  END log_action;

  -- can_enroll: 'OK' or the first failing rule (R1-R4)
  FUNCTION can_enroll (p_student_id IN NUMBER, p_course_id IN NUMBER)
  RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;
    IF NVL(v_status, 'x') <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_count FROM enrollments
    WHERE  student_id = p_student_id AND course_id = p_course_id
    AND    status = reg_constants_pkg.c_enrollment_active;
    IF v_count > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;

    IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = TO_CHAR(reg_constants_pkg.c_restricted_level)
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;
    RETURN 'OK';
  END can_enroll;

  -- reject_enrollment: log + count + message, so rejection code exists once
  PROCEDURE reject_enrollment (p_student_id IN NUMBER, p_course_id IN NUMBER,
                               p_reason IN VARCHAR2, p_message OUT VARCHAR2) IS
  BEGIN
    log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_reason);
    g_rejected := g_rejected + 1;
    p_message := 'Rejected: ' || p_reason;
  END reject_enrollment;

  -- enroll_student (by ID): R1-R4 via can_enroll, R8
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_id IN NUMBER,
                           p_message OUT VARCHAR2) IS
    v_result VARCHAR2(50);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);
    IF v_result = 'OK' THEN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status, grade, score)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE,
              reg_constants_pkg.c_enrollment_active, NULL, NULL);
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                 'Enrolled in ' || v_code);
      g_enrolled := g_enrolled + 1;
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
    ELSE
      reject_enrollment(p_student_id, p_course_id, v_result, p_message);
    END IF;
  END enroll_student;

  -- enroll_student (by code): find the ID, then call the ID version
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_code IN VARCHAR2,
                           p_message OUT VARCHAR2) IS
    v_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_id FROM courses WHERE UPPER(course_code) = UPPER(p_course_code);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        reject_enrollment(p_student_id, NULL, 'COURSE NOT FOUND', p_message);
        RETURN;
    END;
    enroll_student(p_student_id, v_id, p_message);
  END enroll_student;

  -- record_score: validate, round, store score + grade (R5, R6, R8)
  PROCEDURE record_score(p_enrollment_id IN NUMBER, p_score IN NUMBER,
                         p_message OUT VARCHAR2) IS
    v_score   NUMBER;
    v_old     enrollments.score%TYPE;
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_txt     VARCHAR2(10);
  BEGIN
    SELECT MAX(score), MAX(student_id), MAX(course_id)
    INTO   v_old, v_student, v_course
    FROM   enrollments WHERE enrollment_id = p_enrollment_id;

    IF p_score IS NULL OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      log_action(reg_constants_pkg.c_act_score_rejected, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
      g_scores_reject := g_scores_reject + 1;
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_score_min
                   || ' and ' || reg_constants_pkg.c_score_max;
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);

    UPDATE enrollments
    SET    score = v_score, grade = reg_util_pkg.letter_grade(v_score)
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
      log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                 'Enrollment ' || p_enrollment_id || ' not found');
      g_scores_reject := g_scores_reject + 1;
      p_message := 'Rejected: enrollment not found';
    ELSE
      log_action(reg_constants_pkg.c_act_score, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': ' || v_old || ' -> ' || v_score);
      g_scores_saved := g_scores_saved + 1;
      v_txt := RTRIM(TO_CHAR(v_score, 'FM990.9'), '.');
      p_message := 'Score saved: ' || v_txt || ' (' || reg_util_pkg.letter_grade(v_score) || ')';
    END IF;
  END record_score;

  -- recalculate_gpa: R7, R8
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
                            p_new_gpa OUT NUMBER) IS
    v_avg NUMBER;
    v_new students.gpa%TYPE;
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    p_new_gpa := p_old_gpa;

    SELECT ROUND(AVG(score), 2) INTO v_avg FROM enrollments
    WHERE  student_id = p_student_id AND score IS NOT NULL;
    IF v_avg IS NULL THEN RETURN; END IF;

    v_new := LEAST(reg_constants_pkg.c_gpa_max,
                   ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2));
    IF p_old_gpa IS NULL OR v_new <> p_old_gpa THEN
      UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || p_old_gpa || ' -> ' || v_new);
      g_gpa_updates := g_gpa_updates + 1;
      p_new_gpa := v_new;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL; p_new_gpa := NULL;
  END recalculate_gpa;

  -- print_session_summary: show the private counters (reads no table)
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Session summary (started '
                         || TO_CHAR(g_start, 'YYYY-MM-DD HH24:MI:SS') || ') ---');
    DBMS_OUTPUT.PUT_LINE('Enrolled: '        || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected: '        || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved: '    || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || g_scores_reject);
    DBMS_OUTPUT.PUT_LINE('GPA updates: '     || g_gpa_updates);
  END print_session_summary;

  -- reset_session: counters back to zero
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0; g_rejected := 0; g_scores_saved := 0;
    g_scores_reject := 0; g_gpa_updates := 0;
  END reset_session;

-- initialization section: runs once per session, on first use of the package
BEGIN
  g_start := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
