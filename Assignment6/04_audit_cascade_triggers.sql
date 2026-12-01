-- ============================================================
-- Script 04 - Phase 3: Audit, cascade and statement-level triggers
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: scripts 01 to 03 (ENROLLMENT_AUDIT, trg_support_pkg, and the
--        Phase 2 triggers) and the Assignment 5 packages
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 3.1: What the task asks: write one row into ENROLLMENT_AUDIT for
-- every inserted, updated or deleted enrollment, with action 'I', 'U' or
-- 'D' (set with the predicates) and the :OLD and :NEW values of status,
-- score and grade.
-- My approach: AFTER ROW, so the audit row is written only for a row
-- that really passed all the BEFORE checks. For an INSERT the :OLD values
-- are NULL and for a DELETE the :NEW values are NULL, so I copy both sets
-- as they are. The IDs use NVL(:NEW, :OLD) so they also work for a
-- DELETE. The user and the time come from the column defaults.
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
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 3.2: What the task asks: use a WHEN clause so that the body only
-- runs when a student changes from 'Active' to any other status; the body
-- sets that student's Active enrollments to 'Dropped' and prints how many
-- were changed with SQL%ROWCOUNT.
-- My approach: the WHEN clause is checked before the body runs, so the
-- trigger costs nothing for other updates. In a WHEN clause OLD and NEW
-- are written without the colon, and only plain SQL expressions are
-- allowed, so the value 'Active' is typed there (a package constant
-- cannot be used in a WHEN clause). The UPDATE on ENROLLMENTS fires the
-- enrollment triggers too (audit, capacity, maintenance), which is wanted:
-- every dropped enrollment is audited. None of them reads STUDENTS, so
-- there is no mutating-table problem.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
  v_changed NUMBER;
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status     = reg_constants_pkg.c_enrollment_active;

  v_changed := SQL%ROWCOUNT;

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is no longer Active: '
                       || v_changed || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 3.3: What the task asks: after the INSERT or UPDATE statement has
-- finished, run one query (GROUP BY and HAVING) that looks for any course
-- with more Active enrollments than max_students; if one is found, call
-- raise_error with c_err_course_full naming the course; the whole
-- statement is then undone.
-- My approach: a statement-level trigger runs once, after ALL the rows of
-- the statement are in place, and it is allowed to query ENROLLMENTS. A
-- row-level trigger is not (ORA-04091), see the experiment below. The
-- query returns the courses over their limit; the first one found is
-- reported and the error cancels the whole statement.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code,
                   c.max_students,
                   COUNT(*) AS taken
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
                                AND e.status    = reg_constants_pkg.c_enrollment_active
            GROUP BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students
            ORDER BY c.course_code) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.taken
                                || ' of ' || r.max_students || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 3.4: What the task asks: before any INSERT, UPDATE or DELETE
-- statement on ENROLLMENTS, check is_maintenance_mode and reject the
-- statement with -20108 if it is TRUE; explain in a comment why a
-- statement-level trigger is the right level.
-- My approach: maintenance mode is a decision about the whole statement,
-- not about any single row. A statement-level trigger runs exactly once,
-- before any row is touched, so a blocked statement does no work at all
-- and the check is not repeated for each of the thousands of rows a
-- statement can affect. A row-level trigger would run once per row, and
-- would not run at all when no row matches, which is the wrong behaviour
-- for a switch that must close the whole table.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

-- ============================================================
-- Status of the four triggers of this phase
-- ============================================================
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
ORDER BY table_name, trigger_name;

-- ============================================================
-- README QUESTION 1 - the experiment
-- First I try to put the capacity check of R4 inside a ROW-level BEFORE
-- INSERT trigger and test it with an INSERT ... SELECT that inserts two
-- rows. The experimental trigger reads ENROLLMENTS, the table that the
-- statement is changing, so Oracle raises ORA-04091 (mutating table).
-- The trigger is dropped right after the test.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_exp_capacity_row
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_taken NUMBER;
  v_max   NUMBER;
BEGIN
  SELECT COUNT(*)
  INTO   v_taken
  FROM   enrollments
  WHERE  course_id = :NEW.course_id
  AND    status    = 'Active';

  SELECT max_students
  INTO   v_max
  FROM   courses
  WHERE  course_id = :NEW.course_id;

  IF v_taken + 1 > v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'experiment: course ' || :NEW.course_id);
  END IF;
END trg_exp_capacity_row;
/
SHOW ERRORS

BEGIN
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, student_id, 103
    FROM   students
    WHERE  student_id IN (1020, 1021);
    DBMS_OUTPUT.PUT_LINE('Experiment: no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Experiment: SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('Experiment: ' || SQLERRM);
  END;
  ROLLBACK;
END;
/

DROP TRIGGER trg_exp_capacity_row;

-- ============================================================
-- The same two-row INSERT ... SELECT with the real statement-level
-- trigger: course 103 is first filled to its limit (max_students is set
-- to its current number of Active enrollments, which R9 allows), then two
-- more students are inserted at once. trg_enrollments_capacity runs after
-- the statement, sees the course over its limit and cancels the whole
-- statement. Everything is rolled back at the end.
-- ============================================================
DECLARE
  v_taken NUMBER;
BEGIN
  SELECT COUNT(*)
  INTO   v_taken
  FROM   enrollments
  WHERE  course_id = 103
  AND    status    = 'Active';

  UPDATE courses SET max_students = v_taken WHERE course_id = 103;
  DBMS_OUTPUT.PUT_LINE('Course 103: capacity set to ' || v_taken
                       || ' (its current Active enrollments)');

  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, student_id, 103
    FROM   students
    WHERE  student_id IN (1020, 1021);
    DBMS_OUTPUT.PUT_LINE('Statement-level check: no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Statement-level check: SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('Statement-level check: ' || SQLERRM);
  END;

  SELECT COUNT(*)
  INTO   v_taken
  FROM   enrollments
  WHERE  course_id = 103
  AND    student_id IN (1020, 1021);
  DBMS_OUTPUT.PUT_LINE('Rows of 1020 and 1021 in course 103 after the failed statement: '
                       || v_taken);
  ROLLBACK;
END;
/

-- The experimental trigger must be gone and the real ones still there
SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY trigger_name;