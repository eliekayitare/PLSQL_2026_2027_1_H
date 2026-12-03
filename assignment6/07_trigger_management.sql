SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET AUTOCOMMIT OFF
SET LINESIZE 200
COLUMN trigger_name FORMAT A30
COLUMN table_name FORMAT A14
COLUMN trigger_type FORMAT A18
COLUMN triggering_event FORMAT A32
COLUMN object_name FORMAT A30

-- 5.2.a
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- 5.2.b
ALTER TRIGGER trg_enrollments_audit DISABLE;

DECLARE
  v_before NUMBER;
  v_after  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_before FROM enrollment_audit;
  UPDATE enrollments SET score = score WHERE enrollment_id = 1;
  DBMS_OUTPUT.PUT_LINE('Rows updated: ' || SQL%ROWCOUNT);
  SELECT COUNT(*) INTO v_after FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('Audit rows before=' || v_before || ' after=' || v_after || ' -> ' ||
                       CASE WHEN v_after = v_before THEN 'PASS (no audit row written)'
                            ELSE 'FAIL' END);
END;
/
SELECT COUNT(*) AS audit_rows_for_enrollment_1 FROM enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 5.2.c
SELECT t.trigger_name, t.status AS enabled_status, o.status AS object_status
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
ORDER  BY t.trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG')
ORDER  BY object_name, object_type;

-- 5.2.d
PROMPT ===== 4. Phase 0 baseline queries again =====
SELECT x.enrollment_id, x.student_name, x.course_code, x.score, x.stored_grade, x.correct_grade
FROM  (SELECT e.enrollment_id,
              s.first_name || ' ' || s.last_name AS student_name,
              c.course_code, e.score, e.grade AS stored_grade,
              CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                   ELSE 'F' END AS correct_grade
       FROM   enrollments e
       JOIN   students s ON s.student_id = e.student_id
       JOIN   courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL) x
WHERE  NVL(x.stored_grade, '~') <> x.correct_grade
ORDER  BY x.enrollment_id;

SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email) OR first_name <> INITCAP(first_name) OR last_name <> INITCAP(last_name)
ORDER  BY student_id;