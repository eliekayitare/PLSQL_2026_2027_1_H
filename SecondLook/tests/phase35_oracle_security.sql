-- Run as SECONDLOOK. Rollback-only authorization test with isolated mappings.
-- Real login and object privileges are checked separately under demo accounts.
SET SERVEROUTPUT ON

DECLARE
    l_source_a sl_violations.source_record_id%TYPE;
    l_source_b sl_violations.source_record_id%TYPE;
    l_summary_source sl_violations.source_record_id%TYPE;
    l_summary_type sl_violations.violation_type_code%TYPE;
    l_case_a NUMBER;
    l_case_b NUMBER;
    l_owner_a NUMBER;
    l_owner_b NUMBER;
    l_supervisor NUMBER;
    l_inspector NUMBER;
    l_unassigned NUMBER;
    l_actor NUMBER;
    l_role VARCHAR2(30);
    l_status VARCHAR2(30);
    l_count NUMBER;
    l_deadline TIMESTAMP;
    l_extended TIMESTAMP;
    l_cursor SYS_REFCURSOR;
    l_row_id NUMBER;
    l_opened TIMESTAMP;
    l_list_deadline TIMESTAMP;
    l_closed TIMESTAMP;
    l_violation_count NUMBER;
    l_case_count NUMBER;
    l_types SYS_REFCURSOR;
    l_monthly SYS_REFCURSOR;
    l_suffix VARCHAR2(32) := RAWTOHEX(SYS_GUID());
    l_login VARCHAR2(128) := SYS_CONTEXT('USERENV', 'SESSION_USER');
    l_previous_identifier VARCHAR2(64) := SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');

    FUNCTION fixture(p_role VARCHAR2, p_name VARCHAR2) RETURN NUMBER IS
        l_id NUMBER;
    BEGIN
        INSERT INTO sl_users (role_id, full_name, email, oracle_username)
        VALUES ((SELECT role_id FROM sl_roles WHERE role_code = p_role),
                'Temporary security ' || p_name,
                p_name || '-' || l_suffix || '@secondlook.invalid',
                'SL_DEMO_SMOKE_' || l_suffix || '_' || UPPER(p_name))
        RETURNING user_id INTO l_id;
        RETURN l_id;
    END;

    PROCEDURE as_fixture(p_actor NUMBER) IS
    BEGIN
        UPDATE sl_users SET oracle_username = 'SL_DEMO_SMOKE_' || l_suffix || '_' || TO_CHAR(user_id)
        WHERE oracle_username = l_login
          AND user_id IN (l_owner_a, l_owner_b, l_supervisor, l_inspector, l_unassigned);
        UPDATE sl_users SET oracle_username = l_login WHERE user_id = p_actor;
    END;

    PROCEDURE check_that(p_condition BOOLEAN, p_label VARCHAR2) IS
    BEGIN
        IF p_condition IS NULL OR NOT p_condition THEN
            RAISE_APPLICATION_ERROR(-20970, 'Failed: ' || p_label);
        END IF;
    END;

    PROCEDURE restore_identifier IS
    BEGIN
        IF l_previous_identifier IS NULL THEN
            DBMS_SESSION.CLEAR_IDENTIFIER;
        ELSE
            DBMS_SESSION.SET_IDENTIFIER(l_previous_identifier);
        END IF;
    END;
