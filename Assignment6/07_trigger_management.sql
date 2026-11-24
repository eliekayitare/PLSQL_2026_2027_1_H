-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 5.2: Trigger management (DBA script)
-- Author : Kwihangana Enock | ID: 20252SEN187
-- Run this AFTER the Go-Live test, in a session with no
-- uncommitted work: ALTER TRIGGER is DDL.
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN trigger_name     FORMAT A30
COLUMN table_name       FORMAT A12
COLUMN trigger_type     FORMAT A16
COLUMN triggering_event FORMAT A26
COLUMN object_name      FORMAT A30
COLUMN object_type      FORMAT A14
COLUMN enabled          FORMAT A8

-- ------------------------------------------------------------
-- 1. All triggers with their table, type, event and status
-- ------------------------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- ------------------------------------------------------------
-- 2. Disable the audit trigger, change a row, show that no audit
--    row was written, roll back and enable the trigger again
-- ------------------------------------------------------------
VARIABLE g_last_audit NUMBER
BEGIN
    SELECT NVL(MAX(audit_id), 0) INTO :g_last_audit FROM enrollment_audit;
END;
/

ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_written      -- expected 0
FROM   enrollment_audit
WHERE  audit_id > :g_last_audit;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ------------------------------------------------------------
-- 3. Every trigger and package VALID, every trigger ENABLED
-- ------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status        AS status,
       t.status        AS enabled
FROM   user_objects  o
LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
WHERE  o.object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY o.object_type, o.object_name;

-- ------------------------------------------------------------
-- 4. The three Phase 0 baseline queries again
-- ------------------------------------------------------------
COLUMN student_name  FORMAT A22
COLUMN course_code   FORMAT A10
COLUMN stored_grade  FORMAT A6
COLUMN correct_grade FORMAT A7
COLUMN first_name    FORMAT A15
COLUMN last_name     FORMAT A15
COLUMN email         FORMAT A32

-- (a) Grade mismatches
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

-- (b) Capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses     c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- (c) Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      != LOWER(email)
OR     first_name != INITCAP(first_name)
OR     last_name  != INITCAP(last_name)
ORDER  BY student_id;
