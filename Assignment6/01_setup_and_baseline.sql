-- =====================================================================
-- 01_setup_and_baseline.sql   (Phase 0)
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data - Triggers
-- Author : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- Run as : lecturer user in XEPDB1
--
-- ASSUMED COLUMN TYPES (check with DESC ENROLLMENTS and adjust below):
--   ENROLLMENTS(enrollment_id NUMBER, student_id NUMBER, course_id NUMBER,
--               enrollment_date DATE, status VARCHAR2(20),
--               score NUMBER(5,2), grade CHAR(1))
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Re-runnable: drop old objects silently if they exist
BEGIN EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- 0.1 The audit table (no foreign keys on purpose: audit rows of
--     deleted enrollments must survive the deletion)
CREATE TABLE enrollment_audit (
  audit_id       NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
  enrollment_id  NUMBER,
  student_id     NUMBER,
  course_id      NUMBER,
  action         CHAR(1)       CONSTRAINT ck_audit_action CHECK (action IN ('I','U','D')),
  old_status     VARCHAR2(20),
  new_status     VARCHAR2(20),
  old_score      NUMBER(5,2),
  new_score      NUMBER(5,2),
  old_grade      CHAR(1),
  new_grade      CHAR(1),
  changed_by     VARCHAR2(30)  DEFAULT USER,
  changed_at     TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- 0.2 SQL baseline: run BEFORE any trigger exists, keep the output

PROMPT ===== Baseline 1: grade mismatches =====
SELECT enrollment_id, student_name, course_code, score,
       stored_grade, correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code,
         e.score,
         e.grade AS stored_grade,
         CASE WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              ELSE 'F' END AS correct_grade
  FROM   enrollments e
  JOIN   students s ON s.student_id = e.student_id
  JOIN   courses  c ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL
)
WHERE DECODE(stored_grade, correct_grade, 1, 0) = 0   -- NULL-safe "<>"
ORDER BY enrollment_id;

PROMPT ===== Baseline 2: courses over capacity (empty result is valid) =====
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

PROMPT ===== Baseline 3: students with bad formatting =====
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name);
