-- ===========================================
-- FILE   : 07_trigger_management.sql  (Phase 5.2)
-- Purpose: list triggers, disable/enable audit trigger test, validity check, baseline re-run
-- Author : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================

set serveroutput on
set linesize 200

-- ---------------------------------------------------------------------
-- 1. all triggers with their table, type, event and status
-- ---------------------------------------------------------------------
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
order by table_name, trigger_name;

-- ---------------------------------------------------------------------
-- 2. disable the audit trigger, prove that no audit row is written,
-- roll back, and enable it again
-- ---------------------------------------------------------------------
alter trigger trg_enrollments_audit disable;

declare
v_max_audit number;
v_count number;
begin
select nvl(max(audit_id), 0) into v_max_audit from enrollment_audit;

update enrollments set score = score where enrollment_id = 1;
dbms_output.put_line(sql%rowcount || ' enrollment updated while the audit trigger is disabled');

select count(*) into v_count from enrollment_audit where audit_id > v_max_audit;
dbms_output.put_line('new audit rows: ' || v_count || ' (expected 0)');

rollback;
dbms_output.put_line('rollback done');
end;
/

alter trigger trg_enrollments_audit enable;

-- ---------------------------------------------------------------------
-- 3. every trigger and the package are valid and enabled
-- ---------------------------------------------------------------------
select t.trigger_name, o.status as compile_status, t.status as enabled_status
from user_triggers t
join user_objects o on o.object_name = t.trigger_name and o.object_type = 'TRIGGER'
order by t.trigger_name;

select object_name, object_type, status
from user_objects
where object_name in ('TRG_SUPPORT_PKG', 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
'REGISTRAR_PKG', 'REPORT_PKG')
order by object_name, object_type;

-- ---------------------------------------------------------------------
-- 4. the three phase 0 baseline queries again
-- ---------------------------------------------------------------------

-- 4a. grade mismatches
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
join courses c on c.course_id = e.course_id
where e.score is not null
and nvl(e.grade, '-') <> case
when e.score >= 90 then 'A'
when e.score >= 80 then 'B'
when e.score >= 70 then 'C'
when e.score >= 60 then 'D'
else 'F'
end
order by e.enrollment_id;

-- 4b. capacity check
select c.course_id, c.course_code, c.max_students,
count(*) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

-- 4c. formatting check
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;