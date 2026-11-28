-- =====================================================================
-- file: 06_go_live_test.sql
-- purpose: phase 5.1 - go-live test g1 - g18
-- author: mugisha adore christian | id: 28859
-- =====================================================================

set serveroutput on;

declare
  v_mismatch_cnt number;
  v_first_name   students.first_name%type;
  v_last_name    students.last_name%type;
  v_email        students.email%type;
  v_status       students.status%type;
  v_new_stu_id   students.student_id%type;
  v_new_enr_id   enrollments.enrollment_id%type;
  v_g5_enr_id    enrollments.enrollment_id%type;
  v_g5_student_id students.student_id%type;
  v_g5_course_id courses.course_id%type;
  v_g6_student_id  students.student_id%type;
  v_g6_course_id   courses.course_id%type;
  v_g6_course_code courses.course_code%type;
  v_g6_gpa         students.gpa%type;
  v_g5_inserted boolean := false;
  v_email_suffix pls_integer := 0;
  v_enr_date     enrollments.enrollment_date%type;
  v_score        enrollments.score%type;
  v_grade        enrollments.grade%type;
  v_max_seats    courses.max_students%type;
  v_ins_cnt      number;
  v_upd_cnt      number;
  v_del_cnt      number;
  v_run_started_at timestamp := systimestamp;
