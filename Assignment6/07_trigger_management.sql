-- =====================================================================
-- 07_trigger_management.sql   (Phase 5.2)  - DBA script
-- Run AFTER the Go-Live test. ALTER TRIGGER is DDL (implicit COMMIT),
-- which is why it is kept out of 06_go_live_test.sql.
-- Author : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
COLUMN trigger_name       FORMAT A30
COLUMN table_name         FORMAT A14
COLUMN trigger_type       FORMAT A22
COLUMN triggering_event   FORMAT A30
COLUMN object_name        FORMAT A30

VARIABLE b_before NUMBER
VARIABLE b_after  NUMBER

PROMPT ===== 1. All my triggers =====
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY table_name, trigger_name;

PROMPT ===== 2. Disable the audit trigger and prove nothing is audited =====
ALTER TRIGGER trg_enrollments_audit DISABLE;

BEGIN
  SELECT COUNT(*) INTO :b_before FROM enrollment_audit;
END;
/
UPDATE enrollments SET score = score WHERE enrollment_id = 1;

BEGIN
  SELECT COUNT(*) INTO :b_after FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('Audit rows before=' || :b_before || ', after=' || :b_after
    || CASE WHEN :b_before = :b_after THEN '  -> PASS (no audit row written)'
            ELSE '  -> FAIL' END);
END;
/
SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT ===== 3. Everything VALID and ENABLED =====
SELECT t.trigger_name, t.status AS trigger_status, o.status AS object_status
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
WHERE  t.trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER  BY t.trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG')
ORDER  BY object_name, object_type;

PROMPT ===== 4. Phase 0 baseline queries again =====
PROMPT --- Grade mismatches ---
SELECT enrollment_id, student_name, course_code, score, stored_grade, correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code, e.score, e.grade AS stored_grade,
         CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
              ELSE 'F' END AS correct_grade
  FROM   enrollments e
  JOIN   students s ON s.student_id = e.student_id
  JOIN   courses  c ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL)
WHERE DECODE(stored_grade, correct_grade, 1, 0) = 0
ORDER BY enrollment_id;

PROMPT --- Courses over capacity ---
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

PROMPT --- Students with bad formatting ---
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name)
   OR  last_name <> INITCAP(last_name);
