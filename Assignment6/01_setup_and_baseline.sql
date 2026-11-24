-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 0: Setup and SQL Baseline
-- Author : Kwihangana Enock | ID: 20252SEN187
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN student_name  FORMAT A22
COLUMN course_code   FORMAT A10
COLUMN stored_grade  FORMAT A6
COLUMN correct_grade FORMAT A7
COLUMN first_name    FORMAT A15
COLUMN last_name     FORMAT A15
COLUMN email         FORMAT A32

-- ------------------------------------------------------------
-- 0.1 ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
-- Created only when missing, so the script can be run again.
-- Status, score and grade columns use the same data types as
-- ENROLLMENTS (VARCHAR2(20), NUMBER(5,2), VARCHAR2(2)).
-- ------------------------------------------------------------
DECLARE
    v_count PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM   user_tables
    WHERE  table_name = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE enrollment_audit (
                audit_id      NUMBER        CONSTRAINT enrollment_audit_pk PRIMARY KEY,
                enrollment_id NUMBER,
                student_id    NUMBER,
                course_id     NUMBER,
                action        CHAR(1)       NOT NULL
                              CONSTRAINT enrollment_audit_action_chk
                              CHECK (action IN ('I', 'U', 'D')),
                old_status    VARCHAR2(20),
                new_status    VARCHAR2(20),
                old_score     NUMBER(5,2),
                new_score     NUMBER(5,2),
                old_grade     VARCHAR2(2),
                new_grade     VARCHAR2(2),
                changed_by    VARCHAR2(30)  DEFAULT USER,
                changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP
            )]';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists - kept');
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM   user_sequences
    WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists - kept');
    END IF;
END;
/

-- Structure check
SELECT column_name, data_type, data_length, data_precision, data_scale, nullable
FROM   user_tab_columns
WHERE  table_name = 'ENROLLMENT_AUDIT'
ORDER  BY column_id;

-- ------------------------------------------------------------
-- 0.2 (a) Grade mismatches (R5)
-- Graded enrollments whose stored grade differs from the grade
-- the score gives. The correct grade is calculated with CASE.
-- ------------------------------------------------------------
SELECT enrollment_id, student_name, course_code, score,
       stored_grade, correct_grade
FROM  (SELECT e.enrollment_id,
              s.first_name || ' ' || s.last_name AS student_name,
              c.course_code,
              e.score,
              e.grade                            AS stored_grade,
              CASE
                  WHEN e.score >= 90 THEN 'A'
                  WHEN e.score >= 80 THEN 'B'
                  WHEN e.score >= 70 THEN 'C'
                  WHEN e.score >= 60 THEN 'D'
                  ELSE 'F'
              END                                AS correct_grade
       FROM   enrollments e
       JOIN   students    s ON s.student_id = e.student_id
       JOIN   courses     c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL)
WHERE  stored_grade IS NULL
OR     stored_grade != correct_grade
ORDER  BY enrollment_id;

-- ------------------------------------------------------------
-- 0.2 (b) Capacity check (R4)
-- Courses with more Active enrollments than max_students.
-- No rows = no course is over capacity.
-- ------------------------------------------------------------
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses     c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- ------------------------------------------------------------
-- 0.2 (c) Formatting check (R1)
-- E-mail not in lower case, or a name not in proper case.
-- ------------------------------------------------------------
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      != LOWER(email)
OR     first_name != INITCAP(first_name)
OR     last_name  != INITCAP(last_name)
ORDER  BY student_id;
