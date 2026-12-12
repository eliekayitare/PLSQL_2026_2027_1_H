-- Run as SECONDLOOK in a dedicated worksheet. For rollback-only testing, the
-- schema owner temporarily binds its session to one fixture user at a time.
-- Separate Oracle account sign-in/grants are covered by phase3_case_workflow.sql.
SET SERVEROUTPUT ON

DECLARE
    l_source_id sl_violations.source_record_id%TYPE;
    l_case NUMBER;
    l_next_case NUMBER;
    l_owner NUMBER;
    l_other_owner NUMBER;
    l_inspector NUMBER;
    l_supervisor NUMBER;
    l_reviewer NUMBER;
    l_inactive NUMBER;
    l_count NUMBER;
    l_history SYS_REFCURSOR;
    l_evidence SYS_REFCURSOR;
    l_event_at TIMESTAMP;
    l_event_actor NUMBER;
    l_event_action VARCHAR2(60);
    l_event_old VARCHAR2(2000);
    l_event_new VARCHAR2(2000);
    l_reason VARCHAR2(2000);
    l_evidence_id NUMBER;
    l_evidence_type VARCHAR2(40);
    l_file_reference VARCHAR2(500);
    l_explanation VARCHAR2(1000);
    l_submitted_at TIMESTAMP;
    l_suffix VARCHAR2(32) := RAWTOHEX(SYS_GUID());

    FUNCTION fixture_login(p_user_id NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'SL_DEMO_SMOKE_' || l_suffix || '_' || TO_CHAR(p_user_id);
    END;

    FUNCTION fixture(p_role VARCHAR2, p_name VARCHAR2, p_active CHAR DEFAULT 'Y')
        RETURN NUMBER IS
        l_id NUMBER;
        l_login sl_users.oracle_username%TYPE;
    BEGIN
        INSERT INTO sl_users (role_id, full_name, email, is_active)
        VALUES ((SELECT role_id FROM sl_roles WHERE role_code = p_role),
                'Temporary Phase 3 ' || p_name,
                p_name || '-' || l_suffix || '@secondlook.invalid', p_active)
        RETURNING user_id INTO l_id;
        l_login := fixture_login(l_id);
        UPDATE sl_users SET oracle_username = l_login WHERE user_id = l_id;
        RETURN l_id;
    END;

    PROCEDURE as_fixture(p_user_id NUMBER) IS
        l_account sl_users.oracle_username%TYPE := SYS_CONTEXT('USERENV', 'SESSION_USER');
    BEGIN
        UPDATE sl_users SET oracle_username = 'SL_DEMO_SMOKE_' || l_suffix || '_' || TO_CHAR(user_id)
        WHERE oracle_username = l_account
          AND user_id IN (l_owner, l_other_owner, l_inspector, l_supervisor, l_reviewer, l_inactive);
        UPDATE sl_users SET oracle_username = l_account WHERE user_id = p_user_id;
    END;

    PROCEDURE assert_eq(p_actual NUMBER, p_expected NUMBER, p_label VARCHAR2) IS
    BEGIN
        IF p_actual IS NULL OR p_actual <> p_expected THEN
            RAISE_APPLICATION_ERROR(-20980, 'Failed: ' || p_label);
        END IF;
    END;
BEGIN
    SAVEPOINT sl_phase3_smoke;
    SELECT COUNT(*) INTO l_count FROM sl_users
    WHERE oracle_username = SYS_CONTEXT('USERENV', 'SESSION_USER');
    assert_eq(l_count, 0, 'schema owner must have no demo mapping before the test');

    SELECT MIN(v.source_record_id) INTO l_source_id
    FROM sl_violations v
    WHERE v.source_system = 'NYC_DOB_BIS'
      AND EXISTS (SELECT 1 FROM sl_stg_dob_violations s WHERE s.processing_status = 'LOADED'
                   AND TRIM(s.isn_dob_bis_viol) = v.source_record_id)
      AND NOT EXISTS (SELECT 1 FROM sl_cases c
                       WHERE c.violation_id = v.violation_id AND c.closed_at IS NULL);
    IF l_source_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20980, 'No eligible historical source for the smoke test.');
    END IF;

    l_owner := fixture('OWNER', 'owner');
    l_other_owner := fixture('OWNER', 'other-owner');
    l_inspector := fixture('INSPECTOR', 'inspector');
    l_supervisor := fixture('SUPERVISOR', 'supervisor');
    l_reviewer := fixture('REVIEWER', 'reviewer');
    l_inactive := fixture('INSPECTOR', 'inactive-inspector', 'N');

    as_fixture(l_supervisor);
    sl_case_api.open_case(l_source_id, l_owner, l_case);
    BEGIN
        sl_case_api.open_case(l_source_id, l_owner, l_next_case);
        RAISE_APPLICATION_ERROR(-20981, 'A second active case was allowed.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20107 THEN RAISE; END IF;
    END;
    sl_case_api.assign_staff(l_case, l_inspector, 'INSPECTOR');
    BEGIN
        sl_case_api.assign_staff(l_case, l_inactive, 'INSPECTOR');
        RAISE_APPLICATION_ERROR(-20981, 'Inactive assignment was accepted.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;

    as_fixture(l_inactive);
    BEGIN
        sl_case_api.record_finding(l_case, 'Unauthorized temporary scenario');
        RAISE_APPLICATION_ERROR(-20982, 'Inactive caller was accepted.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20101 THEN RAISE; END IF;
    END;

    as_fixture(l_inspector);
    sl_case_api.record_finding(l_case, 'Temporary finding for the rollback-only test');

    as_fixture(l_other_owner);
    BEGIN
        sl_case_api.respond_as_owner(l_case, 'DISPUTE', 'Unauthorized temporary scenario');
        RAISE_APPLICATION_ERROR(-20983, 'A different owner could respond.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;

    as_fixture(l_owner);
    sl_case_api.add_owner_evidence(l_case, 'DEMO_NOTE', 'demo/rollback-only', 'Simulated reference');
    sl_case_api.respond_as_owner(l_case, 'DISPUTE', 'Temporary dispute');

    as_fixture(l_reviewer);
    BEGIN
        sl_case_api.review_dispute(l_case, 'CONFIRM', 'Unauthorized temporary scenario');
        RAISE_APPLICATION_ERROR(-20984, 'Unassigned reviewer could decide.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20106 THEN RAISE; END IF;
    END;

    as_fixture(l_supervisor);
    BEGIN
        sl_case_api.assign_staff(l_case, l_inspector, 'REVIEWER');
        RAISE_APPLICATION_ERROR(-20985, 'Reporting inspector was assigned to the same dispute.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20108 THEN RAISE; END IF;
    END;
    sl_case_api.assign_staff(l_case, l_reviewer, 'REVIEWER');

    as_fixture(l_reviewer);
    sl_case_api.case_evidence(l_case, l_evidence);
    FETCH l_evidence INTO l_evidence_id, l_evidence_type, l_file_reference, l_explanation, l_submitted_at;
    IF l_evidence%NOTFOUND OR l_file_reference <> 'demo/rollback-only' THEN
        RAISE_APPLICATION_ERROR(-20986, 'Reviewer could not see the submitted evidence reference.');
    END IF;
    CLOSE l_evidence;

    BEGIN
        sl_case_api.review_dispute(l_case, 'CONFIRM', CHR(9));
        RAISE_APPLICATION_ERROR(-20987, 'A blank review reason was accepted.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20105 THEN RAISE; END IF;
    END;
    sl_case_api.review_dispute(l_case, 'MORE_EVIDENCE', 'Temporary verification request');

    as_fixture(l_inspector);
    sl_case_api.verify_finding(l_case, 'SUPPORTED', 'Temporary follow-up finding');

    as_fixture(l_reviewer);
    sl_case_api.review_dispute(l_case, 'CONFIRM', 'Temporary independent decision');

    as_fixture(l_owner);
    sl_case_api.report_correction(l_case, 'Temporary first correction');

    as_fixture(l_inspector);
    sl_case_api.verify_correction(l_case, 'REJECTED', 'Temporary rejection reason');

    as_fixture(l_owner);
    sl_case_api.report_correction(l_case, 'Temporary revised correction');

    as_fixture(l_inspector);
    sl_case_api.verify_correction(l_case, 'VERIFIED', 'Temporary verification reason');
    IF sl_case_api.case_status(l_case) <> 'RESOLVED' THEN
        RAISE_APPLICATION_ERROR(-20988, 'Resolved status missing from case API.');
    END IF;

    sl_case_api.case_history(l_case, l_history);
    FETCH l_history INTO l_event_at, l_event_actor, l_event_action, l_event_old, l_event_new, l_reason;
    IF l_history%NOTFOUND OR l_event_action <> 'CASE_OPENED' OR l_event_actor IS NOT NULL THEN
        RAISE_APPLICATION_ERROR(-20989, 'Expected case-open audit event was missing.');
    END IF;
    CLOSE l_history;
    as_fixture(l_supervisor);
    sl_case_api.case_history(l_case, l_history);
    FETCH l_history INTO l_event_at, l_event_actor, l_event_action, l_event_old, l_event_new, l_reason;
    IF l_history%NOTFOUND OR l_event_actor IS NULL OR l_event_actor <> l_supervisor THEN
        RAISE_APPLICATION_ERROR(-20989, 'Supervisor did not receive the attributed audit event.');
    END IF;
    CLOSE l_history;

    SELECT COUNT(*) INTO l_count FROM sl_cases
    WHERE case_id = l_case AND case_type = 'DEMONSTRATION'
      AND reporting_inspector_id = l_inspector AND closed_at >= opened_at
      AND response_deadline >= opened_at + INTERVAL '14' DAY;
    assert_eq(l_count, 1, 'case type, original inspector, automatic deadline and closure timestamp');

    SELECT COUNT(*) INTO l_count FROM sl_assignments a JOIN sl_cases c ON c.case_id = a.case_id
    WHERE c.case_id = l_case AND a.ended_at = c.closed_at;
    assert_eq(l_count, 2, 'both assignments ended automatically at closure');

    SELECT COUNT(*) INTO l_count FROM sl_corrective_actions
    WHERE case_id = l_case AND action_status IN ('REJECTED', 'VERIFIED')
      AND reported_at IS NOT NULL AND verified_at >= reported_at;
    assert_eq(l_count, 2, 'automatic correction timestamps');

    SELECT COUNT(*) INTO l_count FROM sl_audit_log
    WHERE entity_name = 'CASE' AND entity_id = l_case AND justification IS NOT NULL
      AND action_name IN ('FINDING_VERIFIED', 'DISPUTE_REVIEWED', 'CORRECTION_VERIFIED');
    assert_eq(l_count, 5, 'required decisions and reasons were audited');

    -- Reuse the authentic source ID after closure to check the other paths.
    as_fixture(l_supervisor);
    sl_case_api.open_case(l_source_id, l_owner, l_next_case);
    sl_case_api.assign_staff(l_next_case, l_inspector, 'INSPECTOR');
    as_fixture(l_inspector);
    sl_case_api.record_finding(l_next_case, 'Temporary finding for the withdrawal path');
    as_fixture(l_owner);
    sl_case_api.respond_as_owner(l_next_case, 'DISPUTE', 'Temporary dispute for withdrawal');
    as_fixture(l_supervisor);
    sl_case_api.assign_staff(l_next_case, l_reviewer, 'REVIEWER');
    as_fixture(l_reviewer);
    sl_case_api.review_dispute(l_next_case, 'WITHDRAW', 'Temporary withdrawal reason');
    IF sl_case_api.case_status(l_next_case) <> 'WITHDRAWN' THEN
        RAISE_APPLICATION_ERROR(-20989, 'Withdrawal failed to close the case.');
    END IF;

    as_fixture(l_supervisor);
    sl_case_api.open_case(l_source_id, l_owner, l_next_case);
    sl_case_api.assign_staff(l_next_case, l_inspector, 'INSPECTOR');
    as_fixture(l_inspector);
    sl_case_api.record_finding(l_next_case, 'Temporary finding for the owner acceptance path');
    as_fixture(l_owner);
    sl_case_api.respond_as_owner(l_next_case, 'ACCEPT', 'Temporary acceptance');
    IF sl_case_api.case_status(l_next_case) <> 'CORRECTION_REQUIRED' THEN
        RAISE_APPLICATION_ERROR(-20989, 'Owner acceptance did not advance the case.');
    END IF;

    as_fixture(NULL);
    BEGIN
        IF sl_case_api.case_status(l_case) IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20985, 'An unmapped session reached the case API.');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20101 THEN RAISE; END IF;
    END;

    ROLLBACK TO sl_phase3_smoke;
    DBMS_OUTPUT.PUT_LINE('PASS: case API, denied actions, all four triggers and audit. Fixture rows rolled back.');
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK TO sl_phase3_smoke;
        RAISE;
END;
/
