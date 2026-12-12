CREATE OR REPLACE PACKAGE sl_case_api AUTHID DEFINER AS
    -- Only the owning Oracle session can register demo identities.
    PROCEDURE register_demo_user(
        p_oracle_username IN VARCHAR2, p_role IN VARCHAR2, p_full_name IN VARCHAR2,
        p_email IN VARCHAR2, p_user_id OUT NUMBER, p_active IN CHAR DEFAULT 'Y'
    );

    PROCEDURE open_case(
        p_source_record_id IN VARCHAR2, p_owner_user_id IN NUMBER, p_case_id OUT NUMBER
    );
    PROCEDURE assign_staff(p_case_id IN NUMBER, p_user_id IN NUMBER, p_assignment_type IN VARCHAR2);
    PROCEDURE record_finding(p_case_id IN NUMBER, p_reason IN VARCHAR2);
    PROCEDURE verify_finding(p_case_id IN NUMBER, p_result IN VARCHAR2, p_reason IN VARCHAR2);
    PROCEDURE respond_as_owner(p_case_id IN NUMBER, p_response IN VARCHAR2, p_reason IN VARCHAR2);
    PROCEDURE add_owner_evidence(
        p_case_id IN NUMBER, p_evidence_type IN VARCHAR2, p_file_reference IN VARCHAR2,
        p_explanation IN VARCHAR2 DEFAULT NULL
    );
    PROCEDURE review_dispute(p_case_id IN NUMBER, p_decision IN VARCHAR2, p_reason IN VARCHAR2);
    PROCEDURE report_correction(p_case_id IN NUMBER, p_description IN VARCHAR2);
    PROCEDURE verify_correction(p_case_id IN NUMBER, p_result IN VARCHAR2, p_reason IN VARCHAR2);
    PROCEDURE session_profile(p_user_id OUT NUMBER, p_role OUT VARCHAR2);
    PROCEDURE list_cases(p_cases OUT SYS_REFCURSOR);
    PROCEDURE list_case_summaries(p_cases OUT SYS_REFCURSOR);
    PROCEDURE case_details(p_case_id IN NUMBER, p_details OUT SYS_REFCURSOR);
    PROCEDURE case_staff_options(p_role IN VARCHAR2, p_users OUT SYS_REFCURSOR);
    PROCEDURE dashboard_summary(
        p_violation_count OUT NUMBER, p_case_count OUT NUMBER,
        p_types OUT SYS_REFCURSOR, p_monthly OUT SYS_REFCURSOR
    );
    PROCEDURE report_analytics(
        p_summary OUT SYS_REFCURSOR, p_types OUT SYS_REFCURSOR,
        p_boroughs OUT SYS_REFCURSOR, p_monthly OUT SYS_REFCURSOR
    );
    PROCEDURE report_questions(
        p_properties OUT SYS_REFCURSOR, p_type_years OUT SYS_REFCURSOR,
        p_durations OUT SYS_REFCURSOR, p_date_quality OUT SYS_REFCURSOR,
        p_open_cases OUT SYS_REFCURSOR, p_outcomes OUT SYS_REFCURSOR
    );
    PROCEDURE report_prediction(p_results OUT SYS_REFCURSOR);
    PROCEDURE ask_historical(p_topic IN VARCHAR2, p_answer OUT SYS_REFCURSOR);
    PROCEDURE extend_deadline(p_case_id IN NUMBER, p_days IN NUMBER, p_reason IN VARCHAR2);
    FUNCTION case_status(p_case_id IN NUMBER) RETURN VARCHAR2;
    PROCEDURE case_history(p_case_id IN NUMBER, p_history OUT SYS_REFCURSOR);
    PROCEDURE case_evidence(p_case_id IN NUMBER, p_evidence OUT SYS_REFCURSOR);
END sl_case_api;
/
SHOW ERRORS PACKAGE sl_case_api

