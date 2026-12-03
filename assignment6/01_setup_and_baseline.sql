-- Phase 0: Setup and SQL baseline
-- 0.1 The audit table and its sequence

SET SERVEROUTPUT ON SIZE UNLIMITED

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
  old_grade     VARCHAR2(2),
  new_grade     VARCHAR2(2),
  changed_by    VARCHAR2(30)  DEFAULT USER,
  changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE;

DESCRIBE enrollment_audit

-- 0.2 SQL baseline
-- Query 1: grade mismatches
SELECT x.enrollment_id, x.student_name, x.course_code,
       x.score, x.stored_grade, x.correct_grade
FROM  (SELECT e.enrollment_id,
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
       WHERE  e.score IS NOT NULL) x
WHERE  NVL(x.stored_grade, '~') <> x.correct_grade
ORDER  BY x.enrollment_id;

-- Query 2: capacity check
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- Query 3: formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER  BY student_id;

-- rowcounts for readme
SELECT 'Q1 grade mismatches' AS query_name, COUNT(*) AS rows_returned
FROM  (SELECT e.score, e.grade,
              CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                   ELSE 'F' END AS correct_grade
       FROM   enrollments e WHERE e.score IS NOT NULL)
WHERE  NVL(grade, '~') <> correct_grade
UNION ALL
SELECT 'Q2 over capacity', COUNT(*)
FROM  (SELECT c.course_id
       FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
       WHERE  e.status = 'Active'
       GROUP  BY c.course_id, c.max_students
       HAVING COUNT(*) > c.max_students)
UNION ALL
SELECT 'Q3 formatting problems', COUNT(*)
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name) OR last_name <> INITCAP(last_name);