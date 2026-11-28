-- =====================================================================
-- FILE: 01_setup_and_baseline.sql
-- PURPOSE: Phase 0 - Create ENROLLMENT_AUDIT table/sequence & SQL baselines
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

set serveroutput on;

-- 0.1 Create ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
declare
  v_cnt number;
begin
  select count(*) into v_cnt from user_tables where table_name = 'ENROLLMENT_AUDIT';
  if v_cnt = 0 then
    execute immediate '
      create table enrollment_audit (
        audit_id      number primary key,
        enrollment_id number,
        student_id    number,
        course_id     number,
        action        char(1) not null check (action in (''I'', ''U'', ''D'')),
        old_status    varchar2(20),
        new_status    varchar2(20),
        old_score     number,
        new_score     number,
        old_grade     varchar2(5),
        new_grade     varchar2(5),
        changed_by    varchar2(30) default user,
        changed_at    timestamp default systimestamp
      )';
    dbms_output.put_line('Table ENROLLMENT_AUDIT created.');
  else
    dbms_output.put_line('Table ENROLLMENT_AUDIT already exists.');
  end if;

  select count(*) into v_cnt from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  if v_cnt = 0 then
    execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache';
    dbms_output.put_line('Sequence ENROLLMENT_AUDIT_SEQ created.');
  else
    dbms_output.put_line('Sequence ENROLLMENT_AUDIT_SEQ already exists.');
  end if;
end;
/

-- 0.2 SQL Baseline 1: Grade mismatches (rule R5 vs stored grade)
prompt === BASELINE 1: GRADE MISMATCHES ===
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade as stored_grade,
       case
         when e.score >= 90 then 'A'
         when e.score >= 80 then 'B'
         when e.score >= 70 then 'C'
         when e.score >= 60 then 'D'
         else 'F'
       end as correct_grade
  from enrollments e
  join students s on s.student_id = e.student_id
  join courses c  on c.course_id  = e.course_id
 where e.score is not null
   and nvl(e.grade, 'X') <>
       case
         when e.score >= 90 then 'A'
         when e.score >= 80 then 'B'
         when e.score >= 70 then 'C'
         when e.score >= 60 then 'D'
         else 'F'
       end
 order by e.enrollment_id;

-- 0.2 SQL Baseline 2: Capacity check (Active enrollments > max_students)
prompt === BASELINE 2: CAPACITY CHECK ===
select c.course_id,
       c.course_code,
       c.max_students,
       count(e.enrollment_id) as active_enrollments
  from courses c
  join enrollments e
    on e.course_id = c.course_id
   and e.status = 'Active'
 group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
 order by c.course_id;

-- 0.2 SQL Baseline 3: Formatting check (trimmed/proper names or lowercase email)
prompt === BASELINE 3: STUDENT FORMATTING CHECK ===
select student_id,
       first_name,
       last_name,
       email
  from students
 where email <> lower(trim(email))
    or first_name <> initcap(trim(first_name))
    or last_name <> initcap(trim(last_name))
 order by student_id;


