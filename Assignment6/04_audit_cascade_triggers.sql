-- =====================================================================
-- 04_audit_cascade_triggers.sql   (Phase 3)
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  v_action := CASE WHEN INSERTING THEN 'I'
                   WHEN UPDATING  THEN 'U'
                   ELSE 'D' END;

  INSERT INTO enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES
    (enrollment_audit_seq.NEXTVAL,
     COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
     COALESCE(:NEW.student_id,    :OLD.student_id),
     COALESCE(:NEW.course_id,     :OLD.course_id),
     v_action,
     :OLD.status, :NEW.status,     -- :OLD is NULL on INSERT, :NEW is NULL on DELETE
     :OLD.score,  :NEW.score,
     :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS TRIGGER trg_enrollments_audit

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Note: the UPDATE below fires the ENROLLMENTS triggers (audit, capacity,
-- maintenance) as well.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status = 'Active';

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                       || ': ' || SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS TRIGGER trg_students_status_cascade

-- ---------------------------------------------------------------------
-- README QUESTION 1 EXPERIMENT: capacity check in a ROW-level trigger.
-- A temporary trigger is used so the real objects stay untouched.
-- Take a screenshot of the output (expect ORA-04091).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enr_capacity_row_try
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_active PLS_INTEGER;
  v_max    courses.max_students%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_active              -- reads the mutating table
  FROM   enrollments
  WHERE  course_id = :NEW.course_id AND status = 'Active';
  SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;
  IF v_active + 1 > v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'try');
  END IF;
END;
/

BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  SELECT NVL(MAX(enrollment_id), 0) + 1, 1010, 103 FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('EXPERIMENT: no error (unexpected)');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('EXPERIMENT RESULT: ' || SQLERRM);
END;
/
ROLLBACK;
DROP TRIGGER trg_enr_capacity_row_try;

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Statement level: by the time it fires, the table is no longer mutating,
-- so it may query ENROLLMENTS. Raising an error undoes the whole statement.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_cnt
            FROM   enrollments e
            JOIN   courses c ON c.course_id = e.course_id
            WHERE  e.status = 'Active'
            GROUP  BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students)
  LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
        r.course_code || ' has ' || r.active_cnt || ' of ' || r.max_students
        || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS TRIGGER trg_enrollments_capacity

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Why statement level: maintenance mode is a property of the whole
-- statement, not of any row. The check needs no :NEW/:OLD values, runs
-- once instead of once per row, and also fires when the statement touches
-- zero rows, so nothing slips through.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS TRIGGER trg_enrollments_maintenance
