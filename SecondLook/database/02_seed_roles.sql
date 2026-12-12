-- Run after sl_roles exists. Existing role IDs and names are preserved.
MERGE INTO sl_roles target
USING (
    SELECT 'OWNER' AS role_code, 'Property Owner' AS role_name FROM dual
    UNION ALL SELECT 'INSPECTOR', 'Building Inspector' FROM dual
    UNION ALL SELECT 'REVIEWER', 'Independent Review Officer' FROM dual
    UNION ALL SELECT 'SUPERVISOR', 'Supervisor' FROM dual
) source
ON (target.role_code = source.role_code)
WHEN NOT MATCHED THEN
    INSERT (role_code, role_name)
    VALUES (source.role_code, source.role_name);
COMMIT;

SELECT role_id, role_code, role_name FROM sl_roles ORDER BY role_id;
