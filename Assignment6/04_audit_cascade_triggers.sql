-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 3: Audit, cascade and statement-level triggers
-- Author : Kwihangana Enock | ID: 20252SEN187
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ============================================================
-- README question 1 demo: the capacity check (R4) in a ROW-level
-- trigger. The demo trigger counts the Active enrollments of the
-- course, i.e. it queries ENROLLMENTS while ENROLLMENTS is being
-- changed. A single-row INSERT ... VALUES is allowed by Oracle,
-- but INSERT ... SELECT fails with ORA-04091 (mutating table).
-- The demo trigger is dropped right after the test.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_q1_demo
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_active PLS_INTEGER;
    v_max    courses.max_students%TYPE;
BEGIN
    SELECT COUNT(*)
    INTO   v_active
    FROM   enrollments                -- the table being changed
    WHERE  course_id = :NEW.course_id
    AND    status    = reg_constants_pkg.c_status_active;

    SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;

    IF v_active >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full);
    END IF;
END trg_enrollments_q1_demo;
/

BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, 1010, 103 FROM dual;
    DBMS_OUTPUT.PUT_LINE('Q1 demo: no error (unexpected)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Q1 demo: INSERT ... SELECT with the check in a row trigger');
        DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
        DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
/
ROLLBACK;

DROP TRIGGER trg_enrollments_q1_demo;

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : writes one ENROLLMENT_AUDIT row for every inserted,
--           updated or deleted enrollment, with the old and new
--           status, score and grade, the user and the time
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Note    : AFTER, so it records the final values (after the
--           BEFORE triggers have rounded the score and set the
--           grade). It writes to ENROLLMENT_AUDIT, not to
--           ENROLLMENTS, so there is no mutating-table problem.
-- Author  : Kwihangana Enock | ID: 20252SEN187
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

    -- :OLD is all NULL for an INSERT, :NEW is all NULL for a DELETE
    INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id,
                                  action, old_status, new_status,
                                  old_score, new_score, old_grade, new_grade)
    VALUES (enrollment_audit_seq.NEXTVAL,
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
-- Purpose : when a student stops being 'Active', all of the
--           student's Active enrollments become 'Dropped'
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Note    : the WHEN clause is plain SQL and cannot read package
--           constants, so 'Active' is written there; the body uses
--           reg_constants_pkg.c_status_active. The UPDATE below
--           fires the ENROLLMENTS triggers (audit, capacity,
--           maintenance) for the dropped rows.
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status != 'Active')
BEGIN
    UPDATE enrollments
    SET    status     = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status     = reg_constants_pkg.c_status_active;

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now '
                         || :NEW.status || ': ' || SQL%ROWCOUNT
                         || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : after the whole statement, checks that no course has
--           more Active enrollments than max_students; if one has,
--           the error undoes the complete statement
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Note    : statement level, so it may query ENROLLMENTS: the
--           table is no longer changing when it runs (README Q1).
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
              FROM   courses     c
              JOIN   enrollments e ON e.course_id = c.course_id
              WHERE  e.status = reg_constants_pkg.c_status_active
              GROUP  BY c.course_id, c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_count || ' of '
            || r.max_students || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : while maintenance mode is on, rejects every INSERT,
--           UPDATE and DELETE statement on ENROLLMENTS
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Why statement level: the rule is about the statement, not about
--   any particular row. A statement-level trigger runs once, before
--   a single row is touched, so the check is done once instead of
--   once per row, and it also stops statements that affect zero
--   rows. The row values are not needed for the decision.
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            CASE
                WHEN INSERTING THEN 'INSERT'
                WHEN UPDATING  THEN 'UPDATE'
                ELSE                'DELETE'
            END || ' on ENROLLMENTS rejected');
    END IF;
END trg_enrollments_maintenance;
/

-- ------------------------------------------------------------
-- Proof 1: all triggers (Phase 2 + Phase 3) ENABLED and VALID,
-- and the Q1 demo trigger is gone
-- ------------------------------------------------------------
COLUMN trigger_name      FORMAT A30
COLUMN table_name        FORMAT A12
COLUMN trigger_type      FORMAT A16
COLUMN triggering_event  FORMAT A24
SELECT t.trigger_name, t.table_name, t.trigger_type, t.triggering_event,
       t.status, o.status AS valid
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name
                      AND o.object_type = 'TRIGGER'
ORDER  BY t.table_name, t.trigger_name;

-- ------------------------------------------------------------
-- Proof 2: quick test of the four triggers, undone with ROLLBACK
-- (the complete test is the Go-Live test in Phase 5)
-- ------------------------------------------------------------
VARIABLE g_last_audit NUMBER
BEGIN
    SELECT NVL(MAX(audit_id), 0) INTO :g_last_audit FROM enrollment_audit;
END;
/

DECLARE
    v_id NUMBER;

    PROCEDURE expect (p_test IN VARCHAR2, p_code IN PLS_INTEGER) IS
        v_msg VARCHAR2(4000) := SQLERRM;
    BEGIN
        v_msg := SUBSTR(v_msg, 1, INSTR(v_msg || CHR(10), CHR(10)) - 1);
        IF SQLCODE = p_code THEN
            DBMS_OUTPUT.PUT_LINE(p_test || ' PASS: ' || v_msg);
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_test || ' FAIL: ' || v_msg);
        END IF;
    END expect;
BEGIN
    -- audit: one insert, one update, one delete
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_id;
    UPDATE enrollments SET score = 91.2 WHERE enrollment_id = v_id;
    DELETE FROM enrollments WHERE enrollment_id = v_id;
    DBMS_OUTPUT.PUT_LINE('A1 insert, update and delete of enrollment ' || v_id || ' done');

    -- cascade
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    -- capacity (statement level)
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('A3 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('A3 course full      ', trg_support_pkg.c_err_course_full);
    END;

    -- maintenance mode
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('A4 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('A4 maintenance mode ', trg_support_pkg.c_err_maintenance_mode);
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
EXCEPTION
    WHEN OTHERS THEN
        trg_support_pkg.set_maintenance_mode(FALSE);   -- never leave it on
        RAISE;
END;
/

-- the audit rows written by the test
COLUMN action     FORMAT A6
COLUMN old_status FORMAT A10
COLUMN new_status FORMAT A10
COLUMN old_grade  FORMAT A5
COLUMN new_grade  FORMAT A5
COLUMN changed_by FORMAT A10
SELECT audit_id, enrollment_id, student_id, course_id, action,
       old_status, new_status, old_score, new_score, old_grade, new_grade,
       changed_by
FROM   enrollment_audit
WHERE  audit_id > :g_last_audit
ORDER  BY audit_id;

ROLLBACK;

-- after ROLLBACK: no test rows left
SELECT COUNT(*) AS enrollments FROM enrollments;
SELECT COUNT(*) AS test_audit_rows FROM enrollment_audit WHERE audit_id > :g_last_audit;
