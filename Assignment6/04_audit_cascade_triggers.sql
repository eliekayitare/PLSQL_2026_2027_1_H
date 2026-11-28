-- =====================================================================
-- file: 04_audit_cascade_triggers.sql
-- purpose: phase 3 - audit, cascade, and statement-level triggers (r4, r7, r8, r10)
-- author: mugisha adore christian | id: 28859
-- =====================================================================

-- Table   : ENROLLMENTS
-- Timing : AFTER | Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules   : R7
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
  v_action char(1);
begin
  if inserting then
    v_action := 'I';
    insert into enrollment_audit (
      audit_id, enrollment_id, student_id, course_id, action,
      old_status, new_status, old_score, new_score, old_grade, new_grade,
      changed_by, changed_at
    ) values (
      enrollment_audit_seq.nextval, :new.enrollment_id, :new.student_id, :new.course_id, v_action,
      null, :new.status, null, :new.score, null, :new.grade,
      user, systimestamp
    );
  elsif updating then
    v_action := 'U';
    insert into enrollment_audit (
      audit_id, enrollment_id, student_id, course_id, action,
      old_status, new_status, old_score, new_score, old_grade, new_grade,
      changed_by, changed_at
    ) values (
      enrollment_audit_seq.nextval, :new.enrollment_id, :new.student_id, :new.course_id, v_action,
      :old.status, :new.status, :old.score, :new.score, :old.grade, :new.grade,
      user, systimestamp
    );
  elsif deleting then
    v_action := 'D';
    insert into enrollment_audit (
      audit_id, enrollment_id, student_id, course_id, action,
      old_status, new_status, old_score, new_score, old_grade, new_grade,
      changed_by, changed_at
    ) values (
      enrollment_audit_seq.nextval, :old.enrollment_id, :old.student_id, :old.course_id, v_action,
      :old.status, null, :old.score, null, :old.grade, null,
      user, systimestamp
    );
  end if;
end;
/


-- Table   : STUDENTS
-- Timing : AFTER | Level: ROW
-- Events : UPDATE OF status
-- Rules   : R8
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
  update enrollments
     set status = 'Dropped'
   where student_id = :new.student_id
     and status = reg_constants_pkg.c_status_active;

  dbms_output.put_line(
    'Student ' || :new.student_id || ' status changed to ' || :new.status ||
    ': ' || sql%rowcount || ' active enrollment(s) set to Dropped.'
  );
end;
/


-- Table   : ENROLLMENTS
-- Timing : AFTER | Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules   : R4
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
  v_course_code courses.course_code%type;
  v_active_cnt  number;
  v_max_seats   courses.max_students%type;
begin
  select course_code, active_cnt, max_students
    into v_course_code, v_active_cnt, v_max_seats
    from (
      select c.course_code,
             count(e.enrollment_id) as active_cnt,
             c.max_students
        from courses c
        join enrollments e
          on e.course_id = c.course_id
         and e.status = reg_constants_pkg.c_status_active
       group by c.course_id, c.course_code, c.max_students
      having count(e.enrollment_id) > c.max_students
    )
   where rownum = 1;

  trg_support_pkg.raise_error(
    trg_support_pkg.c_err_course_full,
    v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_seats || ' seats taken'
  );
exception
  when no_data_found then
    null;
end;
/


-- Table   : ENROLLMENTS
-- Timing : BEFORE | Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules   : R10
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
  if trg_support_pkg.is_maintenance_mode then
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_maintenance_mode,
      'DML on ENROLLMENTS is blocked during maintenance mode'
    );
  end if;
end;
/