BEGIN
    SAVEPOINT sl_phase35_test;
    SELECT COUNT(*) INTO l_count FROM sl_users WHERE oracle_username = l_login;
    check_that(l_count = 0, 'administrator has no existing demo mapping');

    SELECT MIN(source_record_id), MAX(source_record_id) INTO l_source_a, l_source_b
    FROM (
        SELECT v.source_record_id
        FROM sl_violations v
        WHERE v.source_system = 'NYC_DOB_BIS'
          AND EXISTS (SELECT 1 FROM sl_stg_dob_violations s WHERE s.processing_status = 'LOADED'
                      AND TRIM(s.isn_dob_bis_viol) = v.source_record_id)
          AND NOT EXISTS (SELECT 1 FROM sl_cases c WHERE c.violation_id = v.violation_id AND c.closed_at IS NULL)
        ORDER BY v.violation_id FETCH FIRST 2 ROWS ONLY
    );
    check_that(l_source_a <> l_source_b, 'two eligible authentic source records');

    l_owner_a := fixture('OWNER', 'owner_a');
    l_owner_b := fixture('OWNER', 'owner_b');
    l_supervisor := fixture('SUPERVISOR', 'supervisor');
    l_inspector := fixture('INSPECTOR', 'inspector');
    l_unassigned := fixture('INSPECTOR', 'unassigned');

    as_fixture(l_supervisor);
    sl_case_api.open_case(l_source_a, l_owner_a, l_case_a);
    sl_case_api.open_case(l_source_b, l_owner_b, l_case_b);
    sl_case_api.assign_staff(l_case_a, l_inspector, 'INSPECTOR');
    BEGIN
        sl_case_api.extend_deadline(l_case_a, 3, 'Case has no owner deadline');
        RAISE_APPLICATION_ERROR(-20971, 'An invalid deadline transition succeeded.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20104 THEN RAISE; END IF;
    END;

    as_fixture(l_unassigned);
    BEGIN
        sl_case_api.record_finding(l_case_a, 'Unauthorized finding');
        RAISE_APPLICATION_ERROR(-20972, 'An unassigned inspector recorded a finding.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20106 THEN RAISE; END IF;
    END;

    as_fixture(l_inspector);
    sl_case_api.record_finding(l_case_a, 'Temporary authorized security test finding');
    check_that(sl_case_api.case_status(l_case_a) = 'AWAITING_OWNER', 'assigned finding');
    SELECT response_deadline INTO l_deadline FROM sl_cases WHERE case_id = l_case_a;

    as_fixture(l_owner_a);
    sl_case_api.add_owner_evidence(l_case_a, 'DEMO_NOTE', 'demo/phase35', NULL);
    sl_case_api.case_evidence(l_case_a, l_cursor);
    CLOSE l_cursor;
    sl_case_api.list_cases(l_cursor);
    FETCH l_cursor INTO l_row_id, l_status, l_opened, l_list_deadline, l_closed;
    check_that(l_cursor%FOUND AND l_row_id = l_case_a, 'owner list contains own case');
    FETCH l_cursor INTO l_row_id, l_status, l_opened, l_list_deadline, l_closed;
    check_that(l_cursor%NOTFOUND, 'owner list omits other cases');
    CLOSE l_cursor;

    sl_case_api.list_case_summaries(l_cursor);
    FETCH l_cursor INTO l_row_id, l_status, l_opened, l_list_deadline, l_summary_source, l_summary_type;
    check_that(l_cursor%FOUND AND l_row_id = l_case_a AND l_summary_source = l_source_a,
               'scoped summary includes the original source identifier');
    FETCH l_cursor INTO l_row_id, l_status, l_opened, l_list_deadline, l_summary_source, l_summary_type;
    check_that(l_cursor%NOTFOUND, 'enriched list omits other owners');
    CLOSE l_cursor;
    sl_case_api.case_details(l_case_a, l_cursor);
    check_that(l_cursor%ISOPEN, 'owner can open authorized case details');
    CLOSE l_cursor;

    sl_case_api.dashboard_summary(l_violation_count, l_case_count, l_types, l_monthly);
    check_that(l_violation_count > 0 AND l_case_count = 1, 'dashboard case count is scoped');
    CLOSE l_types;
    CLOSE l_monthly;

    DBMS_SESSION.SET_IDENTIFIER('SL_DEMO_SUP');
    sl_case_api.session_profile(l_actor, l_role);
    check_that(l_actor = l_owner_a AND l_role = 'OWNER', 'CLIENT_IDENTIFIER cannot change identity');
    BEGIN
        sl_case_api.assign_staff(l_case_a, l_inspector, 'INSPECTOR');
        RAISE_APPLICATION_ERROR(-20973, 'Owner assigned an inspector.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        sl_case_api.extend_deadline(l_case_a, 3, 'Unauthorized owner extension');
        RAISE_APPLICATION_ERROR(-20974, 'Owner extended their deadline.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;

    as_fixture(l_owner_b);
    BEGIN
        sl_case_api.case_details(l_case_a, l_cursor);
        RAISE_APPLICATION_ERROR(-20976, 'Owner opened another case details.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        sl_case_api.case_staff_options('INSPECTOR', l_cursor);
        RAISE_APPLICATION_ERROR(-20976, 'Owner opened supervisor lookup.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        l_status := sl_case_api.case_status(l_case_a);
        RAISE_APPLICATION_ERROR(-20975, 'Owner read another case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        sl_case_api.case_evidence(l_case_a, l_cursor);
        RAISE_APPLICATION_ERROR(-20976, 'Owner read another case evidence.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        sl_case_api.add_owner_evidence(l_case_a, 'DEMO_NOTE', 'demo/unauthorized', NULL);
        RAISE_APPLICATION_ERROR(-20977, 'Owner added evidence to another case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    BEGIN
        sl_case_api.case_history(l_case_a, l_cursor);
        RAISE_APPLICATION_ERROR(-20978, 'Owner read another case audit history.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;

    as_fixture(l_supervisor);
    BEGIN
        sl_case_api.extend_deadline(l_case_a, 3, CHR(9));
        RAISE_APPLICATION_ERROR(-20979, 'A deadline extension without a reason succeeded.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20105 THEN RAISE; END IF;
    END;
    sl_case_api.extend_deadline(l_case_a, 3, 'Documented temporary extension');
    SELECT response_deadline INTO l_extended FROM sl_cases WHERE case_id = l_case_a;
    check_that(l_extended = l_deadline + INTERVAL '3' DAY, 'authorized extension changed the deadline');
    SELECT COUNT(*) INTO l_count FROM sl_audit_log
    WHERE entity_name = 'CASE' AND entity_id = l_case_a AND actor_user_id = l_supervisor
      AND action_name = 'DEADLINE_EXTENDED' AND old_value IS NOT NULL AND new_value IS NOT NULL
      AND justification = 'Documented temporary extension';
    check_that(l_count = 1, 'extension audit actor, times and reason');

    DECLARE
        l_summary SYS_REFCURSOR;
        l_boroughs SYS_REFCURSOR;
        l_total NUMBER;
        l_dated NUMBER;
        l_expected_total NUMBER;
        l_expected_dated NUMBER;
        l_first DATE;
        l_last DATE;
        l_month DATE;
        l_label VARCHAR2(100);
        l_rows NUMBER;
        l_sum NUMBER := 0;
    BEGIN
        sl_case_api.report_analytics(l_summary, l_types, l_boroughs, l_monthly);
        FETCH l_summary INTO l_total, l_dated, l_first, l_last;
        CLOSE l_summary;
        SELECT COUNT(*), COUNT(issue_date) INTO l_expected_total, l_expected_dated FROM sl_violations;
        check_that(l_total = l_expected_total AND l_dated = l_expected_dated, 'report totals');

        LOOP
            FETCH l_types INTO l_label, l_rows;
            EXIT WHEN l_types%NOTFOUND;
            l_sum := l_sum + l_rows;
        END LOOP;
        CLOSE l_types;
        check_that(l_sum = l_total, 'type counts reconcile');

        l_sum := 0;
        LOOP
            FETCH l_boroughs INTO l_label, l_rows;
            EXIT WHEN l_boroughs%NOTFOUND;
            l_sum := l_sum + l_rows;
        END LOOP;
        CLOSE l_boroughs;
        check_that(l_sum = l_total, 'borough counts reconcile');

        l_sum := 0;
        LOOP
            FETCH l_monthly INTO l_month, l_rows;
            EXIT WHEN l_monthly%NOTFOUND;
            l_sum := l_sum + l_rows;
        END LOOP;
        CLOSE l_monthly;
        check_that(l_sum = l_dated, 'monthly counts reconcile');
        DBMS_OUTPUT.PUT_LINE('PASS: historical report totals reconcile.');
    END;

    DECLARE
        l_properties SYS_REFCURSOR;
        l_type_years SYS_REFCURSOR;
        l_durations SYS_REFCURSOR;
        l_date_quality SYS_REFCURSOR;
        l_open_cases SYS_REFCURSOR;
        l_outcomes SYS_REFCURSOR;
        l_overdue CHAR(1);
        l_withdrawn NUMBER;
        l_corrected NUMBER;
    BEGIN
        as_fixture(l_owner_a);
        sl_case_api.report_questions(l_properties, l_type_years, l_durations,
                                     l_date_quality, l_open_cases, l_outcomes);
        FETCH l_open_cases INTO l_row_id, l_status, l_list_deadline, l_overdue;
        check_that(l_open_cases%FOUND AND l_row_id = l_case_a AND l_status = 'AWAITING_OWNER'
                   AND l_list_deadline = l_extended AND l_overdue = 'N',
                   'case report shows the owner case and current deadline');
        FETCH l_open_cases INTO l_row_id, l_status, l_list_deadline, l_overdue;
        check_that(l_open_cases%NOTFOUND, 'case report omits other owners');
        FETCH l_outcomes INTO l_withdrawn, l_corrected;
        check_that(l_withdrawn = 0 AND l_corrected = 0, 'outcome totals are scoped to the owner');
        CLOSE l_properties;
        CLOSE l_type_years;
        CLOSE l_durations;
        CLOSE l_date_quality;
        CLOSE l_open_cases;
        CLOSE l_outcomes;
        DBMS_OUTPUT.PUT_LINE('PASS: proposal case reports enforce Oracle session scope.');
    END;

    DECLARE
        l_answer SYS_REFCURSOR;
        l_label VARCHAR2(100);
        l_metric VARCHAR2(10);
        l_amount NUMBER;
        l_maximum NUMBER;
        l_position NUMBER;
        l_total NUMBER;
    BEGIN
        sl_case_api.ask_historical('TOTAL', l_answer);
        FETCH l_answer INTO l_label, l_amount;
        CLOSE l_answer;
        SELECT COUNT(*) INTO l_total FROM sl_violations WHERE source_system = 'NYC_DOB_BIS';
        check_that(l_amount = l_total, 'Ask total matches imported NYC records');
        DBMS_OUTPUT.PUT_LINE('Ask total: ' || l_amount);

        FOR topic IN (
            SELECT 'BUILDINGS' AS topic, MAX(violation_count) AS expected
            FROM sl_v_historical_buildings
            UNION ALL
            SELECT 'TYPES', MAX(violation_count) FROM sl_v_violation_types
            UNION ALL
            SELECT 'BOROUGH', MAX(violation_count) FROM sl_v_historical_boroughs
            WHERE borough_code IN ('1','2','3','4','5')
        ) LOOP
            sl_case_api.ask_historical(topic.topic, l_answer);
            FETCH l_answer INTO l_label, l_amount;
            check_that(l_answer%FOUND AND l_amount = topic.expected, 'Ask ranking ' || topic.topic);
            CLOSE l_answer;
            DBMS_OUTPUT.PUT_LINE('Ask ' || topic.topic || ': ' || l_label || ' = ' || l_amount);
        END LOOP;

        sl_case_api.ask_historical('FINDINGS', l_answer);
        FOR i IN 1..3 LOOP
            FETCH l_answer INTO l_position, l_metric, l_label, l_amount, l_maximum;
            check_that(l_answer%FOUND AND l_position = i AND l_maximum = l_total, 'Ask findings');
            DBMS_OUTPUT.PUT_LINE('Ask finding ' || l_metric || ': ' || l_label || ' = ' || l_amount);
        END LOOP;
        FETCH l_answer INTO l_position, l_metric, l_label, l_amount, l_maximum;
        check_that(l_answer%NOTFOUND, 'Ask findings contain only three rows');
        CLOSE l_answer;

        BEGIN
            sl_case_api.ask_historical('CASE_HISTORY', l_answer);
            RAISE_APPLICATION_ERROR(-20980, 'Unsupported Ask topic was accepted.');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE <> -20105 THEN RAISE; END IF;
        END;
        DBMS_OUTPUT.PUT_LINE('PASS: Ask topics are read-only historical answers.');
    END;

    DECLARE
        l_results SYS_REFCURSOR;
        l_training NUMBER;
        l_test NUMBER;
        l_overall_mae NUMBER;
        l_type_mae NUMBER;
        l_type VARCHAR2(40);
        l_type_rows NUMBER;
        l_days NUMBER;
        l_support NUMBER;
        l_method VARCHAR2(10);
        l_minimum NUMBER;
        l_saw_type BOOLEAN := FALSE;
        l_saw_fallback BOOLEAN := FALSE;
    BEGIN
        sl_case_api.report_prediction(l_results);
        LOOP
            FETCH l_results INTO l_training, l_test, l_overall_mae, l_type_mae,
                 l_type, l_type_rows, l_days, l_support, l_method, l_minimum;
            EXIT WHEN l_results%NOTFOUND;
            check_that(l_training = 616 AND l_test = 18388 AND
                       ROUND(l_overall_mae, 2) = 1466.89 AND ROUND(l_type_mae, 2) = 1437.82,
                       'prediction matches the reconciled 1988 evaluation');
            check_that(l_days IS NOT NULL AND l_days >= 0, 'prediction uses nonnegative durations');
            IF l_method = 'TYPE' THEN
                check_that(l_support = l_type_rows AND l_type_rows >= l_minimum, 'type estimate support');
                l_saw_type := TRUE;
            ELSE
                check_that(l_method = 'OVERALL' AND l_support = l_training AND
                           l_type_rows < l_minimum, 'overall estimate fallback support');
                l_saw_fallback := TRUE;
            END IF;
            DBMS_OUTPUT.PUT_LINE('Prediction ' || l_type || ': ' || l_days || ' days, ' ||
                                 l_support || ' training rows, ' || l_method);
        END LOOP;
        CLOSE l_results;
        check_that(l_saw_type AND l_saw_fallback, 'prediction exposes both estimate methods');
        DBMS_OUTPUT.PUT_LINE('PASS: live prediction scores and estimates.');
    END;

    restore_identifier;
    ROLLBACK TO sl_phase35_test;
    DBMS_OUTPUT.PUT_LINE('PASS: Oracle case scope, spoof resistance, permissions, extensions and audit.');
EXCEPTION
    WHEN OTHERS THEN
        restore_identifier;
        ROLLBACK TO sl_phase35_test;
        RAISE;
END;
/
