-- =====================================================================
-- Assignment 6 | Phase 3 : Audit, cascade and statement-level triggers
-- Author : [kibibi consolee] | ID: [20251SEN208]
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Purpose : block every change while maintenance mode is ON
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
-- Why statement level: maintenance mode is one global switch. It does
-- not depend on the content of any row, so checking it once per
-- statement is enough and is cheaper than checking it for every row.
-- It also fires for a statement that touches zero rows, and it stops the
-- statement before any row is touched at all.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Purpose : write one ENROLLMENT_AUDIT row per changed enrollment
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  IF INSERTING THEN
    v_action := 'I';
  ELSIF UPDATING THEN
    v_action := 'U';
  ELSE
    v_action := 'D';
  END IF;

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
  -- changed_by and changed_at come from the column defaults
END trg_enrollments_audit;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Purpose : when a student leaves 'Active', drop his/her Active enrollments
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- These updates fire the ENROLLMENTS triggers too (maintenance, audit,
-- capacity), which is intended: every dropped enrollment gets audited.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status     = 'Active';

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' || SQL%ROWCOUNT ||
                       ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Purpose : no course may have more Active enrollments than max_students
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Statement level, because this rule needs to count other rows of
-- ENROLLMENTS. A row-level trigger cannot read its own table (ORA-04091).
-- After the statement has finished the table is no longer mutating.
-- Raising the error undoes the whole statement.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_cnt
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
            WHERE  e.status = 'Active'
            GROUP BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students
            ORDER BY c.course_code)
  LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.active_cnt || ' of ' ||
                                r.max_students || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ---------------------------------------------------------------------
-- README QUESTION 1 EXPERIMENT (kept commented so the script runs clean)
-- 1. Temporarily add this to trg_enrollments_before_insert, after the
--    student/course lookups:
--
--      DECLARE v_n PLS_INTEGER; v_max courses.max_students%TYPE; BEGIN
--        SELECT COUNT(*) INTO v_n FROM enrollments
--         WHERE course_id = :NEW.course_id AND status = 'Active';
--        SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;
--        IF v_n >= v_max THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full); END IF;
--      END;
--
-- 2. Run a multi-row insert and take a screenshot of the error:
--
--      INSERT INTO enrollments (enrollment_id, student_id, course_id)
--      SELECT 900 + ROWNUM, student_id, 103 FROM students WHERE student_id IN (1010, 1011);
--      ROLLBACK;
--
-- 3. Put the trigger back to the version in 03_validation_triggers.sql.
-- ---------------------------------------------------------------------