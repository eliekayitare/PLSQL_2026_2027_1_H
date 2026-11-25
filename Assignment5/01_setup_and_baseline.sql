-- =====================================================
-- script : 01_setup_and_baseline.sql
-- Purpose : Create the audit objects when absent and capture SQL baselines.
-- Author  : Mugisha Adore Christian | ID: 28859
-- =====================================================

set serveroutput on

declare
  v_cnt number;
begin
  -- Sequence
  select count(*) into v_cnt
    from user_sequences
   where sequence_name = 'REGISTRAR_LOG_SEQ';

  if v_cnt = 0 then
    execute immediate 'create sequence registrar_log_seq start with 1 increment by 1';
    dbms_output.put_line('Created REGISTRAR_LOG_SEQ');
  else
    dbms_output.put_line('REGISTRAR_LOG_SEQ already exists - kept');
  end if;

  -- Table
  select count(*) into v_cnt
    from user_tables
   where table_name = 'REGISTRAR_LOG';

  if v_cnt = 0 then
    execute immediate '
      create table registrar_log (
        log_id     number primary key,
        action     varchar2(30) not null
                   constraint chk_reglog_action check (action in
                     (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                      ''SCORE_REJECTED'',''GPA_UPDATE'')),
        student_id number,
        course_id  number,
        details    varchar2(400),
        logged_by  varchar2(50) default user,
        logged_at  date default sysdate
      )';
    dbms_output.put_line('Created REGISTRAR_LOG');
  else
    dbms_output.put_line('REGISTRAR_LOG already exists - kept');
  end if;
end;
/

-- BASELINE 1: Tuition Baseline (Students 1001 to 1010)
select
    s.student_id,
    s.first_name || ' ' || s.last_name as full_name,
    count(e.course_id) as active_enrollments,
    nvl(sum(c.credits), 0) as total_credits,
    nvl(sum(c.credits), 0) * 150000 as tuition
from students s
left join enrollments e on s.student_id = e.student_id and e.status = 'Active'
left join courses c on e.course_id = c.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

-- BASELINE 2: Grade Distribution for CS Courses

select
    c.course_code,
    sum(case when e.score >= 90 then 1 else 0 end) as grade_a,
    sum(case when e.score >= 80 and e.score < 90 then 1 else 0 end) as grade_b,
    sum(case when e.score >= 70 and e.score < 80 then 1 else 0 end) as grade_c,
    sum(case when e.score >= 60 and e.score < 70 then 1 else 0 end) as grade_d,
    sum(case when e.score < 60 then 1 else 0 end) as grade_f,
    sum(case when e.score is null then 1 else 0 end) as ungraded
from courses c
left join enrollments e on c.course_id = e.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- BASELINE 3: Current Objects in USER_OBJECTS

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order by object_type, object_name;

