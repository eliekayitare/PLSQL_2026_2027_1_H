-- Run as SECONDLOOK. No grants are created by this check.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('SL_CASE_API', 'SL_V_SESSION_CASES')
ORDER BY object_name, object_type;

SELECT name, type, line, position, text
FROM user_errors
WHERE name IN ('SL_CASE_API', 'SL_V_SESSION_CASES') AND attribute = 'ERROR'
ORDER BY name, type, sequence;

SELECT view_name, read_only
FROM user_views
WHERE view_name IN (
    'SL_V_SESSION_CASES', 'SL_V_MONTHLY_VIOLATIONS', 'SL_V_VIOLATION_TYPES',
    'SL_V_CASE_OVERVIEW', 'SL_V_CASE_STATUS'
)
ORDER BY view_name;

SELECT grantee, table_name, privilege, grantable
FROM user_tab_privs_made
WHERE grantee = 'PUBLIC' OR REGEXP_LIKE(grantee, '^SL_DEMO_[A-Z0-9_]+$', 'c')
ORDER BY grantee, table_name, privilege;

DECLARE
    l_valid PLS_INTEGER;
    l_unsafe_grants PLS_INTEGER;
    l_scope_read_only PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO l_valid FROM user_objects
    WHERE status = 'VALID' AND (
        (object_name = 'SL_CASE_API' AND object_type IN ('PACKAGE', 'PACKAGE BODY'))
        OR (object_name = 'SL_V_SESSION_CASES' AND object_type = 'VIEW')
    );
    SELECT COUNT(*) INTO l_scope_read_only FROM user_views
    WHERE view_name = 'SL_V_SESSION_CASES' AND read_only = 'Y';

    SELECT COUNT(*) INTO l_unsafe_grants
    FROM user_tab_privs_made g
    WHERE (g.grantee = 'PUBLIC' OR REGEXP_LIKE(g.grantee, '^SL_DEMO_[A-Z0-9_]+$', 'c'))
      AND EXISTS (SELECT 1 FROM user_objects o
                  WHERE o.object_name = g.table_name AND SUBSTR(o.object_name, 1, 3) = 'SL_')
      AND NOT (g.grantee <> 'PUBLIC' AND g.table_name = 'SL_CASE_API'
               AND g.privilege = 'EXECUTE' AND g.grantable = 'NO');

    IF l_valid <> 3 OR l_scope_read_only <> 1 OR l_unsafe_grants <> 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'Case security installation checks failed.');
    END IF;
END;
/
