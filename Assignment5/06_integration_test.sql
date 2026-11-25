-- =====================================================================
-- FILE: 06_integration_test.sql
-- PURPOSE: Phase 5 - Integration test for Registrar Module 2.0
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

set serveroutput on;

declare
  v_msg        varchar2(400);
  v_seats_id   number;
  v_seats_code number;
  v_old_gpa    number;
  v_new_gpa    number;
  v_tuition1   number;
  v_tuition2   number;
  v_enroll_id  number;
begin
  -- Prepare test conditions inside the same transaction
  update students
     set status = 'Suspended'
   where student_id = 1049;

  update courses
     set max_students = 3
   where course_id = 115;

  -- P1: enroll_student(1010, 103, ...)
  registrar_pkg.enroll_student(1010, 103, v_msg);
  dbms_output.put_line('P1: ' || v_msg);

  select max(enrollment_id)
    into v_enroll_id
    from enrollments
   where student_id = 1010
     and course_id = 103;

  -- P2: enroll_student(1001, 'CS101', ...)
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  dbms_output.put_line('P2: ' || v_msg);

  -- P3: enroll_student(1016, 'CS501', ...)
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  dbms_output.put_line('P3: ' || v_msg);

  -- P4: enroll_student(1049, 104, ...)
  registrar_pkg.enroll_student(1049, 104, v_msg);
  dbms_output.put_line('P4: ' || v_msg);

  -- P5: enroll_student(1020, 'ENG101', ...)
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  dbms_output.put_line('P5: ' || v_msg);

  -- P6: enroll_student(1030, 'XX999', ...)
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  dbms_output.put_line('P6: ' || v_msg);

  -- P7: reg_util_pkg.seats_left(103) and seats_left('CS202')
  v_seats_id   := reg_util_pkg.seats_left(103);
  v_seats_code := reg_util_pkg.seats_left('CS202');
  dbms_output.put_line('P7: ID 103 = ' || v_seats_id || ', CS202 = ' || v_seats_code);

  -- P8: record_score(P1 enrollment, 87.3, ...)
  registrar_pkg.record_score(v_enroll_id, 87.3, v_msg);
  dbms_output.put_line('P8: ' || v_msg);

  -- P9: record_score(5, 105, ...)
  registrar_pkg.record_score(5, 105, v_msg);
  dbms_output.put_line('P9: ' || v_msg);

  -- P10: recalculate_gpa(1010, ...)
  registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  dbms_output.put_line('P10: ' || to_char(v_old_gpa, 'FM90.00') || ' -> ' || to_char(v_new_gpa, 'FM90.00'));

  -- P11: report_pkg.tuition_for_student(1001) and (1010)
  v_tuition1 := report_pkg.tuition_for_student(1001);
  v_tuition2 := report_pkg.tuition_for_student(1010);
  dbms_output.put_line('P11: ' || reg_util_pkg.format_rwf(v_tuition1) || ' and ' || reg_util_pkg.format_rwf(v_tuition2));

  -- P12: print_session_summary
  dbms_output.put_line('--- P12 Summary ---');
  registrar_pkg.print_session_summary;

  -- P13: reset_session, then print_session_summary
  dbms_output.put_line('--- P13 Reset Summary ---');
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;

  -- P14: Uncomment alone to demonstrate that can_enroll is private, then re-comment
  -- DECLARE
  --   v_test VARCHAR2(50);
  -- BEGIN
  --   v_test := registrar_pkg.can_enroll(1010, 103);
  -- END;
end;
/

-- P15: Roll back all test changes and verify
rollback;

select count(*) as enrollment_count
  from enrollments;

select count(*) as log_count
  from registrar_log;
