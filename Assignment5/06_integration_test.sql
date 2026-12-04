SET SERVEROUTPUT ON
-- ===========================================
-- PHASE 5.1: Integration test (one transaction, ends with ROLLBACK)
-- Names: NYIRIHIRWE Mike Oneal| ID:20251SEN107
-- ===========================================
DECLARE
  v_msg VARCHAR2(200);
  v_enr enrollments.enrollment_id%TYPE;
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  registrar_pkg.reset_session;

  -- test conditions
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id = 115;

  -- P1 to P6
  registrar_pkg.enroll_student(1010, 103, v_msg);       DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);   DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);   DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);       DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);  DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);   DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

  -- P7
  DBMS_OUTPUT.PUT_LINE('P7: seats_left(103)=' || reg_util_pkg.seats_left(103)
                       || ' seats_left(''CS202'')=' || reg_util_pkg.seats_left('CS202'));

  -- P8, P9 (enrollment ID found with SQL)
  SELECT enrollment_id INTO v_enr FROM enrollments
  WHERE  student_id = 1010 AND course_id = 103 AND status = 'Active';
  registrar_pkg.record_score(v_enr, 87.3, v_msg);  DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);
  registrar_pkg.record_score(5, 105, v_msg);       DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);

  -- P10
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10: GPA 1010 ' || v_old || ' -> ' || v_new);

  -- P11
  DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                       || ' ; 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12
  registrar_pkg.print_session_summary;
END;
/

-- log rows per action for this run (before ROLLBACK)
SELECT action, COUNT(*) AS rows_logged FROM registrar_log GROUP BY action ORDER BY action;

ROLLBACK;

-- README question 3: counters AFTER the rollback, before reset_session
BEGIN
  registrar_pkg.print_session_summary;
END;
/

-- P13
BEGIN
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/

-- P15
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback    FROM registrar_log;

-- P14: uncomment, run once, take the PLS-00302 screenshot, then comment it out again
-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /
