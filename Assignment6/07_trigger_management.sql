-- =====================================================================
-- Assignment 6 | Phase 5.2 : Trigger management (for the DBA)
-- Run AFTER 06_go_live_test.sql, in its own session.
-- Author : [kibibi consolee] | ID: [20251SEN208]
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN trigger_name   FORMAT A32
COLUMN table_name     FORMAT A14
COLUMN trigger_type   FORMAT A20
COLUMN triggering_event FORMAT A32
COLUMN object_name    FORMAT A32

PROMPT === 1. All my triggers ===
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER BY table_name, trigger_name;

PROMPT === 2. Disable the audit trigger and test ===
ALTER TRIGGER trg_enrollments_audit DISABLE;

COLUMN n_before NEW_VALUE g_audit_before NOPRINT
SELECT COUNT(*) AS n_before FROM enrollment_audit WHERE enrollment_id = 1;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

PROMPT audit rows for enrollment 1 before / after the update (must be equal):
SELECT &g_audit_before AS rows_before,
       COUNT(*)        AS rows_after
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT === 3. Everything VALID and ENABLED? ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  (object_type = 'TRIGGER' AND object_name IN (SELECT trigger_name FROM user_triggers))
OR     (object_type IN ('PACKAGE','PACKAGE BODY') AND object_name IN ('TRG_SUPPORT_PKG','REPORT_PKG','REG_UTIL_PKG'))
ORDER BY object_type, object_name;

SELECT trigger_name, status FROM user_triggers WHERE status <> 'ENABLED';
PROMPT (no rows above = every trigger is ENABLED)

PROMPT === 4. Phase 0 baseline queries again ===
PROMPT === 4a. grade mismatches ===
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code, e.score, e.grade AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade,'?') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END
ORDER BY e.enrollment_id;

PROMPT === 4b. courses over capacity ===
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

PROMPT === 4c. formatting problems ===
SELECT s.student_id, s.first_name, s.last_name, s.email
FROM   students s
WHERE  s.email <> LOWER(s.email)
OR     s.first_name <> INITCAP(s.first_name)
OR     s.last_name  <> INITCAP(s.last_name)
ORDER BY s.student_id;