-- ============================================================
-- Script 04 - Phase 3: registrar_pkg
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Needs: reg_constants_pkg (script 02) and reg_util_pkg (script 03)
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================

-- ------------------------------------------------------------
-- TASK 3.1: The specification
-- What the task asks: exactly six public routines (enroll_student
-- exists in two versions).
-- My approach: only what other programs must call is public. The
-- eligibility check (can_enroll), the logging routine (log_action),
-- the session counters, the start time and the semester stay in the
-- body, so nobody outside can call or change them.
-- The two enroll_student versions differ in the datatype of the
-- second parameter (NUMBER or VARCHAR2), so Oracle can tell them apart.
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE registrar_pkg IS

  PROCEDURE enroll_student (p_student_id IN students.student_id%TYPE,
                            p_course_id  IN courses.course_id%TYPE,
                            p_message    OUT VARCHAR2);

  PROCEDURE enroll_student (p_student_id  IN students.student_id%TYPE,
                            p_course_code IN VARCHAR2,
                            p_message     OUT VARCHAR2);

  PROCEDURE record_score (p_enrollment_id IN enrollments.enrollment_id%TYPE,
                          p_score         IN NUMBER,
                          p_message       OUT VARCHAR2);

  PROCEDURE recalculate_gpa (p_student_id IN students.student_id%TYPE,
                             p_old_gpa    OUT students.gpa%TYPE,
                             p_new_gpa    OUT students.gpa%TYPE);

  PROCEDURE print_session_summary;

  PROCEDURE reset_session;

