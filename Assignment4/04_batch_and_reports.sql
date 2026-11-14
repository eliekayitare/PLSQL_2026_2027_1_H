-- ==================================================
--   script: 04_batch_and_reports.sql
--   purpose: phase 3 - batch processing and reports
--            for the auca registrar module.
--   author: mugisha adore christian  id: 28859
-- ==================================================

set serveroutput on;

-- 3.0: course report
create or replace procedure pr_course_report (
    p_course_name in courses.course_name%type
) is
begin
    dbms_output.put_line('course report: ' || p_course_name);
    for r_course in (
        select c.course_code,
               c.course_name,
               c.max_students,
               count(case when e.status = 'active' then 1 end) as active_enrollments,
               count(case when e.score is not null then 1 end) as graded_enrollments,
               round(avg(e.score), 2) as average_score
        from courses c
        left join enrollments e on e.course_id = c.course_id
        where c.course_name = p_course_name
        group by c.course_code, c.course_name, c.max_students
    ) loop
        dbms_output.put_line(
            r_course.course_code || ' | capacity=' || r_course.max_students ||
            ' | active=' || r_course.active_enrollments ||
            ' | graded=' || r_course.graded_enrollments ||
            ' | average=' || nvl(to_char(r_course.average_score), 'n/a')
        );
    end loop;
end;
/

-- 3.1: batch procedure - pr_batch_recalculate_gpas
create or replace procedure pr_batch_recalculate_gpas (
    p_updated_count out number
) is
    -- explicit cursor to select all student records
    cursor c_students is
        select student_id, gpa from students;

    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
    v_count   number := 0;
begin
    for r_student in c_students loop
        pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

        if nvl(v_old_gpa, -1) != nvl(v_new_gpa, -1) then
            v_count := v_count + 1;
        end if;
    end loop;

    p_updated_count := v_count;

end;
/

-- 3.2: batch execution & audit report test block
declare
    v_changed_count number;
begin
    dbms_output.put_line('==================================================');
    dbms_output.put_line('          batch gpa task         ');
    dbms_output.put_line('==================================================');

    pr_batch_recalculate_gpas(v_changed_count);

    dbms_output.put_line('status: success');
    dbms_output.put_line('total student records: all active students');
    dbms_output.put_line('total student gpas modified:   ' || v_changed_count);
    dbms_output.put_line('==================================================');
end;
/

-- check recent batch actions from audit log
select
    log_id,
    action,
    student_id,
    details,
    logged_by,
    to_char(logged_at, 'yyyy-mm-dd hh24:mi:ss') as log_timestamp
from registrar_log
where action = 'gpa_update'
  and logged_at >= sysdate - 1
order by log_id desc;

