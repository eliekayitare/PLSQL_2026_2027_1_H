-- ===========================================
-- FILE   : 04_audit_cascade_triggers.sql  (Phase 3)
-- Author : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================

--1
-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
create or replace trigger trg_enrollments_audit
after insert or update or delete
on enrollments
for each row
declare
  v_action char(1);
begin
  if inserting then
    v_action := 'I';
  elsif updating then
    v_action := 'U';
  elsif deleting then
    v_action := 'D';
  end if;

  insert into enrollment_audit (
    audit_id,
    enrollment_id,
    student_id,
    course_id,
    action,
    old_status,
    new_status,
    old_score,
    new_score,
    old_grade,
    new_grade,
    changed_by,
    changed_at
  ) values (
    enrollment_audit_seq.nextval,
    coalesce(:new.enrollment_id, :old.enrollment_id),
    coalesce(:new.student_id, :old.student_id),
    coalesce(:new.course_id, :old.course_id),
    v_action,
    :old.status,
    :new.status,
    :old.score,
    :new.score,
    :old.grade,
    :new.grade,
    user,
    systimestamp
  );
end;
/

--2
-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status
ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND (NEW.status IS NULL OR NEW.status != 'Active'))
BEGIN
  UPDATE enrollments
     SET status = 'Dropped'
   WHERE student_id = :OLD.student_id
     AND status = 'Active';

  DBMS_OUTPUT.PUT_LINE('Dropped ' || SQL%ROWCOUNT || ' active enrollment(s) for student ' || :OLD.student_id);
END;
/

--3
-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
-- Why statement-level: it must query ENROLLMENTS (count Active per course);
-- a row-level trigger doing that would raise ORA-04091 (mutating table).
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status
ON enrollments
DECLARE
  v_course_code courses.course_code%TYPE;
  v_active_cnt  NUMBER;
  v_max_stud    courses.max_students%TYPE;
BEGIN
  SELECT c.course_code,
         COUNT(*),
         c.max_students
    INTO v_course_code,
         v_active_cnt,
         v_max_stud
    FROM enrollments e
    JOIN courses c
      ON c.course_id = e.course_id
   WHERE e.status = 'Active'
   GROUP BY c.course_id, c.course_code, c.max_students
  HAVING COUNT(*) > NVL(c.max_students, 0)
     AND ROWNUM = 1;

  trg_support_pkg.raise_error(
    trg_support_pkg.c_err_course_full,
    'Course ' || v_course_code || ' exceeded capacity (' || v_active_cnt || '/' || NVL(TO_CHAR(v_max_stud), '0') || ').'
  );
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL; -- No course exceeded max_students
END;
/

--4
-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
-- Why statement-level: maintenance mode is one flag for the whole statement,
-- so it is checked once and the statement is rejected before any row is touched.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE
ON enrollments
BEGIN
 
  IF trg_support_pkg.is_maintenance_mode THEN
    RAISE_APPLICATION_ERROR(
      -20108,
      'Enrollments are read-only while the Registrar is in maintenance mode.'
    );
  END IF;
END;
/

