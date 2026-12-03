-- ===========================================
-- TRIGGER : trg_enrollments_audit

CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  IF INSERTING THEN v_action := 'I';
  ELSIF UPDATING THEN v_action := 'U';
  ELSE v_action := 'D';
  END IF;

  INSERT INTO enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES
    (enrollment_audit_seq.NEXTVAL,
     COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
     COALESCE(:NEW.student_id,    :OLD.student_id),
     COALESCE(:NEW.course_id,     :OLD.course_id),
     v_action,
     :OLD.status, :NEW.status,       -- OLD is NULL on INSERT, NEW is NULL on DELETE
     :OLD.score,  :NEW.score,
     :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade

CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :OLD.student_id
  AND    status     = reg_constants_pkg.c_enrollment_active;
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) set to Dropped for student '
                       || :OLD.student_id);
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity

CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
                               AND e.status = reg_constants_pkg.c_enrollment_active
            GROUP  BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.active_count
                                || ' of ' || r.max_students || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance

-- Why statement-level: maintenance mode concerns the whole statement, not
-- individual rows. The check is done ONCE, before any row is touched, and it
-- also blocks statements that would affect zero rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'ENROLLMENTS cannot be changed right now');
  END IF;
END trg_enrollments_maintenance;
/
--README question 1 experiment
-- Temporary experiment: capacity check in a ROW trigger (WRONG on purpose)
CREATE OR REPLACE TRIGGER trg_exp_capacity
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM enrollments
  WHERE course_id = :NEW.course_id AND status = 'Active';
END;
/

-- Test with INSERT ... SELECT (several rows in one statement)
INSERT INTO enrollments (enrollment_id, student_id, course_id)
SELECT enrollment_seq.NEXTVAL, student_id, 115
FROM   students WHERE student_id IN (1021, 1022);

ROLLBACK;
DROP TRIGGER trg_exp_capacity;      -- remove the experiment

SET SERVEROUTPUT ON
DECLARE
  PROCEDURE try(p_label VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE(p_label || ': OK');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(p_label || ': ' || SQLERRM);
  END try;
BEGIN
  try('cascade',  'UPDATE students SET status = ''Suspended'' WHERE student_id = 1049');
  try('audit',    'UPDATE enrollments SET score = score WHERE enrollment_id = 1');
  try('cap 3',    'UPDATE courses SET max_students = 3 WHERE course_id = 115');
  try('full',     'INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollment_seq.NEXTVAL, 1020, 115)');
  trg_support_pkg.set_maintenance_mode(TRUE);
  try('maint',    'DELETE FROM enrollments WHERE enrollment_id = 75');
  trg_support_pkg.set_maintenance_mode(FALSE);
  FOR r IN (SELECT action, COUNT(*) AS c FROM enrollment_audit GROUP BY action ORDER BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('audit ' || r.action || ' = ' || r.c);
  END LOOP;
  ROLLBACK;
END;
/