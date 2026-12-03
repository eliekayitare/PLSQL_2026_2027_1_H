--5.2: 07_trigger_management.sql
-- 1. All triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- 2. Disable the audit trigger, update, prove no audit row, roll back, re-enable
ALTER TRIGGER trg_enrollments_audit DISABLE;
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
SELECT COUNT(*) AS audit_rows_for_enrollment_1 FROM enrollment_audit WHERE enrollment_id = 1;
ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Everything VALID and ENABLED
SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
AND    object_name IN ('TRG_SUPPORT_PKG','REPORT_PKG','REGISTRAR_PKG','REG_UTIL_PKG',
                       'REG_CONSTANTS_PKG')
OR     object_type = 'TRIGGER'
ORDER  BY object_type, object_name;

-- 4. The three Phase 0 baseline queries again (paste them here)