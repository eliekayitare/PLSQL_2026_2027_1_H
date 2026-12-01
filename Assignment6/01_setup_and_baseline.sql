-- =============================================================
-- Phase 0 : Setup and SQL baseline
-- Bisage Annah Melissa | ID:29800
-- Column names
--   STUDENTS(student_id, first_name, last_name, email, gpa, status)
--   COURSES(course_id, course_code, max_students)
--   ENROLLMENTS(enrollment_id, student_id, course_id, enrollment_date,
--               status, score, grade)
-- =============================================================
SET SERVEROUTPUT ON


-- ENROLLMENTS itself, so the data types are guaranteed to be identical.
BEGIN EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit PURGE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION WHEN OTHERS THEN IF SQLCODE != -2289 THEN RAISE; END IF; END;
/

CREATE TABLE enrollment_audit AS
  SELECT enrollment_id, student_id, course_id,
         status AS old_status, status AS new_status,
         score  AS old_score,  score  AS new_score,
         grade  AS old_grade,  grade  AS new_grade
  FROM   enrollments
  WHERE  1 = 0;

ALTER TABLE enrollment_audit ADD (
  audit_id   NUMBER,
  action     CHAR(1),
  changed_by VARCHAR2(30) DEFAULT USER,
  changed_at TIMESTAMP    DEFAULT SYSTIMESTAMP
);
ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id);
ALTER TABLE enrollment_audit ADD CONSTRAINT ck_enrollment_audit_action
  CHECK (action IN ('I','U','D'));

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1;

DESC enrollment_audit

-- 0.2 Baseline queries (run again in 07_trigger_management.sql)

-- Q1: grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code, e.score, e.grade AS stored_grade,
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
ORDER  BY e.enrollment_id;

-- Q2: capacity check (an empty result is a valid answer)
SELECT c.course_id, c.course_code, c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- Q3: formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name);