-- ============================================================
-- FILE    : 07_trigger_management.sql            (Phase 5.2)
-- Purpose : DBA script, run AFTER the Go-Live test:
--           1. list the triggers
--           2. disable / test / enable trg_enrollments_audit
--           3. prove every trigger and package is VALID and
--              ENABLED, and re-run the three Phase 0 queries
-- Note    : ALTER TRIGGER is DDL. Oracle COMMITs before (and
--           after) every DDL statement, so this script must start
--           with no pending changes, and the test UPDATE is rolled
--           back BEFORE the trigger is enabled again.
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET FEEDBACK ON

COLUMN trigger_name     FORMAT A30
COLUMN table_name       FORMAT A12
COLUMN trigger_type     FORMAT A16
COLUMN triggering_event FORMAT A26
COLUMN status           FORMAT A9
COLUMN object_name      FORMAT A30
COLUMN object_type      FORMAT A13

PROMPT
PROMPT ===== 1. All triggers: table, type, event, status =====
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;

PROMPT
PROMPT ===== 2. Disable the audit trigger, change a row, check, undo =====
VARIABLE b_audit_before NUMBER
BEGIN
  SELECT NVL(MAX(audit_id), 0) INTO :b_audit_before FROM enrollment_audit;
END;
/

ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status
  FROM user_triggers
 WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

PROMPT audit rows written by that UPDATE (expect 0):
SELECT COUNT(*) AS new_audit_rows
  FROM enrollment_audit
 WHERE audit_id > :b_audit_before;

-- undo the UPDATE first: the ALTER below is DDL and would commit it
ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT
PROMPT ===== 3a. Every trigger and package: VALID and ENABLED =====
SELECT o.object_name,
       o.object_type,
       o.status                         AS valid_status,
       NVL(t.status, 'n/a')             AS enabled_status,
       CASE WHEN o.status = 'VALID'
             AND NVL(t.status, 'ENABLED') = 'ENABLED'
            THEN 'OK' ELSE 'CHECK' END  AS verdict
  FROM user_objects o
  LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
 WHERE o.object_type = 'TRIGGER'
    OR o.object_name IN ('TRG_SUPPORT_PKG', 'REG_CONSTANTS_PKG',
                         'REG_UTIL_PKG', 'REPORT_PKG', 'REGISTRAR_PKG')
 ORDER BY o.object_type, o.object_name;

PROMPT
PROMPT ===== 3b. Phase 0 query (a) again: grade mismatches =====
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
PROMPT ===== 3c. Phase 0 query (b) again: courses over capacity =====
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
PROMPT ===== 3d. Phase 0 query (c) again: formatting =====
COLUMN first_name FORMAT A15
COLUMN last_name  FORMAT A15
COLUMN email      FORMAT A28
SELECT student_id, first_name, last_name, email
  FROM students
 WHERE email      <> LOWER(email)
    OR first_name <> INITCAP(TRIM(first_name))
    OR last_name  <> INITCAP(TRIM(last_name))
 ORDER BY student_id;
