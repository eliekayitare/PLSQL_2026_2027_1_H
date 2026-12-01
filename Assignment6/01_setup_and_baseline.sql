-- ============================================================
-- Script 01 - Phase 0: Setup and SQL baseline
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
SET SERVEROUTPUT ON

-- ============================================================
-- TASK 0.1: The audit table and its sequence
-- What the task asks: create ENROLLMENT_AUDIT (audit_id primary key,
-- enrollment_id, student_id, course_id, action 'I'/'U'/'D', old and new
-- status, score and grade with the same datatypes as ENROLLMENTS,
-- changed_by default USER, changed_at default SYSTIMESTAMP) and the
-- sequence ENROLLMENT_AUDIT_SEQ.
-- My approach: the table is created only if it does not exist yet, so
-- the script can be run again without errors (DDL goes through
-- EXECUTE IMMEDIATE). I copied the datatypes of ENROLLMENTS exactly
-- (NUMBER(5,2) for score, VARCHAR2(2) for grade, VARCHAR2(20) for
-- status). There is no foreign key to ENROLLMENTS on purpose: when an
-- enrollment is deleted, its audit rows must stay.
-- ============================================================
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM   user_tables
  WHERE  table_name = 'ENROLLMENT_AUDIT';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE enrollment_audit (
        audit_id      NUMBER PRIMARY KEY,
        enrollment_id NUMBER,
        student_id    NUMBER,
        course_id     NUMBER,
        action        CHAR(1) NOT NULL,
        old_status    VARCHAR2(20),
        new_status    VARCHAR2(20),
        old_score     NUMBER(5,2),
        new_score     NUMBER(5,2),
        old_grade     VARCHAR2(2),
        new_grade     VARCHAR2(2),
        changed_by    VARCHAR2(30) DEFAULT USER,
        changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
        CONSTRAINT chk_enrollment_audit_action
          CHECK (action IN ('I', 'U', 'D'))
      )]';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT did not exist: table created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists: kept as it is.');
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM   user_sequences
  WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ did not exist: sequence created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists: kept as it is.');
  END IF;
END;
/

-- Starting point: the data must be the original data and no trigger
-- of this project may exist yet.
SELECT (SELECT COUNT(*) FROM students)    AS students_now,
       (SELECT COUNT(*) FROM courses)     AS courses_now,
       (SELECT COUNT(*) FROM enrollments) AS enrollments_now,
       (SELECT COUNT(*) FROM user_triggers) AS triggers_now
FROM   dual;

-- ============================================================
-- TASK 0.2 (a): Grade mismatches
-- What the task asks: every graded enrollment whose stored grade is not
-- the grade rule R5 gives for its score; show enrollment_id, student
-- name, course code, score, stored grade and correct grade (calculated
-- with a CASE expression).
-- My approach: the CASE is written once in an inline view, so the same
-- expression is used for the column and for the comparison. NVL makes a
-- missing stored grade count as a mismatch.
-- ============================================================
SELECT enrollment_id, student_name, course_code, score,
       stored_grade, correct_grade
FROM  (SELECT e.enrollment_id,
              s.first_name || ' ' || s.last_name AS student_name,
              c.course_code,
              e.score,
              e.grade AS stored_grade,
              CASE WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   ELSE 'F'
              END AS correct_grade
       FROM   enrollments e
       JOIN   students s ON s.student_id = e.student_id
       JOIN   courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL)
WHERE  NVL(stored_grade, '?') <> correct_grade
ORDER BY enrollment_id;

-- ============================================================
-- TASK 0.2 (b): Capacity check
-- What the task asks: every course whose number of Active enrollments is
-- greater than max_students (GROUP BY and HAVING). An empty result is a
-- valid answer.
-- My approach: join the Active enrollments to their course, group per
-- course, and keep only the groups where the count is above the limit.
-- ============================================================
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
                    AND e.status    = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- ============================================================
-- TASK 0.2 (c): Formatting check
-- What the task asks: every student whose e-mail is not in lower case or
-- whose first or last name is not in proper case.
-- My approach: compare each value with LOWER or INITCAP of itself; any
-- difference means the value is not stored in the right format.
-- ============================================================
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;