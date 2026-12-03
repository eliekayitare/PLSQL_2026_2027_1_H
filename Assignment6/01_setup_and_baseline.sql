-- ============================================================
-- FILE    : 01_setup_and_baseline.sql            (Phase 0)
-- Purpose : 0.1 create ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
--               (only when missing, so the script can be re-run)
--           0.2 three plain SQL queries that measure how clean the
--               data is BEFORE any trigger exists. Script 07 runs
--               them again at the end of the project.
-- Schema  : LECTURER @ XEPDB1
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET FEEDBACK ON

PROMPT
PROMPT ===== 0.1 ENROLLMENT_AUDIT table and sequence =====
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
    FROM user_tables
   WHERE table_name = 'ENROLLMENT_AUDIT';

  IF v_count = 0 THEN
    -- old_/new_ columns use the same data types as ENROLLMENTS
    EXECUTE IMMEDIATE q'[
      CREATE TABLE enrollment_audit (
        audit_id      NUMBER        CONSTRAINT enrollment_audit_pk PRIMARY KEY,
        enrollment_id NUMBER,
        student_id    NUMBER,
        course_id     NUMBER,
        action        CHAR(1)       NOT NULL
                      CONSTRAINT enrollment_audit_action_ck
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
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists - kept.');
  END IF;

  SELECT COUNT(*) INTO v_count
    FROM user_sequences
   WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists - kept.');
  END IF;
END;
/

DESC enrollment_audit

PROMPT
PROMPT ===== 0.2 (a) Grade mismatches: stored grade <> grade from the score (R5) =====
COLUMN student_name  FORMAT A20
COLUMN course_code   FORMAT A8
COLUMN stored_grade  FORMAT A6
COLUMN correct_grade FORMAT A7
SELECT e.enrollment_id,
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
  FROM enrollments e
  JOIN students    s ON s.student_id = e.student_id
  JOIN courses     c ON c.course_id  = e.course_id
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, '-') <> CASE
                              WHEN e.score >= 90 THEN 'A'
                              WHEN e.score >= 80 THEN 'B'
                              WHEN e.score >= 70 THEN 'C'
                              WHEN e.score >= 60 THEN 'D'
                              ELSE 'F'
                            END
 ORDER BY e.enrollment_id;

PROMPT
PROMPT ===== 0.2 (b) Capacity check: courses with more Active enrollments than seats =====
SELECT c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
  FROM courses c
  JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status    = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
 ORDER BY c.course_code;

PROMPT
PROMPT ===== 0.2 (c) Formatting check: e-mail not lower case, or name not proper case =====
COLUMN first_name FORMAT A15
COLUMN last_name  FORMAT A15
COLUMN email      FORMAT A28
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email      <> LOWER(email)
    OR first_name <> INITCAP(TRIM(first_name))
    OR last_name  <> INITCAP(TRIM(last_name))
 ORDER BY student_id;
