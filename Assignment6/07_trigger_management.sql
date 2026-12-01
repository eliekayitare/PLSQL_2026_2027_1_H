-- ============================================================
-- Script 07 - Phase 5.2: Trigger management (DBA script)
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: scripts 01 to 06
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
-- What the task asks: (1) list the triggers of the project, (2) disable
-- trg_enrollments_audit, prove that an update then writes no audit row,
-- enable it again and prove that it writes one, (3) check that every
-- trigger and package is VALID and ENABLED, (4) run the three Phase 0
-- baseline queries again.
-- My approach: the data dictionary views USER_TRIGGERS and USER_OBJECTS
-- give the list and the status. ALTER TRIGGER is DDL, and DDL commits the
-- transaction, so the script starts with a ROLLBACK to make sure nothing
-- is pending, and every test update is undone with a ROLLBACK BEFORE the
-- trigger is enabled again. This is also why trigger management is not
-- part of the Go-Live test: a DDL statement in the middle of it would
-- commit the test data.
-- ============================================================
SET SERVEROUTPUT ON

ROLLBACK;

-- ------------------------------------------------------------
-- 1. The triggers of the project
-- ------------------------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY table_name, trigger_name;

-- ------------------------------------------------------------
-- 2a. Disable the audit trigger
-- ------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- an update while the trigger is disabled: no audit row must appear
UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_with_trigger_disabled
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;

-- ------------------------------------------------------------
-- 2b. Enable it again
-- ------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- the same update with the trigger enabled: one audit row appears
UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_with_trigger_enabled
FROM   enrollment_audit
WHERE  enrollment_id = 1;

ROLLBACK;

-- ------------------------------------------------------------
-- 3. Status of every trigger and every package: all must be VALID,
--    and every trigger must be ENABLED
-- ------------------------------------------------------------
SELECT t.trigger_name,
       t.status        AS trigger_status,
       o.status        AS object_status
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name
                      AND o.object_type = 'TRIGGER'
WHERE  t.trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY t.trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG',
                       'REPORT_PKG', 'TRG_SUPPORT_PKG')
ORDER BY object_name, object_type;

-- ------------------------------------------------------------
-- 4. The three Phase 0 baseline queries again
--    (the Go-Live test was rolled back, so the data is as at the start)
-- ------------------------------------------------------------
-- 4a. Grade mismatches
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

-- 4b. Capacity check
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
                    AND e.status    = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- 4c. Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;