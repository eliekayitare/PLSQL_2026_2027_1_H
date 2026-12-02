-- ============================================================
-- FILE    : 06_integration_test.sql
-- PHASE   : 5.1 - Integration test (13 pts)
-- PURPOSE : prove that Registrar Module 2.0 still obeys every
--           business rule, inside ONE transaction that is rolled
--           back at the end, so the database is left untouched.
-- Author  : Christian KARURANGA | ID: 27839
-- ------------------------------------------------------------
-- R9 reminder: no package COMMITs or ROLLBACKs. This script is
-- the caller, so the single ROLLBACK below belongs here.
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200
SET FEEDBACK ON

-- remembered so that the proof at the end is exact
VARIABLE b_enr_before NUMBER
VARIABLE b_log_before NUMBER

BEGIN
   SELECT COUNT(*)              INTO :b_enr_before FROM enrollments;
   SELECT NVL(MAX(log_id), 0)   INTO :b_log_before FROM registrar_log;

   DBMS_OUTPUT.PUT_LINE('ENROLLMENTS before the test : ' || :b_enr_before);
   DBMS_OUTPUT.PUT_LINE('Highest REGISTRAR_LOG id    : ' || :b_log_before);
END;
/

PROMPT
PROMPT ============================================================
PROMPT STEP 1 - prepare the test conditions (same transaction)
PROMPT ============================================================

UPDATE students
   SET status = 'Suspended'
 WHERE student_id = 1049;

UPDATE courses
   SET max_students = 3
 WHERE course_id = 115;

-- the tests assume course 115 is ENG101; this shows whether it is
SELECT course_id, course_code, max_students,
       reg_util_pkg.seats_left(course_id) AS seats_left
  FROM courses
 WHERE course_id IN (103, 115)
    OR UPPER(course_code) IN ('CS202', 'ENG101', 'CS101', 'CS501');

PROMPT
PROMPT ============================================================
PROMPT STEP 2 - tests P1 to P12
PROMPT ============================================================

DECLARE
   l_msg       VARCHAR2(400);
   l_p1_enr    enrollments.enrollment_id%TYPE;
   l_old_gpa   NUMBER;
   l_new_gpa   NUMBER;
   l_seats_id  NUMBER;
   l_seats_cd  NUMBER;
   l_score_before enrollments.score%TYPE;
   l_score_after  enrollments.score%TYPE;
   l_t1001     NUMBER;
   l_t1010     NUMBER;

   -- small helper so every test is reported the same way
   PROCEDURE show(p_test     IN VARCHAR2,
                  p_call     IN VARCHAR2,
                  p_expected IN VARCHAR2,
                  p_actual   IN VARCHAR2) IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE(RPAD('-', 78, '-'));
      DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || p_call);
      DBMS_OUTPUT.PUT_LINE('     expected : ' || p_expected);
      DBMS_OUTPUT.PUT_LINE('     ACTUAL   : ' || p_actual);
   END show;
BEGIN
   ---------------------------------------------------------------
   -- P1  a clean enrollment by course id
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1010, 103, l_msg);
   show('P1', 'enroll_student(1010, 103, ...)',
        'Enrolled', l_msg);

   ---------------------------------------------------------------
   -- P2  R2 - the student already has that course
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1001, 'CS101', l_msg);
   show('P2', 'enroll_student(1001, ''CS101'', ...)',
        'Rejected: ALREADY ENROLLED', l_msg);

   ---------------------------------------------------------------
   -- P3  R4 - 500-level course, GPA below 3.0
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1016, 'CS501', l_msg);
   show('P3', 'enroll_student(1016, ''CS501'', ...)',
        'Rejected: GPA TOO LOW', l_msg);

   ---------------------------------------------------------------
   -- P4  R1 - the student is Suspended
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1049, 104, l_msg);
   show('P4', 'enroll_student(1049, 104, ...)',
        'Rejected: STUDENT NOT ACTIVE', l_msg);

   ---------------------------------------------------------------
   -- P5  R3 - capacity reached (max_students set to 3 above)
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1020, 'ENG101', l_msg);
   show('P5', 'enroll_student(1020, ''ENG101'', ...)',
        'Rejected: COURSE FULL', l_msg);

   ---------------------------------------------------------------
   -- P6  the code on the paper form does not exist
   ---------------------------------------------------------------
   registrar_pkg.enroll_student(1030, 'XX999', l_msg);
   show('P6', 'enroll_student(1030, ''XX999'', ...)',
        'Rejected: COURSE NOT FOUND', l_msg);

   ---------------------------------------------------------------
   -- P7  both overloads of seats_left agree
   ---------------------------------------------------------------
   l_seats_id := reg_util_pkg.seats_left(103);
   l_seats_cd := reg_util_pkg.seats_left('CS202');
   show('P7', 'seats_left(103) / seats_left(''CS202'')',
        'both return 14',
        'by id = ' || l_seats_id || ', by code = ' || l_seats_cd
        || CASE WHEN l_seats_id = l_seats_cd
                THEN '  (they agree)' ELSE '  (THEY DIFFER)' END);

   ---------------------------------------------------------------
   -- P8  R5 + R6 - the id of the P1 enrollment is FOUND, not typed
   ---------------------------------------------------------------
   SELECT enrollment_id
     INTO l_p1_enr
     FROM enrollments
    WHERE student_id = 1010
      AND course_id  = 103;

   registrar_pkg.record_score(l_p1_enr, 87.3, l_msg);
   show('P8', 'record_score(' || l_p1_enr || ' = P1 enrollment, 87.3, ...)',
        'Score saved: 87.5 (B)', l_msg);

   ---------------------------------------------------------------
   -- P9  R5 - 105 is out of range, the stored score must not move
   ---------------------------------------------------------------
   BEGIN
      SELECT score INTO l_score_before
        FROM enrollments WHERE enrollment_id = 5;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN l_score_before := NULL;
   END;

   registrar_pkg.record_score(5, 105, l_msg);

   BEGIN
      SELECT score INTO l_score_after
        FROM enrollments WHERE enrollment_id = 5;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN l_score_after := NULL;
   END;

   show('P9', 'record_score(5, 105, ...)',
        'Rejected, score unchanged',
        l_msg || ' | score before = ' || NVL(TO_CHAR(l_score_before), 'NULL')
        || ', after = ' || NVL(TO_CHAR(l_score_after), 'NULL')
        || CASE WHEN NVL(l_score_before, -1) = NVL(l_score_after, -1)
                THEN '  (unchanged)' ELSE '  (CHANGED!)' END);

   ---------------------------------------------------------------
   -- P10 R7 - GPA recalculated after the new score
   ---------------------------------------------------------------
   registrar_pkg.recalculate_gpa(1010, l_old_gpa, l_new_gpa);
   show('P10', 'recalculate_gpa(1010, ...)',
        '2.80 -> 3.05',
        NVL(TO_CHAR(l_old_gpa, 'FM90.00'), 'NULL') || ' -> '
        || NVL(TO_CHAR(l_new_gpa, 'FM90.00'), 'NULL'));

   ---------------------------------------------------------------
   -- P11 R10 - tuition from report_pkg
   ---------------------------------------------------------------
   l_t1001 := report_pkg.tuition_for_student(1001);
   l_t1010 := report_pkg.tuition_for_student(1010);
   show('P11', 'tuition_for_student(1001) / (1010)',
        'RWF 2,100,000 and RWF 1,500,000',
        reg_util_pkg.format_rwf(l_t1001) || ' and '
        || reg_util_pkg.format_rwf(l_t1010));

   ---------------------------------------------------------------
   -- P12 the session counters
   ---------------------------------------------------------------
   DBMS_OUTPUT.PUT_LINE(RPAD('-', 78, '-'));
   DBMS_OUTPUT.PUT_LINE('P12  print_session_summary');
   DBMS_OUTPUT.PUT_LINE('     expected : Enrolled 1, Rejected 5, '
                        || 'Scores saved 1, Scores rejected 1, GPA updates 1');
   DBMS_OUTPUT.PUT_LINE('     ACTUAL   :');
   registrar_pkg.print_session_summary;
