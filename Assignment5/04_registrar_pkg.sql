-- =========================================
-- PACKAGE : registrar_pkg
-- Purpose: enrollment, scores and GPA (R1-R9)
-- Procedures: enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Bisage Annah Melissa | ID:29800
-- =========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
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


CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  -- Private session state ------------------------------------------
  g_enrolled         NUMBER := 0;
  g_enroll_rejected  NUMBER := 0;
  g_scores_saved     NUMBER := 0;
  g_scores_rejected  NUMBER := 0;
  g_gpa_updates      NUMBER := 0;
  g_session_start    TIMESTAMP;
  g_semester         VARCHAR2(30);

  -- log_action (PRIVATE)
  -- Purpose: write one row to REGISTRAR_LOG | Rule: R8, R9 (no COMMIT)
  -- Params : p_action, p_student_id, p_course_id, p_details (all IN)
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  -- can_enroll (PRIVATE)
  -- Purpose: first failing rule or 'OK' | Params: p_student_id, p_course_id
  -- Rules  : R1, R2, R3, R4 (checked in the order required by the brief)
  FUNCTION can_enroll(p_student_id IN NUMBER, p_course_id IN NUMBER)
    RETURN VARCHAR2 IS
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_dummy   NUMBER;
    v_seats   NUMBER;
    v_level   NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM   students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;
    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code
      FROM   courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_dummy
    FROM   enrollments
    WHERE  student_id = p_student_id AND course_id = p_course_id;
    IF v_dummy > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats <= 0 THEN RETURN 'COURSE FULL'; END IF;

    v_level := TO_NUMBER(NVL(REGEXP_SUBSTR(v_code, '[0-9]+'), '0'));
    IF v_level >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- enroll_student (by course ID)
  -- Purpose: validate with can_enroll, insert enrollment, log, count
  -- Params : p_student_id IN, p_course_id IN, p_message OUT | Rules: R1-R4, R8, R9
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(100);
    v_code   courses.course_code%TYPE;
    v_new_id NUMBER;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);
    IF v_result = 'OK' THEN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_new_id FROM enrollments;
      INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
      VALUES (v_new_id, p_student_id, p_course_id,
              reg_constants_pkg.c_enrollment_active);
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
      g_enrolled := g_enrolled + 1;
    ELSE
      p_message := 'Rejected: ' || v_result;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                 p_course_id, p_message);
      g_enroll_rejected := g_enroll_rejected + 1;
    END IF;
  END enroll_student;

  -- enroll_student (by course code)
  -- Purpose: find course_id from code, then call the ID version
  -- Parameters : p_student_id IN, p_course_code IN, p_message OUT
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
      FROM   courses
      WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                   p_message || ' (' || p_course_code || ')');
        g_enroll_rejected := g_enroll_rejected + 1;
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  -- record_score
  -- Purpose: validate, round, store score and letter grade, log, count
  -- Parameters : p_enrollment_id IN, p_score IN, p_message OUT | Rules: R5, R6, R8, R9
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_rounded    NUMBER;
    v_grade      VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id INTO v_student_id, v_course_id
      FROM   enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                   p_message || ' (' || p_enrollment_id || ')');
        g_scores_rejected := g_scores_rejected + 1;
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: SCORE OUT OF RANGE';
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                 p_message || ' (' || NVL(TO_CHAR(p_score), 'NULL') || ')');
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    v_rounded := reg_util_pkg.round_score(p_score);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);
    UPDATE enrollments
    SET    score = v_rounded, grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id, p_message);
    g_scores_saved := g_scores_saved + 1;
  END record_score;

  -- recalculate_gpa
  -- Purpose: GPA = avg graded score / divisor, 2 decimals, capped; log change
  -- Parameters: p_student_id IN, p_old_gpa OUT, p_new_gpa OUT | Rules: R7, R8, R9
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg    NUMBER;
    v_graded NUMBER;
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    SELECT AVG(score), COUNT(score) INTO v_avg, v_graded
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    status     = reg_constants_pkg.c_enrollment_active
    AND    score IS NOT NULL;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;           -- nothing graded: no recalculation
      RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                       reg_constants_pkg.c_gpa_max);
    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
               'GPA ' || TO_CHAR(p_old_gpa, 'FM0.00') || ' -> '
               || TO_CHAR(p_new_gpa, 'FM0.00'));
    g_gpa_updates := g_gpa_updates + 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
  END recalculate_gpa;

  -- print_session_summary
  -- Purpose: print the five counters and the session start time
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Registrar session summary ---');
    DBMS_OUTPUT.PUT_LINE('Session started   : ' ||
                         TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Students enrolled : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || g_enroll_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved      : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected   : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates       : ' || g_gpa_updates);
  END print_session_summary;

  -- reset_session
  -- Purpose: set all counters back to zero (start time is kept)
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0;
    g_enroll_rejected := 0;
    g_scores_saved := 0;
    g_scores_rejected := 0;
    g_gpa_updates := 0;
  END reset_session;

-- Initialization section: runs once per session, on first use of the package
BEGIN
  g_session_start := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