END registrar_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TASKS 3.2, 3.3, 3.4: The body
-- 3.2 private routines : log_action and can_enroll
-- 3.3 public procedures: enroll_student (x2), record_score,
--                        recalculate_gpa (logic from Assignment 4)
-- 3.4 session state    : private counters + initialization section
-- Reuse: every fixed value comes from reg_constants_pkg; names,
-- seats, grades and rounding come from reg_util_pkg. The course-code
-- version of enroll_student only finds the course ID and calls the
-- ID version, so the enrollment logic exists once.
-- R9: there is no COMMIT or ROLLBACK anywhere in this package.
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  -- ---------- PRIVATE session state (3.4) ----------
  -- Private: they must only change through the public procedures.
  g_start_time       TIMESTAMP WITH TIME ZONE;
  g_semester         courses.semester%TYPE;
  g_enrolled         NUMBER := 0;
  g_enroll_rejected  NUMBER := 0;
  g_scores_saved     NUMBER := 0;
  g_scores_rejected  NUMBER := 0;
  g_gpa_updates      NUMBER := 0;

  -- ----------------------------------------------------------
  -- log_action (PRIVATE)
  -- Purpose : writes one row to REGISTRAR_LOG (user and time come
  --           from the column defaults USER and SYSDATE)
  -- Params  : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL,
  --           p_details IN DEFAULT NULL
  -- Rules   : R8, R9
  -- Why private: only registrar_pkg may decide what is logged.
  -- ----------------------------------------------------------
  PROCEDURE log_action (p_action     IN registrar_log.action%TYPE,
                        p_student_id IN registrar_log.student_id%TYPE,
                        p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
                        p_details    IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
            p_course_id, SUBSTR(p_details, 1, 400));
  END log_action;

  -- ----------------------------------------------------------
  -- can_enroll (PRIVATE)
  -- Purpose : returns 'OK' or the FIRST failing rule, in this order:
  --           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
  --           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
  -- Params  : p_student_id IN, p_course_id IN
  -- Returns : VARCHAR2
  -- Rules   : R1, R2, R3, R4
  -- Why private: it is an internal check; the public way to enroll is
  --              enroll_student, which also logs the result.
  -- ----------------------------------------------------------
  FUNCTION can_enroll (p_student_id IN students.student_id%TYPE,
                       p_course_id  IN courses.course_id%TYPE)
    RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa
      INTO   v_status, v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
    END;

    -- R1
    IF NVL(v_status, ' ') <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code
      INTO   v_code
      FROM   courses
      WHERE  course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'COURSE NOT FOUND';
    END;

    -- R2
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3 (reuses reg_util_pkg.seats_left)
    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    -- R4: first digit of the number in the course code (CS501 -> 5)
    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- ----------------------------------------------------------
  -- enroll_student (version 1: by course ID)
  -- Purpose : enrolls a student if can_enroll says 'OK'; otherwise
  --           inserts nothing and logs the rejection
  -- Params  : p_student_id IN, p_course_id IN, p_message OUT
  -- Rules   : R1-R4, R8, R9
  -- ----------------------------------------------------------
  PROCEDURE enroll_student (p_student_id IN students.student_id%TYPE,
                            p_course_id  IN courses.course_id%TYPE,
                            p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(30);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      SELECT course_code
      INTO   v_code
      FROM   courses
      WHERE  course_id = p_course_id;

      INSERT INTO enrollments
             (enrollment_id, student_id, course_id, enrollment_date,
              grade, score, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
              TRUNC(SYSDATE), NULL, NULL,
              reg_constants_pkg.c_enrollment_active);

      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                 'Enrolled in ' || v_code);
      g_enrolled := g_enrolled + 1;

      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
    ELSE
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                 p_course_id, v_result);
      g_enroll_rejected := g_enroll_rejected + 1;

      p_message := 'Rejected: ' || v_result;
    END IF;
  END enroll_student;

  -- ----------------------------------------------------------
  -- enroll_student (version 2: by course code)
  -- Purpose : finds the course ID from the code and calls version 1,
  --           so the enrollment logic exists only once. An unknown
  --           code gives a NULL ID, which can_enroll reports as
  --           COURSE NOT FOUND (and which is logged like any rejection).
  -- Params  : p_student_id IN, p_course_code IN, p_message OUT
  -- Rules   : R1-R4, R8, R9
  -- ----------------------------------------------------------
  PROCEDURE enroll_student (p_student_id  IN students.student_id%TYPE,
                            p_course_code IN VARCHAR2,
                            p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id
      INTO   v_course_id
      FROM   courses
      WHERE  course_code = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_course_id := NULL;
    END;

    enroll_student(p_student_id, v_course_id, p_message);   -- version 1
  END enroll_student;

  -- ----------------------------------------------------------
  -- record_score
  -- Purpose : validates, rounds and stores a score and its grade
  -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules   : R5, R6, R8, R9
  -- ----------------------------------------------------------
  PROCEDURE record_score (p_enrollment_id IN enrollments.enrollment_id%TYPE,
                          p_score         IN NUMBER,
                          p_message       OUT VARCHAR2) IS
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_old     enrollments.score%TYPE;
    v_score   NUMBER;
    v_grade   enrollments.grade%TYPE;
  BEGIN
    -- MAX returns NULLs (no exception) when the enrollment does not exist
    SELECT MAX(student_id), MAX(course_id), MAX(score)
    INTO   v_student, v_course, v_old
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    -- R5: range check
    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      log_action(reg_constants_pkg.c_act_score_rejected, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': invalid score '
                 || NVL(TO_CHAR(p_score), 'NULL'));
      g_scores_rejected := g_scores_rejected + 1;
      p_message := 'Rejected: score must be between '
                   || reg_constants_pkg.c_score_min || ' and '
                   || reg_constants_pkg.c_score_max;
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);      -- R5
    v_grade := reg_util_pkg.letter_grade(v_score);     -- R6

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    -- SQL%ROWCOUNT must be read right after the UPDATE
    IF SQL%ROWCOUNT = 0 THEN
      log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                 'Enrollment ' || p_enrollment_id || ' not found');
      g_scores_rejected := g_scores_rejected + 1;
      p_message := 'Rejected: enrollment not found';
    ELSE
      log_action(reg_constants_pkg.c_act_score, v_student, v_course,
                 'Enrollment ' || p_enrollment_id || ': old score '
                 || NVL(TO_CHAR(v_old), 'NULL') || ', new score ' || v_score);
      g_scores_saved := g_scores_saved + 1;
      p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    END IF;
  END record_score;

  -- ----------------------------------------------------------
  -- recalculate_gpa
  -- Purpose : GPA = average of graded scores / 25, 2 decimals, max 4.00;
  --           only when the student has at least one graded course
  -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Rules   : R7, R8, R9
  -- ----------------------------------------------------------
  PROCEDURE recalculate_gpa (p_student_id IN students.student_id%TYPE,
                             p_old_gpa    OUT students.gpa%TYPE,
                             p_new_gpa    OUT students.gpa%TYPE) IS
    v_old students.gpa%TYPE;
    v_avg NUMBER;
    v_new NUMBER;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_old
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN       -- unknown student: nothing to do
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    p_old_gpa := v_old;

    IF v_avg IS NULL THEN           -- nothing graded: keep the current GPA
      p_new_gpa := v_old;
      RETURN;
    END IF;

    v_new := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                   reg_constants_pkg.c_gpa_max);

    IF v_old IS NULL OR v_new <> v_old THEN
      UPDATE students
      SET    gpa = v_new
      WHERE  student_id = p_student_id;

      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'Old GPA ' || NVL(TO_CHAR(v_old, 'FM0.00'), 'NULL')
                 || ', new GPA ' || TO_CHAR(v_new, 'FM0.00'));
      g_gpa_updates := g_gpa_updates + 1;
    END IF;

    p_new_gpa := v_new;
  END recalculate_gpa;

  -- ----------------------------------------------------------
  -- print_session_summary
  -- Purpose : prints the session counters and the session start time.
  --           Writes nothing to the database.
  -- Params  : none
  -- ----------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== registrar_pkg session summary =====');
    DBMS_OUTPUT.PUT_LINE('Session started   : '
                         || TO_CHAR(g_start_time, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Semester          : ' || g_semester);
    DBMS_OUTPUT.PUT_LINE('Students enrolled : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected : ' || g_enroll_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved      : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected   : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPAs updated      : ' || g_gpa_updates);
  END print_session_summary;

  -- ----------------------------------------------------------
  -- reset_session
  -- Purpose : sets the five counters back to zero
  -- Params  : none
  -- ----------------------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_enroll_rejected := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;
  END reset_session;

-- ---------- INITIALIZATION SECTION (3.4) ----------
-- Runs ONCE per session, the first time anything in the package is
-- used (not when the package is compiled).
BEGIN
  g_start_time := SYSTIMESTAMP;

  SELECT MAX(semester)
  INTO   g_semester
  FROM   courses;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Compile check: both parts must be VALID.
-- (The full behaviour is tested in script 06.)
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER BY object_type;