END;
/

PROMPT
PROMPT ============================================================
PROMPT STEP 3 - what the test wrote, before the ROLLBACK
PROMPT ============================================================

COLUMN action  FORMAT A16
COLUMN details FORMAT A62

SELECT log_id, action, student_id, course_id, details
  FROM registrar_log
 WHERE log_id > :b_log_before
 ORDER BY log_id;

SELECT COUNT(*) AS enrollments_during_test FROM enrollments;

PROMPT
PROMPT ============================================================
PROMPT STEP 4 - ROLLBACK: the caller owns the transaction (R9)
PROMPT ============================================================

ROLLBACK;

PROMPT
PROMPT ============================================================
PROMPT README QUESTION 3 - the summary AFTER the rollback,
PROMPT                     BEFORE reset_session
PROMPT ============================================================
BEGIN
   registrar_pkg.print_session_summary;
END;
/

PROMPT
PROMPT ============================================================
PROMPT P13 - reset_session, then the summary again
PROMPT       expected: all counters 0
PROMPT ============================================================
BEGIN
   registrar_pkg.reset_session;
   registrar_pkg.print_session_summary;
END;
/

PROMPT
PROMPT ============================================================
PROMPT P14 - can_enroll is PRIVATE: calling it from outside must
PROMPT       fail with PLS-00302 (component must be declared).
PROMPT       Uncomment the block, run it, take the screenshot,
PROMPT       then comment it out again so the script still runs
PROMPT       from top to bottom without an error.
PROMPT ============================================================
-- DECLARE
--    l_verdict VARCHAR2(30);
-- BEGIN
--    l_verdict := registrar_pkg.can_enroll(1010, 103);
--    DBMS_OUTPUT.PUT_LINE(l_verdict);
-- END;
-- /

PROMPT
PROMPT ============================================================
PROMPT P15 - proof that the database is back where it started
PROMPT ============================================================

PROMPT ---- ENROLLMENTS must be back to 75 rows ----
SELECT COUNT(*)                        AS enrollments_now,
       :b_enr_before                   AS enrollments_before,
       CASE WHEN COUNT(*) = :b_enr_before
            THEN 'RESTORED' ELSE 'NOT RESTORED' END AS verdict
  FROM enrollments;

PROMPT ---- no REGISTRAR_LOG row from this test survived ----
SELECT COUNT(*) AS test_log_rows_left,
       CASE WHEN COUNT(*) = 0
            THEN 'CLEAN' ELSE 'ROWS LEFT BEHIND' END AS verdict
  FROM registrar_log
 WHERE log_id > :b_log_before;

PROMPT ---- the P1 enrollment is gone ----
SELECT COUNT(*) AS p1_rows_left
  FROM enrollments
 WHERE student_id = 1010
   AND course_id  = 103;

PROMPT ---- the prepared conditions were rolled back too ----
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, course_code, max_students FROM courses WHERE course_id = 115;

PROMPT ---- student 1010's GPA is the original value again ----
SELECT student_id, gpa FROM students WHERE student_id = 1010;

PROMPT
PROMPT Integration test finished. Nothing was committed.
PROMPT (REGISTRAR_LOG_SEQ and ENROLLMENTS_SEQ keep the numbers they
PROMPT  handed out - a sequence is never rolled back. That leaves a
PROMPT  gap in the ids but no row in any table.)
