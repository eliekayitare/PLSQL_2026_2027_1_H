-- =====================================================================
-- FILE    : 07_trigger_management.sql            (Phase 5.2)
-- Purpose : DBA script - list the triggers, show that a disabled audit
--           trigger writes nothing, check that every object is VALID
--           and ENABLED, and run the Phase 0 baseline again.
--           NOTE: ALTER TRIGGER is DDL and COMMITS the transaction, so
--           this script is kept separate from the Go-Live test.
-- Run as  : lecturer @ XEPDB1 - SQL Developer "Run Script" (F5)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

VARIABLE v_audit_before NUMBER

-- ---------------------------------------------------------------------
-- 1. All triggers with table, type, event and status
-- ---------------------------------------------------------------------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;

-- ---------------------------------------------------------------------
-- 2. Disable the audit trigger, change a row, prove no audit row,
--    roll back, enable the trigger again
-- ---------------------------------------------------------------------
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

BEGIN
    SELECT NVL(MAX(audit_id), 0) INTO :v_audit_before FROM enrollment_audit;
END;
/

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_written,
       CASE WHEN COUNT(*) = 0 THEN 'PASS - no audit row while disabled'
            ELSE 'FAIL' END AS result
  FROM enrollment_audit
 WHERE audit_id > :v_audit_before;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- ---------------------------------------------------------------------
-- 3. Every trigger and the package are VALID and ENABLED
-- ---------------------------------------------------------------------
SELECT o.object_name, o.object_type, o.status AS validity,
       t.status AS enabled_status, t.table_name
  FROM user_objects o
  LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
 WHERE o.object_type = 'TRIGGER'
    OR o.object_name = 'TRG_SUPPORT_PKG'
 ORDER BY o.object_type, o.object_name;

SELECT COUNT(*) AS problem_objects
  FROM user_objects
 WHERE (object_type = 'TRIGGER' OR object_name = 'TRG_SUPPORT_PKG')
   AND status <> 'VALID';

SELECT COUNT(*) AS disabled_triggers
  FROM user_triggers
 WHERE status <> 'ENABLED';

-- ---------------------------------------------------------------------
-- 4. Phase 0 baseline queries again
-- ---------------------------------------------------------------------
-- 4a Grade mismatches
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
  FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses  c ON c.course_id  = e.course_id
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, '-') <> CASE
                                WHEN e.score >= 90 THEN 'A'
                                WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C'
                                WHEN e.score >= 60 THEN 'D'
                                ELSE 'F'
                            END
 ORDER BY e.enrollment_id;

-- 4b Capacity check
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
  FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id
 WHERE e.status = 'Active'
 GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
 ORDER BY c.course_code;

-- 4c Formatting check
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email      <> LOWER(email)
    OR first_name <> INITCAP(TRIM(first_name))
    OR last_name  <> INITCAP(TRIM(last_name))
 ORDER BY student_id;

-- ---------------------------------------------------------------------
-- 5. OPTIONAL - make the grade fix permanent.
--    The Go-Live test fixed the 13 wrong grades but rolled back, so
--    query 4a still shows them. Remove the comment marks to fix them
--    for good (the triggers derive every grade, and the audit trail
--    records the 71 updates), then re-run query 4a: 0 rows.
-- ---------------------------------------------------------------------
-- UPDATE enrollments SET score = score WHERE score IS NOT NULL;
-- COMMIT;
