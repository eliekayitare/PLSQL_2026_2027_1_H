-- Read-only compilation and prerequisite checks.
SELECT object_type, object_name, status
FROM user_objects
WHERE object_name IN (
    'SL_CASE_API', 'SL_CASE_OWNER_DEADLINE_TRG', 'SL_CASE_CLOSE_STAMP_TRG',
    'SL_CASE_END_ASSIGNMENTS_TRG', 'SL_CORRECTION_TIMESTAMPS_TRG'
)
ORDER BY object_type, object_name;

SELECT name, type, line, position, text
FROM user_errors
WHERE name IN (
    'SL_CASE_API', 'SL_CASE_OWNER_DEADLINE_TRG', 'SL_CASE_CLOSE_STAMP_TRG',
    'SL_CASE_END_ASSIGNMENTS_TRG', 'SL_CORRECTION_TIMESTAMPS_TRG'
) AND attribute = 'ERROR'
ORDER BY name, type, sequence;

DECLARE
    l_valid PLS_INTEGER;
    l_indexes PLS_INTEGER;
    l_roles PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO l_valid FROM user_objects
    WHERE status = 'VALID'
      AND ((object_type IN ('PACKAGE', 'PACKAGE BODY') AND object_name = 'SL_CASE_API')
           OR (object_type = 'TRIGGER' AND object_name IN (
               'SL_CASE_OWNER_DEADLINE_TRG', 'SL_CASE_CLOSE_STAMP_TRG',
               'SL_CASE_END_ASSIGNMENTS_TRG', 'SL_CORRECTION_TIMESTAMPS_TRG'
           )));
    SELECT COUNT(*) INTO l_indexes FROM user_indexes
    WHERE index_name IN ('SL_CASE_ACTIVE_VIOLATION_UIX', 'SL_ASSIGN_ONE_ACTIVE_UIX')
      AND uniqueness = 'UNIQUE' AND status = 'VALID';
    SELECT COUNT(*) INTO l_roles FROM sl_roles
    WHERE role_code IN ('OWNER', 'INSPECTOR', 'REVIEWER', 'SUPERVISOR');

    IF l_valid <> 6 OR l_indexes <> 2 OR l_roles <> 4 THEN
        RAISE_APPLICATION_ERROR(-20990, 'Phase 3 installation checks failed.');
    END IF;
END;
/