begin
  -- g1: update enrollments set score = score where score is not null
  begin
    update enrollments
       set score = score
     where score is not null;
    dbms_output.put_line('G1: ' || sql%rowcount || ' rows updated.');

    select count(*)
      into v_mismatch_cnt
      from enrollments
     where score is not null
       and nvl(grade, 'X') <>
           case
             when score >= 90 then 'A'
             when score >= 80 then 'B'
             when score >= 70 then 'C'
             when score >= 60 then 'D'
             else 'F'
           end;
    dbms_output.put_line('G1 grade-mismatch rows remaining: ' || v_mismatch_cnt);
  exception
    when others then
      dbms_output.put_line('G1 FAIL: ' || sqlerrm);
  end;

  -- g2: insert a student with normalized names, assignment email, and default status
  begin
    select nvl(max(student_id), 1000) + 10
      into v_new_stu_id
      from students;

    v_email := 'Jane.Doe@Email.com';

    insert into students (student_id, first_name, last_name, email)
    values (v_new_stu_id, '  jane ', 'DOE', v_email);

    select first_name, last_name, email, status
      into v_first_name, v_last_name, v_email, v_status
      from students
     where student_id = v_new_stu_id;

    dbms_output.put_line(
      'G2: Stored as ' || v_first_name || ' / ' || v_last_name ||
      ' / ' || v_email || ' / ' || v_status
    );
  exception
    when others then
      dbms_output.put_line('G2 FAIL: ' || sqlerrm);
  end;

  -- g3: insert student with email 'jane.doe-at-email' -> expect -20101
  begin
    select nvl(max(student_id), 1000) + 1
      into v_new_stu_id
      from students;

    insert into students (student_id, first_name, last_name, email)
    values (v_new_stu_id, 'Bad', 'Email', 'jane.doe-at-email');

    dbms_output.put_line('G3 FAIL: insert succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_invalid_student then
        dbms_output.put_line('G3 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G3 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g4: update student 1001 set status = 'Expelled' -> expect -20101
  begin
    update students
       set status = 'Expelled'
     where student_id = 1001;

    dbms_output.put_line('G4 FAIL: update succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_invalid_student then
        dbms_output.put_line('G4 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G4 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g5: insert a nonduplicate enrollment with capacity available and no date or status
  begin
    select student_id, course_id
      into v_g5_student_id, v_g5_course_id
      from (
        select s.student_id, c.course_id
          from students s
          cross join courses c
         where s.status = reg_constants_pkg.c_status_active
           and not exists (
                 select 1
                   from enrollments e
                  where e.student_id = s.student_id
                    and e.course_id = c.course_id
               )
           and (
                 select count(*)
                   from enrollments e
                  where e.course_id = c.course_id
                    and e.status = reg_constants_pkg.c_status_active
               ) < c.max_students
           and (
                 c.course_code not like '%5__'
                 or nvl(s.gpa, 0) >= reg_constants_pkg.c_gpa_min_500
               )
         order by case when s.student_id = 1010 then 0 else 1 end,
                  case when c.course_id = 103 then 0 else 1 end,
                  s.student_id,
                  c.course_id
      )
     where rownum = 1;

    select nvl(max(enrollment_id), 0) + 10
      into v_g5_enr_id
      from enrollments;

    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_g5_enr_id, v_g5_student_id, v_g5_course_id);

    select enrollment_date, status
      into v_enr_date, v_status
      from enrollments
     where enrollment_id = v_g5_enr_id;

    v_g5_inserted := true;
    dbms_output.put_line(
      'G5: Inserted ID ' || v_g5_enr_id || ' for student ' ||
      v_g5_student_id || ' in course ' || v_g5_course_id ||
      ' with date ' ||
      to_char(v_enr_date, 'YYYY-MM-DD') || ' and status ' || v_status
    );
  exception
    when no_data_found then
      dbms_output.put_line(
        'G5 FAIL: no active, nonduplicate student/course pair with capacity available.'
      );
    when others then
      dbms_output.put_line('G5 FAIL: ' || sqlerrm);
  end;

  -- g6: choose an active student below the GPA threshold and a 500-level course
  begin
    select student_id, course_id, course_code, gpa
      into v_g6_student_id, v_g6_course_id, v_g6_course_code, v_g6_gpa
      from (
        select s.student_id,
               c.course_id,
               c.course_code,
               nvl(s.gpa, 0) as gpa
          from students s
          cross join courses c
         where s.status = reg_constants_pkg.c_status_active
           and nvl(s.gpa, 0) < reg_constants_pkg.c_gpa_min_500
           and c.course_code like '%5__'
         order by case when s.student_id = 1016 then 0 else 1 end,
                  case when c.course_id = 110 then 0 else 1 end,
                  s.student_id,
                  c.course_id
      )
     where rownum = 1;

    select nvl(max(enrollment_id), 0) + 1
      into v_new_enr_id
      from enrollments;

    dbms_output.put_line(
      'G6: Testing student ' || v_g6_student_id ||
      ' (GPA ' || to_char(v_g6_gpa, 'FM90.00') ||
      ') in ' || v_g6_course_code || ' (course ' || v_g6_course_id || ').'
    );

    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr_id, v_g6_student_id, v_g6_course_id);

    dbms_output.put_line('G6 FAIL: insert succeeded unexpectedly');
  exception
    when no_data_found then
      dbms_output.put_line(
        'G6 FAIL: no active student below the GPA threshold or no 500-level course was found.'
      );
    when others then
      if sqlcode = trg_support_pkg.c_err_gpa_too_low then
        dbms_output.put_line('G6 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G6 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g7: update student 1049 set status = 'Suspended' -> 1 enrollment set to Dropped
  begin
    update students
       set status = 'Suspended'
     where student_id = 1049;

    dbms_output.put_line('G7: Student 1049 updated to Suspended.');
  exception
    when others then
      dbms_output.put_line('G7 FAIL: ' || sqlerrm);
  end;

  -- g8: insert enrollment: student 1049, course 105 -> expect -20102
  begin
    select nvl(max(enrollment_id), 0) + 1
      into v_new_enr_id
      from enrollments;

    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr_id, 1049, 105);

    dbms_output.put_line('G8 FAIL: insert succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_student_not_active then
        dbms_output.put_line('G8 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G8 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g9: update course 115 set max_students = 3 -> allowed
  begin
    update courses
       set max_students = 3
     where course_id = 115;

    select max_students
      into v_max_seats
      from courses
     where course_id = 115;

    dbms_output.put_line('G9: Course 115 max_students set to ' || v_max_seats);
  exception
    when others then
      dbms_output.put_line('G9 FAIL: ' || sqlerrm);
  end;

  -- g10: insert enrollment: student 1020, course 115 -> expect -20103
  begin
    select nvl(max(enrollment_id), 0) + 1
      into v_new_enr_id
      from enrollments;

    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr_id, 1020, 115);

    dbms_output.put_line('G10 FAIL: insert succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_course_full then
        dbms_output.put_line('G10 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G10 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g11: update course 115 set max_students = 2 -> expect -20107
  begin
    update courses
       set max_students = 2
     where course_id = 115;

    dbms_output.put_line('G11 FAIL: update succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_capacity_too_low then
        dbms_output.put_line('G11 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G11 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g12: update the g5 enrollment set score = 87.3 -> stored as 87.5, grade B
  begin
    if v_g5_inserted then
      update enrollments
         set score = 87.3
       where enrollment_id = v_g5_enr_id;

      select score, grade
        into v_score, v_grade
        from enrollments
       where enrollment_id = v_g5_enr_id;

      dbms_output.put_line('G12: Stored as ' || to_char(v_score, 'FM990.0') || ', grade ' || v_grade);
    else
      dbms_output.put_line('G12 SKIP: G5 did not insert an enrollment.');
    end if;
  exception
    when others then
      dbms_output.put_line('G12 FAIL: ' || sqlerrm);
  end;

  -- g13: update enrollment 5 set score = 105 -> expect -20104
  begin
    update enrollments
       set score = 105
     where enrollment_id = 5;

    dbms_output.put_line('G13 FAIL: update succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_invalid_score then
        dbms_output.put_line('G13 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G13 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g14: update enrollment 5 set grade = 'A' -> expect -20105
  begin
    update enrollments
       set grade = 'A'
     where enrollment_id = 5;

    dbms_output.put_line('G14 FAIL: update succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_grade_change then
        dbms_output.put_line('G14 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G14 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g15: delete course 101 -> expect -20106
  begin
    delete from courses
     where course_id = 101;

    dbms_output.put_line('G15 FAIL: delete succeeded unexpectedly');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_course_in_use then
        dbms_output.put_line('G15 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G15 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g16: maintenance mode on, delete enrollment 75, maintenance mode off -> expect -20108
  begin
    trg_support_pkg.set_maintenance_mode(true);
    delete from enrollments
     where enrollment_id = 75;
    trg_support_pkg.set_maintenance_mode(false);
    dbms_output.put_line('G16 FAIL: delete succeeded unexpectedly');
  exception
    when others then
      trg_support_pkg.set_maintenance_mode(false);
      if sqlcode = trg_support_pkg.c_err_maintenance_mode then
        dbms_output.put_line('G16 PASS (' || sqlcode || '): ' || sqlerrm);
      else
        dbms_output.put_line('G16 FAIL (' || sqlcode || '): ' || sqlerrm);
      end if;
  end;

  -- g17: count enrollment_audit rows generated during this run
  select count(case when action = 'I' then 1 end),
         count(case when action = 'U' then 1 end),
         count(case when action = 'D' then 1 end)
    into v_ins_cnt, v_upd_cnt, v_del_cnt
    from enrollment_audit
   where changed_at >= v_run_started_at;

  dbms_output.put_line('G17: I=' || v_ins_cnt || ', U=' || v_upd_cnt || ', D=' || v_del_cnt);

  -- run audit_report before rollback
  dbms_output.put_line('--- AUDIT REPORT ---');
  report_pkg.audit_report(v_run_started_at);
exception
  when others then
    rollback;
    raise;
end;
/

-- g18: rollback and verify original state
rollback;

select
  (select count(*) from enrollments) as enrollments_cnt,
  (select count(*) from students) as students_cnt,
  (select max_students from courses where course_id = 115) as course_115_seats,
  (select count(*) from enrollment_audit) as audit_rows_cnt
from dual;


