-- ============================================================
-- FILE    : 04_registrar_pkg.sql
-- PHASE   : 3 - Private routines, session state, initialization
--               (30 pts)
-- ============================================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, course_id_for_code,
--           course_level, the five session counters,
--           g_session_start, g_semester
-- Depends : reg_constants_pkg (all fixed values),
--           reg_util_pkg      (names, rounding, grades, seats)
-- Note    : R9 - nothing in this package COMMITs or ROLLBACKs,
--           the caller owns the transaction.
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ------------------------------------------------------------
-- 3.1  THE SPECIFICATION - exactly the six public routines
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE registrar_pkg AS

   PROCEDURE enroll_student(p_student_id  IN  NUMBER,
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

END registrar_pkg;
/
SHOW ERRORS PACKAGE registrar_pkg

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

   -- =========================================================
   -- 3.4  PRIVATE SESSION STATE
   -- These variables live for the whole session, one copy per
   -- session, and are invisible outside the body.
   -- =========================================================
   g_session_start  TIMESTAMP;
   g_semester       courses.semester%TYPE;

   g_enrolled        PLS_INTEGER := 0;   -- students enrolled
   g_enroll_rejected PLS_INTEGER := 0;   -- enrollments rejected
   g_scores_saved    PLS_INTEGER := 0;   -- scores stored
   g_scores_rejected PLS_INTEGER := 0;   -- scores refused
   g_gpa_updates     PLS_INTEGER := 0;   -- GPAs recalculated

   -- =========================================================
   -- 3.2  PRIVATE ROUTINES
   -- =========================================================

   -- --------------------------------------------------------
   -- PROCEDURE: log_action                          (private)
   -- Purpose  : write exactly one audit row (R8)
   -- Params   : p_action IN - one of the c_action_* constants
   --            p_student_id IN, p_course_id IN, p_details IN
   -- Rules    : R8; R9 - it does not COMMIT
   -- Private  : the audit trail must not be writable from
   --            outside, otherwise anyone could forge rows
   -- --------------------------------------------------------
   PROCEDURE log_action(p_action     IN VARCHAR2,
                        p_student_id IN NUMBER,
                        p_course_id  IN NUMBER,
                        p_details    IN VARCHAR2) IS
   BEGIN
      INSERT INTO registrar_log
         (log_id, action, student_id, course_id, details)
      VALUES
         (registrar_log_seq.NEXTVAL, p_action, p_student_id,
          p_course_id, SUBSTR(p_details, 1, 400));
   END log_action;

   -- --------------------------------------------------------
   -- FUNCTION : course_id_for_code                  (private)
   -- Purpose  : translate a paper-form course code into an id
   -- Params   : p_course_code IN - e.g. 'CS202'
   -- Returns  : the course_id, NULL when the code is unknown
   -- Private  : a lookup detail of this package only
   -- --------------------------------------------------------
   FUNCTION course_id_for_code(p_course_code IN VARCHAR2)
      RETURN NUMBER IS
      l_course_id courses.course_id%TYPE;
   BEGIN
      SELECT course_id
        INTO l_course_id
        FROM courses
       WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));

      RETURN l_course_id;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END course_id_for_code;

   -- --------------------------------------------------------
   -- FUNCTION : course_level                        (private)
   -- Purpose  : derive the level of a course from its code
   --            ('CS501' -> 500) instead of storing it
   -- Params   : p_course_code IN
   -- Returns  : 100, 200, ... or NULL when the code has no digits
   -- Rules    : used by R4
   -- --------------------------------------------------------
   FUNCTION course_level(p_course_code IN VARCHAR2) RETURN NUMBER IS
      l_digits VARCHAR2(20);
   BEGIN
      l_digits := REGEXP_SUBSTR(p_course_code, '\d+');

      IF l_digits IS NULL THEN
         RETURN NULL;
      END IF;

      -- 501 -> 5 * 100 -> 500
      RETURN TRUNC(TO_NUMBER(l_digits) / 100) * 100;
   END course_level;

   -- --------------------------------------------------------
   -- FUNCTION : can_enroll                          (private)
   -- Purpose  : decide whether one enrollment is allowed
   -- Params   : p_student_id IN, p_course_id IN
   -- Returns  : 'OK' or the FIRST failing rule, in this order:
   --            STUDENT NOT FOUND, STUDENT NOT ACTIVE,
   --            COURSE NOT FOUND, ALREADY ENROLLED,
   --            COURSE FULL, GPA TOO LOW
   -- Rules    : R1, R2, R3, R4
   -- Private  : it is the gate-keeper of the module. If it were
   --            public, a caller could read the verdict and then
   --            insert the row itself, bypassing the logging and
   --            the counters.
   -- --------------------------------------------------------
   FUNCTION can_enroll(p_student_id IN NUMBER,
                       p_course_id  IN NUMBER) RETURN VARCHAR2 IS
      l_status      students.status%TYPE;
      l_gpa         students.gpa%TYPE;
      l_code        courses.course_code%TYPE;
      l_dup         PLS_INTEGER;
      l_seats       NUMBER;
   BEGIN
      -- R1 (a) does the student exist?
      BEGIN
         SELECT status, gpa
           INTO l_status, l_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
      END;

      -- R1 (b) is the student Active?
      IF l_status <> reg_constants_pkg.c_student_active THEN
         RETURN 'STUDENT NOT ACTIVE';
      END IF;

      -- does the course exist?
      BEGIN
         SELECT course_code
           INTO l_code
           FROM courses
          WHERE course_id = p_course_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
      END;

      -- R2 no second enrollment in the same course
      SELECT COUNT(*)
        INTO l_dup
        FROM enrollments
       WHERE student_id = p_student_id
         AND course_id  = p_course_id;

      IF l_dup > 0 THEN
         RETURN 'ALREADY ENROLLED';
      END IF;

      -- R3 capacity, through the shared helper
      l_seats := reg_util_pkg.seats_left(p_course_id);

      IF l_seats IS NULL OR l_seats <= 0 THEN
         RETURN 'COURSE FULL';
      END IF;

      -- R4 500-level courses need a minimum GPA
      IF course_level(l_code) = reg_constants_pkg.c_course_level_500
         AND NVL(l_gpa, 0) < reg_constants_pkg.c_min_gpa_500
      THEN
         RETURN 'GPA TOO LOW';
      END IF;

      RETURN 'OK';
   END can_enroll;

   -- =========================================================
   -- 3.3  PUBLIC PROCEDURES
   -- =========================================================

   -- --------------------------------------------------------
   -- PROCEDURE: enroll_student (version 1 - by course_id)
   -- Purpose  : enroll a student after every rule has passed
   -- Params   : p_student_id IN, p_course_id IN,
   --            p_message OUT - 'Enrolled: ...' or 'Rejected: ...'
   -- Rules    : R1-R4 through can_enroll, R8 logging,
   --            R9 no COMMIT
   -- --------------------------------------------------------
   PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                            p_course_id   IN  NUMBER,
                            p_message     OUT VARCHAR2) IS
      l_reason   VARCHAR2(30);
      l_code     courses.course_code%TYPE;
      l_name     VARCHAR2(200);
      l_enroll_id enrollments.enrollment_id%TYPE;
   BEGIN
      l_reason := can_enroll(p_student_id, p_course_id);
      l_name   := reg_util_pkg.student_name(p_student_id);

      IF l_reason <> 'OK' THEN
         g_enroll_rejected := g_enroll_rejected + 1;
         p_message := 'Rejected: ' || l_reason;

         log_action(reg_constants_pkg.c_action_enroll_rejected,
                    p_student_id, p_course_id,
                    'Enrollment refused for ' || l_name
                    || ' - reason: ' || l_reason);
         RETURN;
      END IF;

      SELECT course_code
        INTO l_code
        FROM courses
       WHERE course_id = p_course_id;

      l_enroll_id := enrollments_seq.NEXTVAL;

      INSERT INTO enrollments
         (enrollment_id, student_id, course_id,
          enrollment_date, score, grade, status)
      VALUES
         (l_enroll_id, p_student_id, p_course_id,
          SYSDATE, NULL, NULL,
          reg_constants_pkg.c_enrollment_active);

      g_enrolled := g_enrolled + 1;

      p_message := 'Enrolled: ' || l_name || ' in ' || l_code
                   || ' (' || g_semester || ')';

      log_action(reg_constants_pkg.c_action_enroll,
                 p_student_id, p_course_id,
                 'Enrollment ' || l_enroll_id || ': ' || l_name
                 || ' in ' || l_code || ', seats left now '
                 || reg_util_pkg.seats_left(p_course_id));
   END enroll_student;

   -- --------------------------------------------------------
   -- PROCEDURE: enroll_student (version 2 - by course code)
   -- Purpose  : the same service for staff holding paper forms
   -- Params   : p_student_id IN, p_course_code IN,
   --            p_message OUT
   -- Note     : it only translates the code and then calls
   --            version 1, so the enrollment logic, the logging
   --            and the counters exist in ONE place only
   -- --------------------------------------------------------
   PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                            p_course_code IN  VARCHAR2,
                            p_message     OUT VARCHAR2) IS
      l_course_id courses.course_id%TYPE;
   BEGIN
      l_course_id := course_id_for_code(p_course_code);

      IF l_course_id IS NULL THEN
         g_enroll_rejected := g_enroll_rejected + 1;
         p_message := 'Rejected: COURSE NOT FOUND';

         log_action(reg_constants_pkg.c_action_enroll_rejected,
                    p_student_id, NULL,
                    'Unknown course code ''' || p_course_code || '''');
         RETURN;
      END IF;

      enroll_student(p_student_id, l_course_id, p_message);  -- version 1
   END enroll_student;

   -- --------------------------------------------------------
   -- PROCEDURE: record_score
   -- Purpose  : store a score and its letter grade
   -- Params   : p_enrollment_id IN, p_score IN,
   --            p_message OUT - 'Score saved: 87.5 (B)' or
   --            'Rejected: ...'
   -- Rules    : R5 range and rounding, R6 letter, R8 logging,
   --            R9 no COMMIT
   -- --------------------------------------------------------
   PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                          p_score         IN  NUMBER,
                          p_message       OUT VARCHAR2) IS
      l_student_id enrollments.student_id%TYPE;
      l_course_id  enrollments.course_id%TYPE;
      l_old_score  enrollments.score%TYPE;
      l_rounded    NUMBER;
      l_grade      VARCHAR2(2);
   BEGIN
      -- does the enrollment exist?
      BEGIN
         SELECT student_id, course_id, score
           INTO l_student_id, l_course_id, l_old_score
           FROM enrollments
          WHERE enrollment_id = p_enrollment_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: ENROLLMENT NOT FOUND';

            log_action(reg_constants_pkg.c_action_score_rejected,
                       NULL, NULL,
                       'No enrollment with id ' || p_enrollment_id);
            RETURN;
      END;

      -- R5 the score must be inside the valid range
      IF p_score IS NULL
         OR p_score < reg_constants_pkg.c_score_min
         OR p_score > reg_constants_pkg.c_score_max
      THEN
         g_scores_rejected := g_scores_rejected + 1;
         p_message := 'Rejected: SCORE OUT OF RANGE ('
                      || reg_constants_pkg.c_score_min || '-'
                      || reg_constants_pkg.c_score_max || ')';

         log_action(reg_constants_pkg.c_action_score_rejected,
                    l_student_id, l_course_id,
                    'Score ' || NVL(TO_CHAR(p_score), 'NULL')
                    || ' refused for enrollment ' || p_enrollment_id
                    || ', stored score unchanged ('
                    || NVL(TO_CHAR(l_old_score), 'not graded') || ')');
         RETURN;
      END IF;

      -- R5 rounding and R6 letter, both from reg_util_pkg
      l_rounded := reg_util_pkg.round_score(p_score);
      l_grade   := reg_util_pkg.letter_grade(l_rounded);

      UPDATE enrollments
         SET score = l_rounded,
             grade = l_grade
       WHERE enrollment_id = p_enrollment_id;

      g_scores_saved := g_scores_saved + 1;

      p_message := 'Score saved: '
                   || TRIM(TO_CHAR(l_rounded, 'FM9990.0'))
                   || ' (' || l_grade || ')';

      log_action(reg_constants_pkg.c_action_score,
                 l_student_id, l_course_id,
                 'Enrollment ' || p_enrollment_id || ': '
                 || NVL(TO_CHAR(l_old_score), 'not graded') || ' -> '
                 || TRIM(TO_CHAR(l_rounded, 'FM9990.0'))
                 || ' (' || l_grade || '), raw score ' || p_score);
   END record_score;

   -- --------------------------------------------------------
   -- PROCEDURE: recalculate_gpa
   -- Purpose  : refresh one student's GPA from the graded scores
   -- Params   : p_student_id IN,
   --            p_old_gpa OUT - the GPA before the change,
   --            p_new_gpa OUT - the GPA after it
   -- Rules    : R7 (average / 25, two decimals, never above 4,
   --            only when at least one course is graded),
   --            R8 logging, R9 no COMMIT
   -- --------------------------------------------------------
   PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                             p_old_gpa    OUT NUMBER,
                             p_new_gpa    OUT NUMBER) IS
      l_graded PLS_INTEGER;
      l_avg    NUMBER;
   BEGIN
      p_old_gpa := NULL;
      p_new_gpa := NULL;

      BEGIN
         SELECT gpa
           INTO p_old_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN;                      -- unknown student, nothing to do
      END;

      SELECT COUNT(score), AVG(score)
        INTO l_graded, l_avg
        FROM enrollments
       WHERE student_id = p_student_id;

      -- R7 recalculate only when something is graded
      IF l_graded = 0 THEN
         p_new_gpa := p_old_gpa;
         RETURN;
      END IF;

      p_new_gpa := LEAST(
                      ROUND(l_avg / reg_constants_pkg.c_gpa_divisor,
                            reg_constants_pkg.c_gpa_decimals),
                      reg_constants_pkg.c_gpa_max);

      UPDATE students
         SET gpa = p_new_gpa
       WHERE student_id = p_student_id;

      g_gpa_updates := g_gpa_updates + 1;

      log_action(reg_constants_pkg.c_action_gpa_update,
                 p_student_id, NULL,
                 'GPA ' || NVL(TO_CHAR(p_old_gpa), 'none') || ' -> '
                 || TO_CHAR(p_new_gpa) || ' from ' || l_graded
                 || ' graded course(s)');
   END recalculate_gpa;

   -- --------------------------------------------------------
   -- PROCEDURE: print_session_summary
   -- Purpose  : show what this session did, without writing
   --            anything to the database
   -- Params   : none
   -- Rules    : reads the private counters only
   -- --------------------------------------------------------
   PROCEDURE print_session_summary IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE('===========================================');
      DBMS_OUTPUT.PUT_LINE(' REGISTRAR SESSION SUMMARY');
      DBMS_OUTPUT.PUT_LINE('===========================================');
      DBMS_OUTPUT.PUT_LINE(' Semester          : ' || g_semester);
      DBMS_OUTPUT.PUT_LINE(' Session started   : '
                           || TO_CHAR(g_session_start,
                                      'DD-MON-YYYY HH24:MI:SS.FF3'));
      DBMS_OUTPUT.PUT_LINE(' Database user     : ' || USER);
      DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
      DBMS_OUTPUT.PUT_LINE(' Students enrolled : ' || g_enrolled);
      DBMS_OUTPUT.PUT_LINE(' Enrollments rejected : ' || g_enroll_rejected);
      DBMS_OUTPUT.PUT_LINE(' Scores saved      : ' || g_scores_saved);
      DBMS_OUTPUT.PUT_LINE(' Scores rejected   : ' || g_scores_rejected);
      DBMS_OUTPUT.PUT_LINE(' GPA updates       : ' || g_gpa_updates);
      DBMS_OUTPUT.PUT_LINE('===========================================');
   END print_session_summary;

   -- --------------------------------------------------------
   -- PROCEDURE: reset_session
   -- Purpose  : put every counter back to zero
   -- Params   : none
   -- Note     : the start time is kept - the session itself did
   --            not restart, only the counting did
   -- --------------------------------------------------------
   PROCEDURE reset_session IS
   BEGIN
      g_enrolled        := 0;
      g_enroll_rejected := 0;
      g_scores_saved    := 0;
      g_scores_rejected := 0;
      g_gpa_updates     := 0;

      DBMS_OUTPUT.PUT_LINE('registrar_pkg: session counters reset to zero.');
   END reset_session;

   -- =========================================================
   -- 3.4  INITIALIZATION SECTION
   -- Runs ONCE per session, the first time anything in this
   -- package is touched, before the caller's own statement.
   -- =========================================================
BEGIN
   g_session_start := SYSTIMESTAMP;

   BEGIN
      -- "the current semester": the semester most of the courses
      -- belong to, read from COURSES instead of being typed in
      SELECT semester
        INTO g_semester
        FROM (SELECT semester
                FROM courses
               WHERE semester IS NOT NULL
               GROUP BY semester
               ORDER BY COUNT(*) DESC, MAX(course_id) DESC)
       WHERE ROWNUM = 1;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         g_semester := 'UNKNOWN SEMESTER';
   END;

   DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg

PROMPT
PROMPT ============================================================
PROMPT The initialization section fires on the FIRST touch only
PROMPT ============================================================
BEGIN
   DBMS_OUTPUT.PUT_LINE('--- first call in this session ---');
   registrar_pkg.print_session_summary;
END;
/

BEGIN
   DBMS_OUTPUT.PUT_LINE('--- second call in the SAME session ---');
   DBMS_OUTPUT.PUT_LINE('(watch: "registrar_pkg loaded for ..." '
                        || 'does not appear again)');
   registrar_pkg.print_session_summary;
END;
/
