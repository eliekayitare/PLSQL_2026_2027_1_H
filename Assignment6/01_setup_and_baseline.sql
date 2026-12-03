-- =====================================================================
-- Assignment 6 | Phase 0 : Setup and SQL baseline
-- Author : [kibibi consolee] | ID: [20251SEN208]
-- Run as : lecturer @ XEPDB1
-- NOTE   : check DESC enrollments and adjust the data types below if
--          your ENROLLMENTS columns differ (status / score / grade).
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- ---------- 0.1 Audit table + sequence (re-runnable) -----------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -942 THEN RAISE; END IF;
END;
/
BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -2289 THEN RAISE; END IF;
END;
/

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE enrollment_audit (
  audit_id      NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
  enrollment_id NUMBER,
  student_id    NUMBER,
  course_id     NUMBER,
  action        CHAR(1)       CONSTRAINT ck_audit_action CHECK (action IN ('I','U','D')),
  old_status    VARCHAR2(20),
  new_status    VARCHAR2(20),
  old_score     NUMBER(5,2),
  new_score     NUMBER(5,2),
  old_grade     CHAR(1),
  new_grade     CHAR(1),
  changed_by    VARCHAR2(30)  DEFAULT USER,
  changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP
);

-- ---------- 0.2 SQL baseline (run BEFORE any trigger exists) ---------

PROMPT === Baseline 1: grade mismatches ===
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
AND    NVL(e.grade, '?') <> CASE WHEN e.score >= 90 THEN 'A'
                                 WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C'
                                 WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END
ORDER BY e.enrollment_id;

PROMPT === Baseline 2: courses over capacity (empty result is valid) ===
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

PROMPT === Baseline 3: formatting problems in STUDENTS ===
SELECT s.student_id, s.first_name, s.last_name, s.email
FROM   students s
WHERE  s.email      <> LOWER(s.email)
OR     s.first_name <> INITCAP(s.first_name)
OR     s.last_name  <> INITCAP(s.last_name)
ORDER BY s.student_id;