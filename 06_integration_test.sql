-- Phase 5.1: 06_integration_test.sql
SET SERVEROUTPUT ON
DECLARE
  v_msg   VARCHAR2(200);
  v_enr   NUMBER;
  v_old   NUMBER;
  v_new   NUMBER;
  v_base  NUMBER;
  v_cnt   NUMBER;
BEGIN
  -- remember the last log id, so we can find test rows later
  SELECT NVL(MAX(log_id), 0) INTO v_base FROM registrar_log;
  registrar_pkg.reset_session;

  -- test conditions (inside the same transaction)
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

  DBMS_OUTPUT.PUT_LINE('--- Enrollment tests ---');
  registrar_pkg.enroll_student(1010, 103, v_msg);      DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);  DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);  DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);      DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg); DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);  DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('--- Seats ---');
  DBMS_OUTPUT.PUT_LINE('P7: seats_left(103) = ' || reg_util_pkg.seats_left(103)
                       || ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

  DBMS_OUTPUT.PUT_LINE('--- Scores and GPA ---');
  SELECT enrollment_id INTO v_enr FROM enrollments
  WHERE student_id = 1010 AND course_id = 103;        -- found with SQL, not typed
  registrar_pkg.record_score(v_enr, 87.3, v_msg);     DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);
  registrar_pkg.record_score(5, 105, v_msg);          DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  DBMS_OUTPUT.PUT_LINE('--- Tuition ---');
  DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                       || ' | 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('--- Session summary ---');
  registrar_pkg.print_session_summary;                 -- P12
  DBMS_OUTPUT.PUT_LINE('Log rows written by this test:');
  FOR r IN (SELECT action, COUNT(*) AS c FROM registrar_log
            WHERE log_id > v_base GROUP BY action ORDER BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('  ' || r.action || ': ' || r.c);
  END LOOP;

  registrar_pkg.reset_session;                         -- P13
  DBMS_OUTPUT.PUT_LINE('P13 after reset_session:');
  registrar_pkg.print_session_summary;

  ROLLBACK;                                            -- the caller decides (R9)

  SELECT COUNT(*) INTO v_cnt FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('P15: enrollments after ROLLBACK = ' || v_cnt);
  SELECT COUNT(*) INTO v_cnt FROM registrar_log WHERE log_id > v_base;
  DBMS_OUTPUT.PUT_LINE('P15: test rows left in REGISTRAR_LOG = ' || v_cnt);
END;
/

-- P15 proof in plain SQL
SELECT COUNT(*) AS total_enrollments FROM enrollments;

-- P14: private routine cannot be called from outside.
--  i runed this ONCE, took the screenshot which showed PLS-00302 error, 
-- then i had to comment it again and i provided the screenshot in my readme and report file:
--BEGIN
 --DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
--END;
--/

-- README question 3 and also i provided the screenshots in the readme
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
  ROLLBACK;
  registrar_pkg.print_session_summary;   -- still shows Enrolled 1
  registrar_pkg.reset_session;
END;
/