CREATE OR REPLACE PACKAGE BODY sl_case_api AS
    TYPE actor_record IS RECORD (
        user_id sl_users.user_id%TYPE,
        role_code sl_roles.role_code%TYPE
    );

    FUNCTION actor(p_required_role IN VARCHAR2 DEFAULT NULL) RETURN actor_record IS
        l_actor actor_record;
    BEGIN
        SELECT u.user_id, r.role_code INTO l_actor.user_id, l_actor.role_code
        FROM sl_users u JOIN sl_roles r ON r.role_id = u.role_id
        WHERE u.oracle_username = SYS_CONTEXT('USERENV', 'SESSION_USER')
          AND u.is_active = 'Y'
          AND r.role_code IN ('OWNER', 'INSPECTOR', 'REVIEWER', 'SUPERVISOR');

        IF p_required_role IS NOT NULL AND l_actor.role_code <> p_required_role THEN
            RAISE_APPLICATION_ERROR(-20102, 'This action requires the ' || p_required_role || ' role.');
        END IF;
        RETURN l_actor;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20101, 'This Oracle account has no active SecondLook demo identity.');
    END actor;

    PROCEDURE require_text(p_text IN VARCHAR2, p_label IN VARCHAR2) IS
    BEGIN
        IF p_text IS NULL OR NOT REGEXP_LIKE(p_text, '[^[:space:]]') THEN
            RAISE_APPLICATION_ERROR(-20105, p_label || ' is required.');
        END IF;
    END require_text;

    PROCEDURE require_demo_user(p_user_id IN NUMBER, p_role IN VARCHAR2) IS
        l_matches PLS_INTEGER;
    BEGIN
        SELECT COUNT(*) INTO l_matches
        FROM sl_users u JOIN sl_roles r ON r.role_id = u.role_id
        WHERE u.user_id = p_user_id AND u.oracle_username IS NOT NULL
          AND u.is_active = 'Y' AND r.role_code = p_role;
        IF l_matches = 0 THEN
            RAISE_APPLICATION_ERROR(-20102, 'Select an active demo user with role ' || p_role || '.');
        END IF;
    END require_demo_user;

    FUNCTION lock_case(p_case_id IN NUMBER) RETURN sl_cases%ROWTYPE IS
        l_case sl_cases%ROWTYPE;
    BEGIN
        SELECT * INTO l_case
        FROM sl_cases WHERE case_id = p_case_id FOR UPDATE;
        RETURN l_case;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20103, 'Case does not exist.');
    END lock_case;

    PROCEDURE require_status(p_case IN sl_cases%ROWTYPE, p_expected IN VARCHAR2) IS
    BEGIN
        IF p_case.status <> p_expected THEN
            RAISE_APPLICATION_ERROR(-20104, 'This action requires case status ' || p_expected || '.');
        END IF;
    END require_status;

    PROCEDURE require_owner(p_case IN sl_cases%ROWTYPE, p_actor IN actor_record) IS
    BEGIN
        IF p_case.owner_user_id <> p_actor.user_id THEN
            RAISE_APPLICATION_ERROR(-20102, 'This case belongs to a different demo owner.');
        END IF;
    END require_owner;

    PROCEDURE require_assignment(p_case_id IN NUMBER, p_actor IN actor_record) IS
        l_matches PLS_INTEGER;
    BEGIN
        SELECT COUNT(*) INTO l_matches
        FROM sl_assignments
        WHERE case_id = p_case_id AND assigned_user_id = p_actor.user_id
          AND assignment_type = p_actor.role_code AND ended_at IS NULL;
        IF l_matches = 0 THEN
            RAISE_APPLICATION_ERROR(-20106, 'You need a current assignment on this case.');
        END IF;
    END require_assignment;

    PROCEDURE audit_event(
        p_actor_id IN NUMBER, p_entity IN VARCHAR2, p_id IN NUMBER, p_action IN VARCHAR2,
        p_old IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL,
        p_reason IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
        INSERT INTO sl_audit_log (
            actor_user_id, entity_name, entity_id, action_name, old_value, new_value, justification
        ) VALUES (p_actor_id, p_entity, p_id, p_action, p_old, p_new, p_reason);
    END audit_event;

    PROCEDURE move_case(
        p_case IN sl_cases%ROWTYPE, p_next IN VARCHAR2, p_actor_id IN NUMBER
    ) IS
    BEGIN
        UPDATE sl_cases SET status = p_next WHERE case_id = p_case.case_id;
        audit_event(p_actor_id, 'CASE', p_case.case_id, 'STATUS_CHANGED', p_case.status, p_next);
    END move_case;

    PROCEDURE register_demo_user(
        p_oracle_username IN VARCHAR2, p_role IN VARCHAR2, p_full_name IN VARCHAR2,
        p_email IN VARCHAR2, p_user_id OUT NUMBER, p_active IN CHAR DEFAULT 'Y'
    ) IS
        l_username VARCHAR2(32767) := UPPER(TRIM(p_oracle_username));
        l_role_id sl_roles.role_id%TYPE;
        l_matches PLS_INTEGER;
    BEGIN
        SAVEPOINT sl_case_api_call;
        IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> SYS_CONTEXT('USERENV', 'CURRENT_USER') THEN
            RAISE_APPLICATION_ERROR(-20102, 'Only the SecondLook schema owner can register demo users.');
        END IF;
        require_text(p_full_name, 'Demo display name');
        require_text(p_email, 'Demo email');
        IF l_username IS NULL OR LENGTHB(l_username) > 128
           OR NOT REGEXP_LIKE(l_username, '^SL_DEMO_[A-Z0-9_]+$', 'c')
           OR p_active IS NULL OR p_active NOT IN ('Y', 'N') THEN
            RAISE_APPLICATION_ERROR(-20105, 'Use a dedicated SL_DEMO_ Oracle username and active flag Y or N.');
        END IF;

        SELECT COUNT(*) INTO l_matches FROM all_users
        WHERE username = l_username AND oracle_maintained = 'N';
        IF l_matches = 0 THEN
            RAISE_APPLICATION_ERROR(-20105, 'The dedicated demo Oracle account must already exist.');
        END IF;
        SELECT role_id INTO l_role_id FROM sl_roles
        WHERE role_code = UPPER(TRIM(p_role))
          AND role_code IN ('OWNER', 'INSPECTOR', 'REVIEWER', 'SUPERVISOR');

        INSERT INTO sl_users (role_id, full_name, email, is_active, oracle_username)
        VALUES (l_role_id, TRIM(p_full_name), LOWER(TRIM(p_email)), p_active, l_username)
        RETURNING user_id INTO p_user_id;
        audit_event(NULL, 'USER', p_user_id, 'DEMO_USER_REGISTERED', NULL, l_username);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO sl_case_api_call;
            RAISE_APPLICATION_ERROR(-20105, 'Choose one of the four configured application roles.');
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sl_case_api_call;
            RAISE_APPLICATION_ERROR(-20107, 'That demo Oracle account or email is already registered.');
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END register_demo_user;

    PROCEDURE open_case(
        p_source_record_id IN VARCHAR2, p_owner_user_id IN NUMBER, p_case_id OUT NUMBER
    ) IS
        l_actor actor_record;
        l_violation_id sl_violations.violation_id%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('SUPERVISOR');
        require_demo_user(p_owner_user_id, 'OWNER');

        SELECT v.violation_id INTO l_violation_id
        FROM sl_violations v
        WHERE v.source_record_id = TRIM(p_source_record_id)
          AND v.source_system = 'NYC_DOB_BIS'
          AND EXISTS (
              SELECT 1 FROM sl_stg_dob_violations s
              WHERE s.processing_status = 'LOADED'
                AND TRIM(s.isn_dob_bis_viol) = v.source_record_id
          );

        INSERT INTO sl_cases (violation_id, owner_user_id, case_type)
        VALUES (l_violation_id, p_owner_user_id, 'DEMONSTRATION')
        RETURNING case_id INTO p_case_id;
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'CASE_OPENED', NULL, 'OPEN');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO sl_case_api_call;
            RAISE_APPLICATION_ERROR(-20103, 'Choose a source ID from the loaded NYC DOB import.');
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sl_case_api_call;
            RAISE_APPLICATION_ERROR(-20107, 'That violation already has an active case.');
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END open_case;

    PROCEDURE assign_staff(p_case_id IN NUMBER, p_user_id IN NUMBER, p_assignment_type IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_kind VARCHAR2(32767) := UPPER(TRIM(p_assignment_type));
        l_previous sl_assignments.assigned_user_id%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('SUPERVISOR');
        IF l_kind IS NULL OR l_kind NOT IN ('INSPECTOR', 'REVIEWER') THEN
            RAISE_APPLICATION_ERROR(-20105, 'Choose INSPECTOR or REVIEWER.');
        END IF;
        l_case := lock_case(p_case_id);

        IF l_kind = 'REVIEWER' THEN
            require_status(l_case, 'UNDER_REVIEW');
            IF p_user_id = l_case.reporting_inspector_id THEN
                RAISE_APPLICATION_ERROR(-20108, 'The reporting inspector cannot review their own finding.');
            END IF;
        ELSIF l_case.status NOT IN (
            'OPEN', 'ASSIGNED', 'AWAITING_OWNER', 'UNDER_REVIEW',
            'CORRECTION_REQUIRED', 'VERIFICATION_PENDING'
        ) THEN
            RAISE_APPLICATION_ERROR(-20104, 'Inspector assignment requires an active case.');
        END IF;

        require_demo_user(p_user_id, l_kind);

        SELECT MAX(assigned_user_id) INTO l_previous
        FROM sl_assignments
        WHERE case_id = p_case_id AND assignment_type = l_kind AND ended_at IS NULL;

        IF l_previous = p_user_id THEN
            RETURN;
        END IF;

        UPDATE sl_assignments SET ended_at = CAST(SYSTIMESTAMP AS TIMESTAMP)
        WHERE case_id = p_case_id AND assignment_type = l_kind AND ended_at IS NULL;

        INSERT INTO sl_assignments (case_id, assigned_user_id, assigned_by_user_id, assignment_type)
        VALUES (p_case_id, p_user_id, l_actor.user_id, l_kind);
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'ASSIGN_' || l_kind,
                    TO_CHAR(l_previous), TO_CHAR(p_user_id));
        IF l_case.status = 'OPEN' THEN
            move_case(l_case, 'ASSIGNED', l_actor.user_id);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END assign_staff;

    PROCEDURE record_finding(p_case_id IN NUMBER, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('INSPECTOR');
        l_case := lock_case(p_case_id);
        require_assignment(p_case_id, l_actor);
        require_status(l_case, 'ASSIGNED');
        require_text(p_reason, 'Finding reason');
        IF l_case.reporting_inspector_id IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20104, 'The original finding is recorded. Use finding verification.');
        END IF;

        UPDATE sl_cases SET reporting_inspector_id = l_actor.user_id WHERE case_id = p_case_id;
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'FINDING_RECORDED', NULL, NULL, p_reason);
        move_case(l_case, 'AWAITING_OWNER', l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END record_finding;

    PROCEDURE verify_finding(p_case_id IN NUMBER, p_result IN VARCHAR2, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_result VARCHAR2(32767) := UPPER(TRIM(p_result));
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('INSPECTOR');
        l_case := lock_case(p_case_id);
        require_assignment(p_case_id, l_actor);
        require_status(l_case, 'ASSIGNED');
        require_text(p_reason, 'Verification reason');
        IF l_case.reporting_inspector_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20104, 'Record the original finding before verifying it.');
        END IF;
        IF l_result IS NULL OR l_result NOT IN ('SUPPORTED', 'NOT_SUPPORTED') THEN
            RAISE_APPLICATION_ERROR(-20105, 'Choose SUPPORTED or NOT_SUPPORTED.');
        END IF;

        audit_event(l_actor.user_id, 'CASE', p_case_id, 'FINDING_VERIFIED', NULL, l_result, p_reason);
        move_case(l_case, 'UNDER_REVIEW', l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END verify_finding;

    PROCEDURE respond_as_owner(p_case_id IN NUMBER, p_response IN VARCHAR2, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_response VARCHAR2(32767) := UPPER(TRIM(p_response));
        l_next sl_cases.status%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('OWNER');
        l_case := lock_case(p_case_id);
        require_owner(l_case, l_actor);
        require_status(l_case, 'AWAITING_OWNER');
        require_text(p_reason, 'Owner response');
        CASE l_response
            WHEN 'DISPUTE' THEN l_next := 'UNDER_REVIEW';
            WHEN 'ACCEPT' THEN l_next := 'CORRECTION_REQUIRED';
            ELSE RAISE_APPLICATION_ERROR(-20105, 'Choose DISPUTE or ACCEPT.');
        END CASE;

        INSERT INTO sl_owner_responses (case_id, owner_user_id, response_type, response_text)
        VALUES (p_case_id, l_actor.user_id, l_response, p_reason);
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'OWNER_RESPONSE', NULL, l_response, p_reason);
        move_case(l_case, l_next, l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END respond_as_owner;

    PROCEDURE add_owner_evidence(
        p_case_id IN NUMBER, p_evidence_type IN VARCHAR2, p_file_reference IN VARCHAR2,
        p_explanation IN VARCHAR2 DEFAULT NULL
    ) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_evidence_id sl_evidence.evidence_id%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('OWNER');
        l_case := lock_case(p_case_id);
        require_owner(l_case, l_actor);
        IF l_case.status NOT IN ('AWAITING_OWNER', 'UNDER_REVIEW',
                                 'CORRECTION_REQUIRED', 'VERIFICATION_PENDING')
           AND NOT (l_case.status = 'ASSIGNED' AND l_case.reporting_inspector_id IS NOT NULL) THEN
            RAISE_APPLICATION_ERROR(-20104, 'Evidence can be added once a finding exists and the case is active.');
        END IF;
        require_text(p_evidence_type, 'Evidence type');
        require_text(p_file_reference, 'Evidence reference');

        INSERT INTO sl_evidence (case_id, uploaded_by_user_id, evidence_type, file_reference, explanation)
        VALUES (p_case_id, l_actor.user_id, TRIM(p_evidence_type), TRIM(p_file_reference), p_explanation)
        RETURNING evidence_id INTO l_evidence_id;
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'EVIDENCE_ADDED', NULL, TO_CHAR(l_evidence_id));
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END add_owner_evidence;

    PROCEDURE review_dispute(p_case_id IN NUMBER, p_decision IN VARCHAR2, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_decision VARCHAR2(32767) := UPPER(TRIM(p_decision));
        l_next sl_cases.status%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('REVIEWER');
        l_case := lock_case(p_case_id);
        require_status(l_case, 'UNDER_REVIEW');
        IF l_case.reporting_inspector_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20104, 'An original finding is required for review.');
        END IF;
        IF l_actor.user_id = l_case.reporting_inspector_id THEN
            RAISE_APPLICATION_ERROR(-20108, 'The reporting inspector cannot review their own finding.');
        END IF;
        require_assignment(p_case_id, l_actor);
        require_text(p_reason, 'Review decision reason');
        CASE l_decision
            WHEN 'CONFIRM' THEN l_next := 'CORRECTION_REQUIRED';
            WHEN 'WITHDRAW' THEN l_next := 'WITHDRAWN';
            WHEN 'MORE_EVIDENCE' THEN l_next := 'ASSIGNED';
            ELSE RAISE_APPLICATION_ERROR(-20105, 'Choose CONFIRM, WITHDRAW, or MORE_EVIDENCE.');
        END CASE;

        INSERT INTO sl_reviews (case_id, reviewer_user_id, decision, justification)
        VALUES (p_case_id, l_actor.user_id, l_decision, p_reason);
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'DISPUTE_REVIEWED', NULL, l_decision, p_reason);
        move_case(l_case, l_next, l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END review_dispute;

    PROCEDURE report_correction(p_case_id IN NUMBER, p_description IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_action_id sl_corrective_actions.action_id%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('OWNER');
        l_case := lock_case(p_case_id);
        require_owner(l_case, l_actor);
        require_status(l_case, 'CORRECTION_REQUIRED');
        require_text(p_description, 'Correction description');

        INSERT INTO sl_corrective_actions (case_id, action_description, action_status, reported_by_user_id)
        VALUES (p_case_id, p_description, 'REPORTED', l_actor.user_id)
        RETURNING action_id INTO l_action_id;
        INSERT INTO sl_owner_responses (case_id, owner_user_id, response_type, response_text)
        VALUES (p_case_id, l_actor.user_id, 'CORRECTION_UPDATE', p_description);
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'CORRECTION_REPORTED',
                    NULL, TO_CHAR(l_action_id), p_description);
        move_case(l_case, 'VERIFICATION_PENDING', l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END report_correction;

    PROCEDURE verify_correction(p_case_id IN NUMBER, p_result IN VARCHAR2, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_result VARCHAR2(32767) := UPPER(TRIM(p_result));
        l_next sl_cases.status%TYPE;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('INSPECTOR');
        l_case := lock_case(p_case_id);
        require_assignment(p_case_id, l_actor);
        require_status(l_case, 'VERIFICATION_PENDING');
        require_text(p_reason, 'Correction verification reason');
        CASE l_result
            WHEN 'VERIFIED' THEN l_next := 'RESOLVED';
            WHEN 'REJECTED' THEN l_next := 'CORRECTION_REQUIRED';
            ELSE RAISE_APPLICATION_ERROR(-20105, 'Choose VERIFIED or REJECTED.');
        END CASE;

        UPDATE sl_corrective_actions
        SET action_status = l_result, verified_by_user_id = l_actor.user_id
        WHERE case_id = p_case_id AND action_status = 'REPORTED';
        IF SQL%ROWCOUNT <> 1 THEN
            RAISE_APPLICATION_ERROR(-20104, 'The case must have exactly one reported correction.');
        END IF;

        audit_event(l_actor.user_id, 'CASE', p_case_id, 'CORRECTION_VERIFIED', 'REPORTED', l_result, p_reason);
        move_case(l_case, l_next, l_actor.user_id);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END verify_correction;

    PROCEDURE session_profile(p_user_id OUT NUMBER, p_role OUT VARCHAR2) IS
        l_actor actor_record := actor();
    BEGIN
        p_user_id := l_actor.user_id;
        p_role := l_actor.role_code;
    END session_profile;

    PROCEDURE list_cases(p_cases OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
    BEGIN
        OPEN p_cases FOR
            SELECT case_id, status, opened_at, response_deadline, closed_at
            FROM sl_v_session_cases
            ORDER BY opened_at DESC, case_id DESC
            FETCH FIRST 100 ROWS ONLY;
    END list_cases;

    PROCEDURE list_case_summaries(p_cases OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
    BEGIN
        OPEN p_cases FOR
            SELECT s.case_id, s.status, s.opened_at, s.response_deadline,
                   v.source_record_id, v.violation_type_code
            FROM sl_v_session_cases s
            JOIN sl_cases c ON c.case_id = s.case_id
            JOIN sl_violations v ON v.violation_id = c.violation_id
            ORDER BY s.opened_at DESC, s.case_id DESC
            FETCH FIRST 100 ROWS ONLY;
    END list_case_summaries;

    PROCEDURE case_staff_options(p_role IN VARCHAR2, p_users OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor('SUPERVISOR');
    BEGIN
        IF p_role IS NULL OR p_role NOT IN ('OWNER', 'INSPECTOR', 'REVIEWER') THEN
            RAISE_APPLICATION_ERROR(-20105, 'Choose an eligible case role.');
        END IF;
        OPEN p_users FOR
            SELECT u.user_id, u.full_name
            FROM sl_users u JOIN sl_roles r ON r.role_id = u.role_id
            WHERE u.is_active = 'Y' AND u.oracle_username IS NOT NULL AND r.role_code = p_role
            ORDER BY u.full_name, u.user_id;
    END case_staff_options;

    PROCEDURE dashboard_summary(
        p_violation_count OUT NUMBER, p_case_count OUT NUMBER,
        p_types OUT SYS_REFCURSOR, p_monthly OUT SYS_REFCURSOR
    ) IS
        l_actor actor_record := actor();
    BEGIN
        SELECT COUNT(*) INTO p_violation_count FROM sl_violations;
        SELECT COUNT(*) INTO p_case_count FROM sl_v_session_cases;
        OPEN p_types FOR
            SELECT violation_type_code, violation_count FROM sl_v_violation_types
            ORDER BY violation_count DESC, violation_type_code FETCH FIRST 7 ROWS ONLY;
        OPEN p_monthly FOR
            SELECT TO_CHAR(month_start, 'YYYY-MM'), violation_count FROM sl_v_monthly_violations
            ORDER BY month_start DESC FETCH FIRST 12 ROWS ONLY;
    END dashboard_summary;

    PROCEDURE report_analytics(
        p_summary OUT SYS_REFCURSOR, p_types OUT SYS_REFCURSOR,
        p_boroughs OUT SYS_REFCURSOR, p_monthly OUT SYS_REFCURSOR
    ) IS
        l_actor actor_record := actor();
    BEGIN
        OPEN p_summary FOR
            SELECT COUNT(*), COUNT(issue_date), MIN(issue_date), MAX(issue_date)
            FROM sl_violations;
        OPEN p_types FOR
            SELECT violation_type_code, violation_count FROM sl_v_violation_types
            ORDER BY violation_count DESC, violation_type_code;
        OPEN p_boroughs FOR
            SELECT COALESCE(TRIM(p.borough), 'Unknown'), COUNT(*)
            FROM sl_violations v LEFT JOIN sl_properties p ON p.property_id = v.property_id
            GROUP BY COALESCE(TRIM(p.borough), 'Unknown')
            ORDER BY 2 DESC, 1;
        OPEN p_monthly FOR
            SELECT month_start, violation_count FROM sl_v_monthly_violations
            ORDER BY month_start;
    END report_analytics;

    PROCEDURE report_questions(
        p_properties OUT SYS_REFCURSOR, p_type_years OUT SYS_REFCURSOR,
        p_durations OUT SYS_REFCURSOR, p_date_quality OUT SYS_REFCURSOR,
        p_open_cases OUT SYS_REFCURSOR, p_outcomes OUT SYS_REFCURSOR
    ) IS
        l_actor actor_record := actor();
        l_today DATE := TRUNC(SYSDATE);
        l_now TIMESTAMP := CAST(SYSTIMESTAMP AS TIMESTAMP);
    BEGIN
        OPEN p_properties FOR
            SELECT p.nyc_bin, p.house_number, p.street, COUNT(*) AS violation_count
            FROM sl_violations v JOIN sl_properties p ON p.property_id = v.property_id
            WHERE v.source_system = 'NYC_DOB_BIS' AND p.nyc_bin IS NOT NULL
            GROUP BY p.property_id, p.nyc_bin, p.house_number, p.street
            ORDER BY violation_count DESC, p.nyc_bin
            FETCH FIRST 10 ROWS ONLY;

        OPEN p_type_years FOR
            SELECT EXTRACT(YEAR FROM issue_date) AS issue_year,
                   COALESCE(violation_type_code, 'UNKNOWN') AS type_code, COUNT(*) AS violation_count
            FROM sl_violations
            WHERE source_system = 'NYC_DOB_BIS' AND issue_date IS NOT NULL
            GROUP BY EXTRACT(YEAR FROM issue_date), COALESCE(violation_type_code, 'UNKNOWN')
            ORDER BY issue_year DESC, violation_count DESC, type_code;

        OPEN p_durations FOR
            SELECT source_record_id, issue_date, disposition_date,
                   TRUNC(disposition_date) - TRUNC(issue_date) AS elapsed_days
            FROM sl_violations
            WHERE source_system = 'NYC_DOB_BIS' AND issue_date >= DATE '1900-01-01'
              AND TRUNC(disposition_date) BETWEEN TRUNC(issue_date) AND l_today
            ORDER BY elapsed_days DESC, source_record_id
            FETCH FIRST 10 ROWS ONLY;

        OPEN p_date_quality FOR
            SELECT COUNT(CASE WHEN disposition_date IS NULL THEN 1 END),
                   COUNT(CASE WHEN disposition_date IS NOT NULL
                       AND (issue_date IS NULL OR issue_date < DATE '1900-01-01'
                       OR TRUNC(disposition_date) < TRUNC(issue_date)
                       OR TRUNC(disposition_date) > l_today) THEN 1 END)
            FROM sl_violations
            WHERE source_system = 'NYC_DOB_BIS';

        OPEN p_open_cases FOR
            SELECT case_id, status, response_deadline,
                   CASE WHEN status IN ('AWAITING_OWNER', 'CORRECTION_REQUIRED')
                             AND response_deadline < l_now THEN 'Y' ELSE 'N' END AS overdue
            FROM sl_v_session_cases
            WHERE closed_at IS NULL
            ORDER BY overdue DESC, response_deadline NULLS LAST, case_id;

        OPEN p_outcomes FOR
            SELECT COUNT(CASE WHEN s.status = 'WITHDRAWN' AND EXISTS (
                       SELECT 1 FROM sl_reviews r WHERE r.case_id = s.case_id
                       AND r.decision = 'WITHDRAW') THEN 1 END),
                   COUNT(CASE WHEN s.status = 'RESOLVED' AND EXISTS (
                       SELECT 1 FROM sl_reviews r WHERE r.case_id = s.case_id
                       AND r.decision = 'CONFIRM') AND EXISTS (
                       SELECT 1 FROM sl_corrective_actions a WHERE a.case_id = s.case_id
                       AND a.action_status = 'VERIFIED' AND a.verified_at IS NOT NULL
                       AND a.verified_by_user_id IS NOT NULL) THEN 1 END)
            FROM sl_v_session_cases s;
    END report_questions;

    PROCEDURE report_prediction(p_results OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
        c_cutoff CONSTANT DATE := DATE '1988-01-01';
        c_test_end CONSTANT DATE := DATE '1989-01-01';
        c_snapshot CONSTANT DATE := DATE '2026-11-27';
        c_min_type_rows CONSTANT PLS_INTEGER := 20;
    BEGIN
        OPEN p_results FOR
            WITH clean AS (
                SELECT TRUNC(issue_date) AS issued, TRUNC(disposition_date) AS disposed,
                       UPPER(TRIM(violation_type_code)) AS type_code,
                       TRUNC(disposition_date) - TRUNC(issue_date) AS duration_days
                FROM sl_violations
                WHERE source_system = 'NYC_DOB_BIS' AND issue_date >= DATE '1900-01-01'
                  AND TRUNC(disposition_date) BETWEEN TRUNC(issue_date) AND c_snapshot
            ), training AS (
                SELECT type_code, duration_days FROM clean
                WHERE issued < c_cutoff AND disposed < c_cutoff
            ), overall AS (
                SELECT COUNT(*) AS training_rows, MEDIAN(duration_days) AS median_days FROM training
            ), type_stats AS (
                SELECT type_code, COUNT(*) AS type_rows, MEDIAN(duration_days) AS median_days
                FROM training WHERE type_code IS NOT NULL
                GROUP BY type_code
            ), scored AS (
                SELECT COUNT(c.duration_days) AS test_rows,
                       AVG(ABS(c.duration_days - o.median_days)) AS overall_mae,
                       AVG(ABS(c.duration_days - COALESCE(t.median_days, o.median_days))) AS type_mae
                FROM clean c CROSS JOIN overall o
                LEFT JOIN type_stats t ON t.type_code = c.type_code AND t.type_rows >= c_min_type_rows
                WHERE c.issued >= c_cutoff AND c.issued < c_test_end
            )
            SELECT o.training_rows, s.test_rows, s.overall_mae, s.type_mae,
                   t.type_code, t.type_rows,
                   CASE WHEN t.type_rows >= c_min_type_rows THEN t.median_days ELSE o.median_days END AS estimate_days,
                   CASE WHEN t.type_rows >= c_min_type_rows THEN t.type_rows ELSE o.training_rows END AS support_rows,
                   CASE WHEN t.type_rows >= c_min_type_rows THEN 'TYPE' ELSE 'OVERALL' END AS estimate_method,
                   c_min_type_rows AS min_type_rows
            FROM overall o CROSS JOIN scored s
            LEFT JOIN type_stats t ON 1 = 1
            ORDER BY t.type_code;
    END report_prediction;

    PROCEDURE ask_historical(p_topic IN VARCHAR2, p_answer OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
    BEGIN
        CASE p_topic
            WHEN 'TOTAL' THEN
                OPEN p_answer FOR
                    SELECT 'Total' AS label, COALESCE(SUM(violation_count), 0) AS amount
                    FROM sl_v_violation_types;
            WHEN 'BUILDINGS' THEN
                OPEN p_answer FOR
                    SELECT nyc_bin AS label, violation_count AS amount
                    FROM sl_v_historical_buildings
                    ORDER BY amount DESC, label FETCH FIRST 5 ROWS ONLY;
            WHEN 'TYPES' THEN
                OPEN p_answer FOR
                    SELECT violation_type_code AS label, violation_count AS amount
                    FROM sl_v_violation_types
                    ORDER BY amount DESC, label FETCH FIRST 5 ROWS ONLY;
            WHEN 'BOROUGH' THEN
                OPEN p_answer FOR
                    SELECT borough_code AS label, violation_count AS amount
                    FROM sl_v_historical_boroughs WHERE borough_code IN ('1','2','3','4','5')
                    ORDER BY amount DESC FETCH FIRST 1 ROW WITH TIES;
            WHEN 'FINDINGS' THEN
                OPEN p_answer FOR
                    WITH type_leader AS (
                        SELECT violation_type_code AS label, violation_count AS amount
                        FROM sl_v_violation_types
                        ORDER BY amount DESC, label FETCH FIRST 1 ROW ONLY
                    ), borough_leader AS (
                        SELECT borough_code AS label, violation_count AS amount
                        FROM sl_v_historical_boroughs WHERE borough_code IN ('1','2','3','4','5')
                        ORDER BY amount DESC, label FETCH FIRST 1 ROW ONLY
                    ), peak_year AS (
                        SELECT TO_CHAR(month_start, 'YYYY') AS label, SUM(violation_count) AS amount
                        FROM sl_v_monthly_violations GROUP BY TO_CHAR(month_start, 'YYYY')
                        ORDER BY amount DESC, label FETCH FIRST 1 ROW ONLY
                    ), totals AS (
                        SELECT SUM(violation_count) AS total FROM sl_v_violation_types
                    )
                    SELECT 1 AS position, 'TYPE' AS metric, t.label, t.amount, a.total
                    FROM type_leader t CROSS JOIN totals a
                    UNION ALL
                    SELECT 2, 'BOROUGH', b.label, b.amount, a.total
                    FROM borough_leader b CROSS JOIN totals a
                    UNION ALL
                    SELECT 3, 'YEAR', y.label, y.amount, a.total
                    FROM peak_year y CROSS JOIN totals a
                    ORDER BY 1;
            ELSE
                RAISE_APPLICATION_ERROR(-20105, 'Unsupported historical reporting topic.');
        END CASE;
    END ask_historical;

    PROCEDURE extend_deadline(p_case_id IN NUMBER, p_days IN NUMBER, p_reason IN VARCHAR2) IS
        l_actor actor_record;
        l_case sl_cases%ROWTYPE;
        l_new_deadline TIMESTAMP;
    BEGIN
        SAVEPOINT sl_case_api_call;
        l_actor := actor('SUPERVISOR');
        l_case := lock_case(p_case_id);
        IF l_case.status NOT IN ('AWAITING_OWNER', 'CORRECTION_REQUIRED')
           OR l_case.response_deadline IS NULL THEN
            RAISE_APPLICATION_ERROR(-20104, 'An owner-action deadline is required.');
        END IF;
        require_text(p_reason, 'Deadline extension reason');
        IF p_days IS NULL OR p_days <> TRUNC(p_days) OR p_days NOT BETWEEN 1 AND 30 THEN
            RAISE_APPLICATION_ERROR(-20105, 'Choose a whole number of days from 1 to 30.');
        END IF;

        l_new_deadline := GREATEST(l_case.response_deadline, CAST(SYSTIMESTAMP AS TIMESTAMP))
                          + NUMTODSINTERVAL(p_days, 'DAY');
        UPDATE sl_cases SET response_deadline = l_new_deadline WHERE case_id = p_case_id;
        audit_event(l_actor.user_id, 'CASE', p_case_id, 'DEADLINE_EXTENDED',
                    TO_CHAR(l_case.response_deadline, 'YYYY-MM-DD HH24:MI:SS'),
                    TO_CHAR(l_new_deadline, 'YYYY-MM-DD HH24:MI:SS'), p_reason);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sl_case_api_call;
            RAISE;
    END extend_deadline;

    PROCEDURE read_case(p_case_id IN NUMBER, p_status OUT VARCHAR2) IS
        l_actor actor_record := actor();
    BEGIN
        SELECT status INTO p_status
        FROM sl_v_session_cases
        WHERE case_id = p_case_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20102, 'This case is unavailable to your demo identity.');
    END read_case;

    PROCEDURE case_details(p_case_id IN NUMBER, p_details OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
        l_status sl_cases.status%TYPE;
    BEGIN
        read_case(p_case_id, l_status);
        OPEN p_details FOR
            SELECT s.case_id, s.status, s.opened_at, s.response_deadline, s.closed_at,
                   v.source_record_id, v.violation_number, v.violation_type_code,
                   v.description, v.issue_date, p.house_number, p.street, p.borough, p.nyc_bin,
                   CASE WHEN c.reporting_inspector_id IS NULL THEN 0 ELSE 1 END AS has_finding,
                   CASE WHEN c.reporting_inspector_id = l_actor.user_id THEN 1 ELSE 0 END AS is_reporter,
                   CASE WHEN l_actor.role_code = 'SUPERVISOR' THEN c.reporting_inspector_id END AS reporter_id,
                   (SELECT u.full_name FROM sl_assignments a JOIN sl_users u ON u.user_id = a.assigned_user_id
                    WHERE a.case_id = s.case_id AND a.assignment_type = 'INSPECTOR'
                      AND (a.ended_at IS NULL OR a.ended_at = s.closed_at)
                    ORDER BY a.assigned_at DESC, a.assignment_id DESC FETCH FIRST 1 ROW ONLY) AS inspector_name,
                   (SELECT u.full_name FROM sl_assignments a JOIN sl_users u ON u.user_id = a.assigned_user_id
                    WHERE a.case_id = s.case_id AND a.assignment_type = 'REVIEWER'
                      AND (a.ended_at IS NULL OR a.ended_at = s.closed_at)
                    ORDER BY a.assigned_at DESC, a.assignment_id DESC FETCH FIRST 1 ROW ONLY) AS reviewer_name
            FROM sl_v_session_cases s
            JOIN sl_cases c ON c.case_id = s.case_id
            JOIN sl_violations v ON v.violation_id = c.violation_id
            LEFT JOIN sl_properties p ON p.property_id = v.property_id
            WHERE s.case_id = p_case_id;
    END case_details;

    FUNCTION case_status(p_case_id IN NUMBER) RETURN VARCHAR2 IS
        l_status sl_cases.status%TYPE;
    BEGIN
        read_case(p_case_id, l_status);
        RETURN l_status;
    END case_status;

    PROCEDURE case_history(p_case_id IN NUMBER, p_history OUT SYS_REFCURSOR) IS
        l_actor actor_record := actor();
        l_status sl_cases.status%TYPE;
    BEGIN
        read_case(p_case_id, l_status);
        OPEN p_history FOR
            SELECT event_time,
                   CASE WHEN l_actor.role_code = 'SUPERVISOR' THEN actor_user_id END AS actor_user_id,
                   action_name, old_value, new_value, justification
            FROM sl_audit_log
            WHERE entity_name = 'CASE' AND entity_id = p_case_id
              AND EXISTS (SELECT 1 FROM sl_v_session_cases s WHERE s.case_id = p_case_id)
              AND (l_actor.role_code = 'SUPERVISOR' OR action_name IN (
                  'CASE_OPENED', 'STATUS_CHANGED', 'FINDING_RECORDED', 'FINDING_VERIFIED',
                  'OWNER_RESPONSE', 'DISPUTE_REVIEWED', 'CORRECTION_REPORTED',
                  'CORRECTION_VERIFIED', 'DEADLINE_EXTENDED'
              ))
            ORDER BY event_time, audit_id;
    END case_history;

    PROCEDURE case_evidence(p_case_id IN NUMBER, p_evidence OUT SYS_REFCURSOR) IS
        l_status sl_cases.status%TYPE;
    BEGIN
        read_case(p_case_id, l_status);
        OPEN p_evidence FOR
            SELECT evidence_id, evidence_type, file_reference, explanation, submitted_at
            FROM sl_evidence
            WHERE case_id = p_case_id
              AND EXISTS (SELECT 1 FROM sl_v_session_cases s WHERE s.case_id = p_case_id)
            ORDER BY submitted_at, evidence_id;
    END case_evidence;
END sl_case_api;
/
SHOW ERRORS PACKAGE BODY sl_case_api
