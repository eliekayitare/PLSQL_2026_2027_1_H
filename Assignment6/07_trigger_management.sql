SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
-- ===========================================
-- PHASE 5.2: Trigger management (for the DBA)
-- Author : Fiacre Mugisha | ID: 26854
-- ===========================================

-- 1. All triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE','TRG_ENROLLMENTS_BEFORE_INSERT',
       'TRG_ENROLLMENTS_SCORE','TRG_COURSES_PROTECT','TRG_ENROLLMENTS_AUDIT',
       'TRG_STUDENTS_STATUS_CASCADE','TRG_ENROLLMENTS_CAPACITY','TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY table_name, trigger_name;

-- 2. Disable the audit trigger, change a row, prove nothing was audited
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1 AND changed_at >= SYSTIMESTAMP - INTERVAL '5' MINUTE;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Everything VALID and ENABLED
SELECT trigger_name, status FROM user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\' ORDER BY trigger_name;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
AND    (object_name LIKE 'TRG\_%' ESCAPE '\' OR object_name = 'REPORT_PKG')
ORDER  BY object_type, object_name;

-- 4. The three Phase 0 baseline queries again
SELECT x.*
FROM  (SELECT e.enrollment_id,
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
       WHERE  e.score IS NOT NULL) x
WHERE  NVL(x.stored_grade, '?') <> x.correct_grade
ORDER  BY x.enrollment_id;

SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;