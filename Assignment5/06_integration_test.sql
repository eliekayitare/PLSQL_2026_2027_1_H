-- ============================================================
-- Script 06 - Phase 5.1: Integration test (Registration Day, packages)
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
-- What the task asks: in ONE transaction, prepare the test conditions,
-- run P1-P12, print the session summary, ROLLBACK, and prove with SQL
-- that ENROLLMENTS is back to 75 rows and REGISTRAR_LOG has no test rows.
--
-- My approach:
--  * Block 1 runs everything that changes data: no COMMIT, no DDL, so
--    the ROLLBACK that follows undoes all of it.
--  * Any ID I need (the enrollment created in P1) is found with SQL.
--  * The package counters are NOT database data, so ROLLBACK cannot
--    undo them. I print the summary again after the ROLLBACK to see this
--    (README question 3), and only then call reset_session (P13).
--  * P14 would not even compile, so it is a separate block kept as a
--    comment: uncomment it, run it alone, take the screenshot, comment it out.
--
-- HOW TO RUN: run the whole file with Run Script (F5).
-- For README question 2: the first time registrar_pkg is used in a new
-- session, the message 'registrar_pkg loaded for ...' appears. Reconnect
-- (new session) before running this file to see it.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Remember the last log_id before the test, to find the test rows later
VARIABLE v_start_log NUMBER
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_start_log FROM registrar_log;
END;
/

-- ============================================================
-- BLOCK 1: test conditions, P1 to P12
-- ============================================================
DECLARE
  v_msg          VARCHAR2(200);
  v_enr_id       enrollments.enrollment_id%TYPE;
  v_old          students.gpa%TYPE;
  v_new          students.gpa%TYPE;
  v_score_before enrollments.score%TYPE;
  v_score_after  enrollments.score%TYPE;
BEGIN
  -- Start from clean counters (this call also triggers the
  -- initialization section the first time in a session)
  registrar_pkg.reset_session;

  DBMS_OUTPUT.PUT_LINE('--- Test conditions ---');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

  DBMS_OUTPUT.PUT_LINE('--- Enrollment requests ---');
  registrar_pkg.enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE('P1  : ' || v_msg);

  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  DBMS_OUTPUT.PUT_LINE('P2  : ' || v_msg);

  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  DBMS_OUTPUT.PUT_LINE('P3  : ' || v_msg);

  registrar_pkg.enroll_student(1049, 104, v_msg);
  DBMS_OUTPUT.PUT_LINE('P4  : ' || v_msg);

  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  DBMS_OUTPUT.PUT_LINE('P5  : ' || v_msg);

  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  DBMS_OUTPUT.PUT_LINE('P6  : ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('--- Seats left ---');
  DBMS_OUTPUT.PUT_LINE('P7  : seats_left(103) = ' || reg_util_pkg.seats_left(103)
                       || ' and seats_left(''CS202'') = '
                       || reg_util_pkg.seats_left('CS202'));

  DBMS_OUTPUT.PUT_LINE('--- Scores ---');
  -- find the enrollment created in P1 with SQL (no typed ID)
  SELECT enrollment_id
  INTO   v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010
  AND    course_id  = 103;

  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('P8  : ' || v_msg);

  SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_score_after  FROM enrollments WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('P9  : ' || v_msg || ' | score of enrollment 5 before = '
                       || NVL(TO_CHAR(v_score_before), 'NULL')
                       || ', after = ' || NVL(TO_CHAR(v_score_after), 'NULL'));

  DBMS_OUTPUT.PUT_LINE('--- GPA ---');
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10 : GPA of 1010: ' || TO_CHAR(v_old, 'FM0.00')
                       || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  DBMS_OUTPUT.PUT_LINE('--- Tuition ---');
  DBMS_OUTPUT.PUT_LINE('P11 : 1001 = '
                       || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                       || ' and 1010 = '
                       || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('--- P12: session summary ---');
  registrar_pkg.print_session_summary;
END;
/

-- Log rows written by this run (before the rollback): the same counts
-- as the session summary
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
WHERE  log_id > :v_start_log
GROUP BY action
ORDER BY action;

-- ============================================================
-- ROLLBACK: undo the status change, the max_students change, the new
-- enrollment, the score, the GPA and the log rows
-- ============================================================
ROLLBACK;

-- ============================================================
-- BLOCK 2: README question 3 - summary AFTER the rollback, BEFORE
-- reset_session. Compare it with P12.
-- ============================================================
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- After ROLLBACK, before reset_session ---');
  registrar_pkg.print_session_summary;
END;
/

-- ============================================================
-- BLOCK 3: P13 - reset_session, then print_session_summary
-- ============================================================
BEGIN
  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('--- P13: after reset_session ---');
  registrar_pkg.print_session_summary;
END;
/

-- ============================================================
-- P14: a private routine cannot be called from outside.
-- To take the screenshot: remove the leading "-- " from the lines
-- below, run ONLY this block (select it and press F9/Ctrl+Enter),
-- screenshot the error PLS-00302, then put the "-- " back so the file
-- runs without errors.
-- ============================================================
-- DECLARE
--  v_result VARCHAR2(30);
--BEGIN
--   v_result := registrar_pkg.can_enroll(1010, 103);
-- END;
 /

-- ============================================================
-- P15: proof that the database is back to its original state
-- ============================================================
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;

SELECT COUNT(*) AS test_log_rows_left
FROM   registrar_log
WHERE  log_id > :v_start_log;

SELECT status AS status_of_1049 FROM students WHERE student_id = 1049;

SELECT max_students AS max_students_course_115
FROM   courses
WHERE  course_id = 115;