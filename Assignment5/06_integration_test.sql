-- ===========================================================
-- SCRIPT  : 06_integration_test.sql   
-- Purpose : run tests P1-P15 in ONE transaction, then ROLLBACK.
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- Run in SQL*Plus / SQL Developer script mode (F5) with SERVEROUTPUT on.
-- ===========================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- Counts BEFORE the test (used by P15)
VARIABLE v_enr_before NUMBER
VARIABLE v_log_before NUMBER
BEGIN
  SELECT COUNT(*) INTO :v_enr_before FROM enrollments;
  SELECT COUNT(*) INTO :v_log_before FROM registrar_log;
END;
/
PRINT v_enr_before v_log_before

-- Test conditions (still inside the same transaction)
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

DECLARE
  v_msg     VARCHAR2(400);
  v_enr_id  NUMBER;
  v_old     NUMBER;
  v_new     NUMBER;
  v_score_before NUMBER;
  v_score_after  NUMBER;
  v_s1      NUMBER;
  v_s2      NUMBER;

  PROCEDURE show(p_test VARCHAR2, p_expected VARCHAR2, p_actual VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || '| Expected: ' || RPAD(p_expected, 38)
                         || '| Actual: ' || p_actual);
  END show;
BEGIN
  -- start from clean counters so the P12 summary is exact
  registrar_pkg.reset_session;

  -- P1
  registrar_pkg.enroll_student(1010, 103, v_msg);
  show('P1', 'Enrolled', v_msg);

  -- P2
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  show('P2', 'Rejected: ALREADY ENROLLED', v_msg);

  -- P3
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  show('P3', 'Rejected: GPA TOO LOW', v_msg);

  -- P4
  registrar_pkg.enroll_student(1049, 104, v_msg);
  show('P4', 'Rejected: STUDENT NOT ACTIVE', v_msg);

  -- P5
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  show('P5', 'Rejected: COURSE FULL', v_msg);

  -- P6
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  show('P6', 'Rejected: COURSE NOT FOUND', v_msg);

  -- P7
  v_s1 := reg_util_pkg.seats_left(103);
  v_s2 := reg_util_pkg.seats_left('CS202');
  show('P7', 'Both return 14', v_s1 || ' and ' || v_s2);

  -- P8: find the enrollment created in P1 with SQL
  SELECT enrollment_id INTO v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
  show('P8', 'Score saved: 87.5 (B)', v_msg);

  -- P9: invalid score on enrollment 5, score must stay unchanged
  SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_score_after  FROM enrollments WHERE enrollment_id = 5;
  show('P9', 'Rejected, score unchanged',
       v_msg || ' | score before=' || NVL(TO_CHAR(v_score_before),'NULL')
             || ', after=' || NVL(TO_CHAR(v_score_after),'NULL'));

  -- P10
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', '2.80 -> 3.05',
       TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  -- P11
  show('P11', 'RWF 2,100,000 and RWF 1,500,000',
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' and '
       || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12
  DBMS_OUTPUT.PUT_LINE('P12  | Expected: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1');
  registrar_pkg.print_session_summary;

  -- P14: private function called from outside -> compile error PLS-00302.
  -- 1) un-comment the line below, run the block, take the screenshot,
  -- 2) comment it out again so the rest of the script runs.
  -- v_msg := registrar_pkg.can_enroll(1010, 103);
END;
/

-- P15 (and a look at what the log holds BEFORE the rollback)
SELECT action, student_id, course_id, details FROM registrar_log
WHERE  logged_at >= SYSDATE - 1/24
ORDER BY log_id;

ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;      -- expect 75

SELECT COUNT(*) AS log_rows_after,
       :v_log_before AS log_rows_before,
       CASE WHEN COUNT(*) = :v_log_before THEN 'NO TEST ROWS LEFT' ELSE 'CHECK!' END AS result
FROM   registrar_log;

SELECT status FROM students WHERE student_id = 1049;                 -- back to Active
SELECT max_students FROM courses WHERE course_id = 115;              -- back to original

-- README question 3: summary AFTER the rollback and BEFORE reset_session
-- (the package was already initialised in this session, so its counters are still there)
EXEC registrar_pkg.print_session_summary

-- P13 (placed here so README question 3 can be observed first):
-- reset_session, then the summary must show all counters at 0
EXEC registrar_pkg.reset_session
PROMPT P13 | Expected: all counters 0
EXEC registrar_pkg.print_session_summary