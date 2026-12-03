-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters,
--           g_start_time, g_semester
-- Author  : [kibibi consolee] | ID: [20251SEN208]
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

  ---------------------------------------------------------------------------
  -- PRIVATE session state (lives for the session, not rolled back)
  ---------------------------------------------------------------------------
  g_enrolled        NUMBER := 0;
  g_rejected        NUMBER := 0;
  g_scores_saved    NUMBER := 0;
  g_scores_rejected NUMBER := 0;
  g_gpa_updates     NUMBER := 0;
  g_start_time      TIMESTAMP;
  g_semester        courses.semester%TYPE;

  ---------------------------------------------------------------------------
  -- log_action (PRIVATE)
  -- Purpose : write one row to REGISTRAR_LOG (R8). No COMMIT (R9).
  -- Params  : p_action, p_student_id, p_course_id, p_details
  ---------------------------------------------------------------------------
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  ---------------------------------------------------------------------------
  -- can_enroll (PRIVATE)
  -- Purpose : return 'OK' or the first failing rule.
  -- Params  : p_student_id, p_course_id
  -- Rules   : R1, R2, R3, R4 (checked in the order required by the assignment)
  ---------------------------------------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
    v_level  NUMBER;
  BEGIN
    -- student must exist
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM   students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;

    -- R1
    IF NVL(v_status, 'x') <> reg_constants_pkg.c_student_status_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- course must exist
    BEGIN
      SELECT course_code INTO v_code
      FROM   courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    -- R2 (any existing row counts, because of UNIQUE(student_id, course_id))
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  student_id = p_student_id AND course_id = p_course_id;
    IF v_count > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3
    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    -- R4: level taken from the digits of the course code (CS501 -> 500)
    v_level := TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) * 100;
    IF v_level >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  ---------------------------------------------------------------------------
  -- enroll_student (by course ID)  - the ONLY place with the enrollment logic
  -- Params  : p_student_id IN, p_course_id IN, p_message OUT
  -- Rules   : R1-R4, R8, R9
  ---------------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(100);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;

      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, grade, score, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
              SYSDATE, NULL, NULL, reg_constants_pkg.c_enrollment_status_active);

      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
      g_enrolled := g_enrolled + 1;
    ELSE
      p_message := 'Rejected: ' || v_result;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
      g_rejected := g_rejected + 1;
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      p_message  := 'Rejected: UNEXPECTED ERROR - ' || SQLERRM;
      g_rejected := g_rejected + 1;
  END enroll_student;

  ---------------------------------------------------------------------------
  -- enroll_student (by course CODE)
  -- Purpose : find the course_id, then call the ID version.
  -- Params  : p_student_id IN, p_course_code IN, p_message OUT
  ---------------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
      FROM   courses WHERE course_code = p_course_code;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                   p_message || ' (' || p_course_code || ')');
        g_rejected := g_rejected + 1;
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);   -- ID version
  END enroll_student;

  ---------------------------------------------------------------------------
  -- record_score
  -- Purpose : validate, round and store a score and its letter grade.
  -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules   : R5, R6, R8, R9
  ---------------------------------------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_rounded    NUMBER;
    v_grade      VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id, score
      INTO   v_student_id, v_course_id, v_old_score
      FROM   enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        g_scores_rejected := g_scores_rejected + 1;
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: score must be between '
                   || reg_constants_pkg.c_score_min || ' and '
                   || reg_constants_pkg.c_score_max;
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': invalid score '
                 || NVL(TO_CHAR(p_score), 'NULL'));
      g_scores_rejected := g_scores_rejected + 1;
    ELSE
      v_rounded := reg_util_pkg.round_score(p_score);
      v_grade   := reg_util_pkg.letter_grade(v_rounded);

      UPDATE enrollments
      SET    score = v_rounded, grade = v_grade
      WHERE  enrollment_id = p_enrollment_id;

      p_message := 'Score saved: '
                   || TO_CHAR(v_rounded, 'FM990.0', 'NLS_NUMERIC_CHARACTERS=''.,''')
                   || ' (' || v_grade || ')';
      log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': '
                 || NVL(TO_CHAR(v_old_score), 'NULL') || ' -> ' || v_rounded
                 || ' (' || v_grade || ')');
      g_scores_saved := g_scores_saved + 1;
    END IF;
  END record_score;

  ---------------------------------------------------------------------------
  -- recalculate_gpa
  -- Purpose : GPA = average graded score / divisor, 2 decimals, capped.
  -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Rules   : R7, R8, R9. Only updates when at least one course is graded.
  ---------------------------------------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg    NUMBER;
    v_graded NUMBER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    SELECT AVG(score), COUNT(score) INTO v_avg, v_graded
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    status     = reg_constants_pkg.c_enrollment_status_active
    AND    score IS NOT NULL;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;                 -- nothing graded: leave GPA alone
    ELSE
      p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                         reg_constants_pkg.c_gpa_max);
      UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || NVL(TO_CHAR(p_old_gpa), 'NULL') || ' -> ' || p_new_gpa);
      g_gpa_updates := g_gpa_updates + 1;
    END IF;
  END recalculate_gpa;

  ---------------------------------------------------------------------------
  -- print_session_summary / reset_session
  -- Purpose : show or clear the session counters. No data is written.
  ---------------------------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- registrar_pkg session summary ---');
    DBMS_OUTPUT.PUT_LINE('Session started   : ' || TO_CHAR(g_start_time, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Students enrolled : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved      : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected   : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates       : ' || g_gpa_updates);
  END print_session_summary;

  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0;  g_rejected := 0;  g_scores_saved := 0;
    g_scores_rejected := 0;  g_gpa_updates := 0;
  END reset_session;

-- INITIALIZATION SECTION: runs once per session, on the first reference
BEGIN
  g_start_time := SYSTIMESTAMP;
  BEGIN
    SELECT semester INTO g_semester
    FROM  (SELECT semester FROM courses
           GROUP BY semester
           ORDER BY COUNT(*) DESC, semester DESC)
    WHERE ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN g_semester := 'Unknown semester';
  END;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS