-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : One ENROLLMENT_AUDIT row per inserted/updated/deleted enrollment.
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
ELSIF DELETING THEN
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
END trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : When a student leaves 'Active', drop all of his/her Active enrollments.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status     = 'Active';

DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status || ': '
                       || SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : After the statement, no course may have more Active enrollments than
-- max_students. A statement-level trigger may query ENROLLMENTS (no
-- ORA-04091); raising the error undoes the whole statement.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
FOR r IN (SELECT c.course_code,
c.max_students,
COUNT(*) AS taken
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
            WHERE  e.status = 'Active'
            GROUP  BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students
            ORDER  BY c.course_code)
LOOP
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
r.course_code || ' has ' || r.taken || ' of ' ||
r.max_students || ' seats taken');
END LOOP;
END trg_enrollments_capacity;
/

-- Q1 for readme
CREATE OR REPLACE TRIGGER trg_q1_experiment
BEFORE INSERT ON enrollments FOR EACH ROW
DECLARE
  v_taken NUMBER; v_max NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_taken FROM enrollments
  WHERE  course_id = :NEW.course_id AND status = 'Active';
  SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;
  IF v_taken >= v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'experiment');
  END IF;
END;
/

INSERT INTO enrollments (enrollment_id, student_id, course_id)
SELECT enrollment_seq.NEXTVAL, student_id, 115
FROM   students WHERE student_id BETWEEN 1020 AND 1022;

ROLLBACK;
DROP TRIGGER trg_q1_experiment;

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : While maintenance mode is on, no DML on ENROLLMENTS.
-- Why statement level: the rule concerns the whole operation, not any row's data.
--   It runs once, before any row is touched (no wasted work, no partial changes),
--   and it also blocks statements that would affect zero rows. A row-level
--   trigger would repeat the same check for every row.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
IF trg_support_pkg.is_maintenance_mode THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'no INSERT, UPDATE or DELETE on ENROLLMENTS is allowed');
END IF;
END trg_enrollments_maintenance;
/
