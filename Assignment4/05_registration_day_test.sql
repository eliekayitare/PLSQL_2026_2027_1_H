-- ===============================================
--   script: 05_registration_day_test.sql
--   purpose: phase 4 - registration day integration test
--   author: mugisha adore christian  id: 28859
-- ===============================================

set serveroutput on;
set verify off;

declare
    v_msg             varchar2(300);
    v_enrollment_id   enrollments.enrollment_id%type;
    v_old_gpa         students.gpa%type;
    v_new_gpa         students.gpa%type;
    v_log_start       registrar_log.log_id%type;
begin
    select nvl(max(log_id), 0)
    into v_log_start
    from registrar_log;

    -- step 1: test conditions.
    update students
    set status = 'suspended'
    where student_id = 1049;

    update courses
    set max_students = 3
    where course_id = 115;

    -- step 2: enrollment requests (t1-t7).
    for r_request in (
        select 1010 as student_id, 103 as course_id from dual
        union all select 1001, 101 from dual
        union all select 1016, 110 from dual
        union all select 1049, 104 from dual
        union all select 1020, 115 from dual
        union all select 9999, 101 from dual
        union all select 1030, 999 from dual
    ) loop
        pr_enroll_student(r_request.student_id, r_request.course_id, v_msg);
        dbms_output.put_line(
            'enrollment ' || r_request.student_id || '/' ||
            r_request.course_id || ': ' || v_msg
        );
    end loop;

    -- step 3: scores (t8-t11).
    select enrollment_id
    into v_enrollment_id
    from enrollments
    where student_id = 1010
      and course_id = 103;

    pr_record_score(v_enrollment_id, 87.3, v_msg);
    dbms_output.put_line('score 1010/103: ' || v_msg);

    pr_record_score(3, 91.2, v_msg);
    dbms_output.put_line('score enrollment 3: ' || v_msg);

    pr_record_score(5, 105, v_msg);
    dbms_output.put_line('score enrollment 5: ' || v_msg);

    pr_record_score(9999, 80, v_msg);
    dbms_output.put_line('score enrollment 9999: ' || v_msg);

    -- step 4: gpa recalculation (t12-t13).
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    dbms_output.put_line(
        'student 1001 gpa: ' || v_old_gpa || ' -> ' || v_new_gpa
    );

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    dbms_output.put_line(
        'student 1010 gpa: ' || v_old_gpa || ' -> ' || v_new_gpa
    );

    -- step 5: report (t14).
    pr_course_report('computer science');

    -- step 6: verification before rollback.
    dbms_output.put_line('log rows for this run:');
    for r_log in (
        select action, count(*) as action_count
        from registrar_log
        where log_id > v_log_start
        group by action
        order by action
    ) loop
        dbms_output.put_line('  ' || r_log.action || ': ' || r_log.action_count);
    end loop;

    dbms_output.put_line('valid module objects:');
    for r_object in (
        select object_type, object_name, status
        from user_objects
        where object_type in ('function', 'procedure')
        order by object_type, object_name
    ) loop
        dbms_output.put_line(
            '  ' || r_object.object_type || ' ' ||
            r_object.object_name || ': ' || r_object.status
        );
    end loop;

    -- step 7: clean up and verify.
    rollback;

    dbms_output.put_line('after rollback:');
    declare
        v_enrollment_count number;
        v_test_log_count   number;
    begin
        select count(*) into v_enrollment_count from enrollments;
        select count(*)
        into v_test_log_count
        from registrar_log
        where log_id > v_log_start;

        dbms_output.put_line('  enrollments: ' || v_enrollment_count);
        dbms_output.put_line('  test log rows: ' || v_test_log_count);
    end;
end;
/
