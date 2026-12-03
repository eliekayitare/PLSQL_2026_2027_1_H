-- ============================================================
-- FILE    : 04_audit_cascade_triggers.sql        (Phase 3)
-- Purpose : audit trail (R7), status cascade (R8) and the two
--           statement-level triggers: capacity (R4) and
--           maintenance mode (R10)
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : write one ENROLLMENT_AUDIT row per inserted, updated
--           or deleted enrollment with the old and new values
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
  AFTER INSERT OR UPDATE OR DELETE ON enrollments
  FOR EACH ROW
DECLARE
  v_action enrollment_audit.action%TYPE;
BEGIN
  v_action := CASE
                WHEN INSERTING THEN 'I'
                WHEN UPDATING  THEN 'U'
                ELSE                'D'
              END;

  -- on INSERT every :OLD value is NULL, on DELETE every :NEW value
  -- is NULL, so the same INSERT statement covers all three cases
  INSERT INTO enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES
    (enrollment_audit_seq.NEXTVAL,
     NVL(:NEW.enrollment_id, :OLD.enrollment_id),
     NVL(:NEW.student_id,    :OLD.student_id),
     NVL(:NEW.course_id,     :OLD.course_id),
     v_action,
     :OLD.status, :NEW.status,
     :OLD.score,  :NEW.score,
     :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS TRIGGER trg_enrollments_audit

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : when a student stops being Active, set all of his or
--           her Active enrollments to 'Dropped' and print how many
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW, with WHEN
-- Events  : UPDATE OF status
-- Rules   : R8
-- Note    : a WHEN clause may only contain SQL conditions, not
--           package references, so 'Active' has to be written as a
--           literal there; the body uses the constants. The UPDATE
--           below fires the ENROLLMENTS triggers (maintenance,
--           audit, capacity) for the dropped rows.
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
  AFTER UPDATE OF status ON students
  FOR EACH ROW
  WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
     SET status = trg_support_pkg.c_status_dropped
   WHERE student_id = :NEW.student_id
     AND status     = reg_constants_pkg.c_enrollment_active;

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                       || ': ' || SQL%ROWCOUNT || ' Active enrollment(s) set to '
                       || trg_support_pkg.c_status_dropped);
END trg_students_status_cascade;
/
SHOW ERRORS TRIGGER trg_students_status_cascade

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : after the whole statement, look for any course with
--           more Active enrollments than max_students; if found,
--           raise an error so the whole statement is undone
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Note    : this check reads ENROLLMENTS itself. A row-level
--           trigger may not do that (ORA-04091, mutating table);
--           a statement-level trigger runs when the statement is
--           complete, so the table is stable and can be queried.
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
  AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
              FROM enrollments e
              JOIN courses     c ON c.course_id = e.course_id
             WHERE e.status = reg_constants_pkg.c_enrollment_active
             GROUP BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.active_count || ' Active enrollments for '
      || r.max_students || ' seats');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS TRIGGER trg_enrollments_capacity

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : while maintenance mode is on, reject every INSERT,
--           UPDATE or DELETE on ENROLLMENTS
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Why statement level: the rule is about the statement, not about
--   any particular row. Checked once BEFORE the statement, it stops
--   the whole statement before a single row is touched or a single
--   row trigger runs, it costs one check instead of one per row,
--   and it also rejects a statement that would affect zero rows.
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
  BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
      'ENROLLMENTS is read-only until the Registrar switches it off');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS TRIGGER trg_enrollments_maintenance

COLUMN trigger_name FORMAT A30
COLUMN trigger_type FORMAT A16
SELECT trigger_name, table_name, trigger_type, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;
