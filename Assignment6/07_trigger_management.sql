-- =====================================================================
-- file: 07_trigger_management.sql
-- purpose: phase 5.2 - dba trigger inspection, disable/enable test, and final baselines
-- author: mugisha adore christian | id: 28859
-- =====================================================================

set serveroutput on;

-- 1. list all triggers from user_triggers
select trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
  from user_triggers
 order by table_name, trigger_name;

-- 2. disable trg_enrollments_audit, test update without audit row, rollback, re-enable
alter trigger trg_enrollments_audit disable;

update enrollments
   set score = score
 where enrollment_id = 1;

select count(*) as audit_rows_while_disabled
  from enrollment_audit;

rollback;

alter trigger trg_enrollments_audit enable;

-- 3. verify all triggers are enabled & valid and packages are valid
select trigger_name,
       status
  from user_triggers
 order by trigger_name;

select object_name,
       object_type,
       status
  from user_objects
 where object_type in ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
   and object_name in (
         'TRG_STUDENTS_VALIDATE',
         'TRG_ENROLLMENTS_BEFORE_INSERT',
         'TRG_ENROLLMENTS_SCORE',
         'TRG_COURSES_PROTECT',
         'TRG_ENROLLMENTS_AUDIT',
         'TRG_STUDENTS_STATUS_CASCADE',
         'TRG_ENROLLMENTS_CAPACITY',
         'TRG_ENROLLMENTS_MAINTENANCE',
         'TRG_SUPPORT_PKG',
         'REG_CONSTANTS_PKG',
         'REG_UTIL_PKG',
         'REGISTRAR_PKG',
         'REPORT_PKG'
       )
 order by object_type, object_name;

-- 4. re-run the three phase 0 baseline queries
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

select student_id,
       first_name,
       last_name,
       email
  from students
 where email <> lower(trim(email))
    or first_name <> initcap(trim(first_name))
    or last_name <> initcap(trim(last_name))
 order by student_id;


 