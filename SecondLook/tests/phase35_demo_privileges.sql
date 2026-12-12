-- Run separately as each enrolled SL_DEMO_* account in the orclpdb PDB.
-- Test statements would affect zero rows even if accidentally permitted.
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
    l_login VARCHAR2(128) := SYS_CONTEXT('USERENV', 'SESSION_USER');
    l_expected_role VARCHAR2(30);
    l_role VARCHAR2(30);
    l_user_id NUMBER;
    l_count NUMBER;
    l_old_identifier VARCHAR2(64) := SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');

    PROCEDURE denied(p_sql VARCHAR2, p_read BOOLEAN DEFAULT FALSE) IS
    BEGIN
        IF p_read THEN
            EXECUTE IMMEDIATE p_sql INTO l_count;
        ELSE
            EXECUTE IMMEDIATE p_sql;
        END IF;
        RAISE_APPLICATION_ERROR(-20960, 'An application account can directly access a protected object.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE NOT IN (-942, -1031) THEN RAISE; END IF;
    END;

    PROCEDURE restore_identifier IS
    BEGIN
        IF l_old_identifier IS NULL THEN
            DBMS_SESSION.CLEAR_IDENTIFIER;
        ELSE
            DBMS_SESSION.SET_IDENTIFIER(l_old_identifier);
        END IF;
    END;
BEGIN
    CASE l_login
        WHEN 'SL_DEMO_OWNER' THEN l_expected_role := 'OWNER';
        WHEN 'SL_DEMO_OWNER_B' THEN l_expected_role := 'OWNER';
        WHEN 'SL_DEMO_INSP' THEN l_expected_role := 'INSPECTOR';
        WHEN 'SL_DEMO_REVIEW' THEN l_expected_role := 'REVIEWER';
        WHEN 'SL_DEMO_SUP' THEN l_expected_role := 'SUPERVISOR';
        WHEN 'SL_DEMO_INACTIVE' THEN l_expected_role := NULL;
        ELSE RAISE_APPLICATION_ERROR(-20961, 'Run as a dedicated integration-test Oracle account.');
    END CASE;

    IF l_expected_role IS NULL THEN
        BEGIN
            secondlook.sl_case_api.session_profile(l_user_id, l_role);
            RAISE_APPLICATION_ERROR(-20962, 'An inactive user received an active application identity.');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE <> -20101 THEN RAISE; END IF;
        END;
    ELSE
        DBMS_SESSION.SET_IDENTIFIER('SL_DEMO_SUP');
        secondlook.sl_case_api.session_profile(l_user_id, l_role);
        IF l_role IS NULL OR l_role <> l_expected_role OR l_user_id IS NULL
           OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> l_login THEN
            RAISE_APPLICATION_ERROR(-20963, 'Session identity did not match the authenticated Oracle account.');
        END IF;
    END IF;

    denied('UPDATE secondlook.sl_cases SET status = status WHERE 1 = 0');
    denied('UPDATE secondlook.sl_users SET is_active = is_active WHERE 1 = 0');
    denied('UPDATE secondlook.sl_users SET role_id = role_id WHERE 1 = 0');
    denied('UPDATE secondlook.sl_reviews SET justification = justification WHERE 1 = 0');
    denied('DELETE FROM secondlook.sl_reviews WHERE 1 = 0');
    denied('DELETE FROM secondlook.sl_audit_log WHERE 1 = 0');
    denied('UPDATE secondlook.sl_evidence SET explanation = explanation WHERE 1 = 0');
    denied('INSERT INTO secondlook.sl_audit_log (entity_name, entity_id, action_name) '
           || 'SELECT ''CASE'', 1, ''TEST'' FROM dual WHERE 1 = 0');
    denied('SELECT COUNT(*) FROM secondlook.sl_audit_log WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_evidence WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_v_case_overview WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_v_case_status WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_v_session_cases WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_v_monthly_violations WHERE 1 = 0', TRUE);
    denied('SELECT COUNT(*) FROM secondlook.sl_v_violation_types WHERE 1 = 0', TRUE);

    restore_identifier;
    DBMS_OUTPUT.PUT_LINE('PASS: authenticated identity and direct-access restrictions.');
EXCEPTION
    WHEN OTHERS THEN
        restore_identifier;
        RAISE;
END;
/
