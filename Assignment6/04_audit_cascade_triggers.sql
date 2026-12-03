-- =====================================================================
-- FILE    : 04_audit_cascade_triggers.sql        (Phase 3)
-- Purpose : README question 1 experiment, then the audit, cascade and
--           statement-level triggers
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- #####################################################################
-- README QUESTION 1 - EXPERIMENT
-- Put the R4 capacity check inside the ROW-level trigger
-- trg_enrollments_before_insert and test it with INSERT ... SELECT.
-- Expected: ORA-04091 table LECTURER.ENROLLMENTS is mutating,
--           trigger/function may not see it.
-- The correct trigger is re-created right after the experiment.
-- #####################################################################
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_max    courses.max_students%TYPE;
    v_active PLS_INTEGER;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enrollment_active;
    END IF;

    SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = :NEW.student_id;
    SELECT course_code, max_students INTO v_code, v_max FROM courses WHERE course_id = :NEW.course_id;

    -- EXPERIMENT: R4 in a row-level trigger -> reads its own table
    SELECT COUNT(*) INTO v_active
      FROM enrollments
     WHERE course_id = :NEW.course_id
       AND status    = reg_constants_pkg.c_enrollment_active;

    IF v_active >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, v_code);
    END IF;
END trg_enrollments_before_insert;
/

PROMPT ===== Q1 experiment: INSERT ... SELECT with the capacity check in a row trigger =====
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, s.student_id, c.course_id
      FROM students s
      JOIN courses  c ON c.course_code = 'CS301'
     WHERE s.student_id IN (1020, 1021);
    DBMS_OUTPUT.PUT_LINE('No error - ' || SQL%ROWCOUNT || ' rows inserted (unexpected)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error caught: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' (ORA-04091 = mutating table)');
END;
/
ROLLBACK;

-- Re-create the correct version (same code as in 03_validation_triggers.sql)
-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
BEGIN
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enrollment_active;
    END IF;

    BEGIN
        SELECT status, gpa INTO v_status, v_gpa
          FROM students WHERE student_id = :NEW.student_id;
        SELECT course_code INTO v_code
          FROM courses WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;
    END;

    IF v_status <> reg_constants_pkg.c_student_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    IF trg_support_pkg.is_restricted_course(v_code)
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_restricted THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'none')
            || ', ' || v_code || ' needs ' || reg_constants_pkg.c_min_gpa_restricted);
    END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Purpose : one ENROLLMENT_AUDIT row per changed enrollment with the
--           old and new status, score and grade (old = NULL on INSERT,
--           new = NULL on DELETE); writes to another table, so no
--           mutating-table problem
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action enrollment_audit.action%TYPE;
BEGIN
    IF INSERTING THEN
        v_action := trg_support_pkg.c_audit_insert;
    ELSIF UPDATING THEN
        v_action := trg_support_pkg.c_audit_update;
    ELSE
        v_action := trg_support_pkg.c_audit_delete;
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
-- Purpose : when a student stops being 'Active', all of his or her
--           Active enrollments become 'Dropped'. The UPDATE below fires
--           the ENROLLMENTS triggers (maintenance, audit, capacity).
--           Note: a WHEN clause is plain SQL and cannot read package
--           constants, so 'Active' is written here once.
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND (NEW.status IS NULL OR NEW.status <> 'Active'))
BEGIN
    UPDATE enrollments
       SET status = trg_support_pkg.c_enrollment_dropped
     WHERE student_id = :NEW.student_id
       AND status     = reg_constants_pkg.c_enrollment_active;

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                         || ': ' || SQL%ROWCOUNT || ' enrollment(s) set to '
                         || trg_support_pkg.c_enrollment_dropped);
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Purpose : after the whole statement, look for any course with more
--           Active enrollments than max_students; if found, raise
--           -20103 and the whole statement is undone. A statement
--           trigger may read ENROLLMENTS (no ORA-04091), and it works
--           for INSERT ... SELECT of many rows.
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
                FROM enrollments e
                JOIN courses c ON c.course_id = e.course_id
               WHERE e.status = reg_constants_pkg.c_enrollment_active
               GROUP BY c.course_id, c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_count || ' Active enrollments for '
            || r.max_students || ' seats');
    END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Purpose : reject any change while maintenance mode is on (-20108)
-- Why statement level: the rule is about the statement, not about any
--   row. It must be checked once, before any row is touched, and it
--   must also stop a statement that affects 0 rows. A row trigger
--   would run the same check once per row (75 times for a full-table
--   UPDATE) and would not fire at all when no row matches.
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            CASE WHEN INSERTING THEN 'INSERT'
                 WHEN UPDATING  THEN 'UPDATE'
                 ELSE 'DELETE' END
            || ' on ENROLLMENTS is not allowed');
    END IF;
END trg_enrollments_maintenance;
/

-- Verify
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;

SELECT object_name, status FROM user_objects
 WHERE object_type = 'TRIGGER' ORDER BY object_name;
