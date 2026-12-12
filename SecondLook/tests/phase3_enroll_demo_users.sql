-- Run as SECONDLOOK. A DBA must have provisioned the four unquoted
-- SL_DEMO_* accounts, plus Owner B and the inactive test account in the same PDB.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
    l_user_id NUMBER;

    PROCEDURE enroll(p_login VARCHAR2, p_role VARCHAR2, p_active CHAR DEFAULT 'Y') IS
        l_matched PLS_INTEGER;
    BEGIN
        SELECT COUNT(*) INTO l_matched FROM sl_users u JOIN sl_roles r ON r.role_id = u.role_id
        WHERE u.oracle_username = p_login AND r.role_code = p_role AND u.is_active = p_active;
        IF l_matched = 0 THEN
            sl_case_api.register_demo_user(
                p_login, p_role, 'SecondLook demonstration ' || p_login,
                LOWER(p_login) || '@secondlook.invalid', l_user_id, p_active
            );
        END IF;
    END;
BEGIN
    enroll('SL_DEMO_SUP', 'SUPERVISOR');
    enroll('SL_DEMO_INSP', 'INSPECTOR');
    enroll('SL_DEMO_REVIEW', 'REVIEWER');
    enroll('SL_DEMO_OWNER', 'OWNER');
    enroll('SL_DEMO_OWNER_B', 'OWNER');
    enroll('SL_DEMO_INACTIVE', 'INSPECTOR', 'N');
END;
/
COMMIT;

SELECT u.user_id, u.oracle_username, r.role_code, u.is_active
FROM sl_users u JOIN sl_roles r ON r.role_id = u.role_id
WHERE u.oracle_username IN (
    'SL_DEMO_SUP', 'SL_DEMO_INSP', 'SL_DEMO_REVIEW', 'SL_DEMO_OWNER', 'SL_DEMO_OWNER_B', 'SL_DEMO_INACTIVE'
)
ORDER BY u.oracle_username;
