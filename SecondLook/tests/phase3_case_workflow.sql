-- Run from the SECONDLOOK PDB schema in SQL*Plus after enrollment.
-- CONNECT prompts for each dedicated account password. Paste no passwords here.
-- This integration test commits demonstration case history and never writes source rows.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET SERVEROUTPUT ON
SET VERIFY OFF

COLUMN supervisor_id NEW_VALUE supervisor_id
COLUMN owner_id NEW_VALUE owner_id
COLUMN owner_b_id NEW_VALUE owner_b_id
COLUMN inspector_id NEW_VALUE inspector_id
COLUMN reviewer_id NEW_VALUE reviewer_id
COLUMN inactive_id NEW_VALUE inactive_id
COLUMN source_a NEW_VALUE source_a
COLUMN source_b NEW_VALUE source_b
COLUMN source_count NEW_VALUE source_count

SELECT MAX(CASE WHEN oracle_username = 'SL_DEMO_SUP' THEN user_id END) AS supervisor_id,
       MAX(CASE WHEN oracle_username = 'SL_DEMO_OWNER' THEN user_id END) AS owner_id,
       MAX(CASE WHEN oracle_username = 'SL_DEMO_OWNER_B' THEN user_id END) AS owner_b_id,
       MAX(CASE WHEN oracle_username = 'SL_DEMO_INSP' THEN user_id END) AS inspector_id,
       MAX(CASE WHEN oracle_username = 'SL_DEMO_REVIEW' THEN user_id END) AS reviewer_id,
       MAX(CASE WHEN oracle_username = 'SL_DEMO_INACTIVE' THEN user_id END) AS inactive_id
FROM sl_users;

SELECT COUNT(*) AS source_count FROM sl_violations;

SELECT MAX(CASE WHEN rn = 1 THEN source_record_id END) AS source_a,
       MAX(CASE WHEN rn = 2 THEN source_record_id END) AS source_b
FROM (
    SELECT v.source_record_id, ROW_NUMBER() OVER (ORDER BY v.violation_id) AS rn
    FROM sl_violations v
    WHERE v.source_system = 'NYC_DOB_BIS'
      AND REGEXP_LIKE(v.source_record_id, '^[0-9]+$', 'c')
      AND EXISTS (SELECT 1 FROM sl_stg_dob_violations s
                   WHERE TRIM(s.isn_dob_bis_viol) = v.source_record_id
                     AND s.processing_status = 'LOADED')
      AND NOT EXISTS (SELECT 1 FROM sl_cases c
                       WHERE c.violation_id = v.violation_id AND c.closed_at IS NULL)
)
WHERE rn <= 2;

CONNECT SL_DEMO_SUP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
VARIABLE new_a NUMBER
VARIABLE new_b NUMBER
BEGIN
    secondlook.sl_case_api.open_case('&source_a', &owner_id, :new_a);
    secondlook.sl_case_api.open_case('&source_b', &owner_b_id, :new_b);
    secondlook.sl_case_api.assign_staff(:new_a, &inspector_id, 'INSPECTOR');
    secondlook.sl_case_api.assign_staff(:new_b, &inspector_id, 'INSPECTOR');
    COMMIT;
END;
/
COLUMN case_a NEW_VALUE case_a
COLUMN case_b NEW_VALUE case_b
SELECT :new_a AS case_a, :new_b AS case_b FROM dual;

BEGIN
    BEGIN
        secondlook.sl_case_api.assign_staff(&case_a, &inactive_id, 'INSPECTOR');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for inactive assignee.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

BEGIN
    BEGIN
        secondlook.sl_case_api.assign_staff(&case_a, &reviewer_id, 'REVIEWER');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for review without owner dispute.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20104 THEN RAISE; END IF;
    END;
END;
/

DECLARE
    l_case NUMBER;
BEGIN
    BEGIN
        secondlook.sl_case_api.open_case('&source_a', &owner_id, l_case);
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for duplicate active case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20107 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_INACTIVE@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.record_finding(&case_a, 'Unauthorized test attempt');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for inactive caller.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20101 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_OWNER@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.assign_staff(&case_a, &inspector_id, 'INSPECTOR');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for owner assignment.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

DECLARE
    l_user NUMBER;
BEGIN
    BEGIN
        secondlook.sl_case_api.register_demo_user('SL_DEMO_INACTIVE', 'OWNER', 'Unauthorized', 'unauthorized@secondlook.invalid', l_user);
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for owner enrollment.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_INSP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.record_finding(&case_a, 'Demonstration finding for the review and correction path');
    secondlook.sl_case_api.record_finding(&case_b, 'Demonstration finding for the withdrawal path');
    COMMIT;
END;
/

CONNECT SL_DEMO_OWNER@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
    l_status VARCHAR2(30);
BEGIN
    IF secondlook.sl_case_api.case_status(&case_a) <> 'AWAITING_OWNER' THEN
        RAISE_APPLICATION_ERROR(-20999, 'Owner could not access own case.');
    END IF;
    BEGIN
        l_status := secondlook.sl_case_api.case_status(&case_b);
        RAISE_APPLICATION_ERROR(-20999, 'Owner could access another owner case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

BEGIN
    secondlook.sl_case_api.add_owner_evidence(&case_a, 'DEMO_DOCUMENT', 'demo/case-a-owner-statement', 'Simulated reference only');
    secondlook.sl_case_api.respond_as_owner(&case_a, 'DISPUTE', 'Please check the demonstration finding');
    COMMIT;
END;
/

CONNECT SL_DEMO_OWNER_B@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE
    l_status VARCHAR2(30);
BEGIN
    IF secondlook.sl_case_api.case_status(&case_b) <> 'AWAITING_OWNER' THEN
        RAISE_APPLICATION_ERROR(-20999, 'Owner could not access own case.');
    END IF;
    BEGIN
        l_status := secondlook.sl_case_api.case_status(&case_a);
        RAISE_APPLICATION_ERROR(-20999, 'Owner could access another owner case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

BEGIN
    IF secondlook.sl_case_api.case_status(&case_b) <> 'AWAITING_OWNER' THEN
        RAISE_APPLICATION_ERROR(-20999, 'Owner B could not access its case.');
    END IF;
    BEGIN
        secondlook.sl_case_api.add_owner_evidence(&case_a, 'DEMO_DOCUMENT', 'demo/unauthorized');
        RAISE_APPLICATION_ERROR(-20999, 'Owner B wrote evidence on Owner A case.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
    secondlook.sl_case_api.respond_as_owner(&case_b, 'DISPUTE', 'Please review the second demonstration finding');
    COMMIT;
END;
/

CONNECT SL_DEMO_INSP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Unauthorized test attempt');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for inspector independent decision.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20102 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_REVIEW@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Unauthorized test attempt');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for unassigned reviewer.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20106 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_SUP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.assign_staff(&case_a, &inspector_id, 'REVIEWER');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for reporter assigned to own dispute.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20108 THEN RAISE; END IF;
    END;
END;
/

BEGIN
    secondlook.sl_case_api.assign_staff(&case_a, &reviewer_id, 'REVIEWER');
    secondlook.sl_case_api.assign_staff(&case_b, &reviewer_id, 'REVIEWER');
    COMMIT;
END;
/

CONNECT SL_DEMO_REVIEW@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', CHR(9));
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for blank review reason.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20105 THEN RAISE; END IF;
    END;
END;
/

BEGIN
    secondlook.sl_case_api.review_dispute(&case_a, 'MORE_EVIDENCE', 'A demonstration follow-up inspection is needed');
    secondlook.sl_case_api.review_dispute(&case_b, 'WITHDRAW', 'The demonstration evidence does not support the finding');
    COMMIT;
END;
/

BEGIN
    BEGIN
        secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Unauthorized test attempt');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for review before finding verification.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20104 THEN RAISE; END IF;
    END;
END;
/

CONNECT SL_DEMO_INSP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.verify_finding(&case_a, 'SUPPORTED', 'The demonstration follow-up supports the finding');
    COMMIT;
END;
/

CONNECT SL_DEMO_REVIEW@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'The demonstration follow-up supports confirmation');
    COMMIT;
END;
/

CONNECT SL_DEMO_OWNER@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.report_correction(&case_a, 'First demonstration correction submission');
    COMMIT;
END;
/

CONNECT SL_DEMO_INSP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.verify_correction(&case_a, 'REJECTED', 'Additional demonstration correction is needed');
    COMMIT;
END;
/

CONNECT SL_DEMO_OWNER@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.report_correction(&case_a, 'Second demonstration correction submission');
    COMMIT;
END;
/

CONNECT SL_DEMO_INSP@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    secondlook.sl_case_api.verify_correction(&case_a, 'VERIFIED', 'The demonstration correction was verified');
    COMMIT;
END;
/

CONNECT SL_DEMO_OWNER@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    BEGIN
        secondlook.sl_case_api.report_correction(&case_a, 'Unauthorized test attempt');
        RAISE_APPLICATION_ERROR(-20999, 'Expected rejection for closed-case correction.');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20104 THEN RAISE; END IF;
    END;
END;
/

CONNECT SECONDLOOK@"//localhost:1521/orclpdb"
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
    l_total PLS_INTEGER;
    PROCEDURE assert_eq(p_actual NUMBER, p_expected NUMBER, p_label VARCHAR2) IS
    BEGIN
        IF p_actual <> p_expected THEN
            RAISE_APPLICATION_ERROR(-20991, 'Failed: ' || p_label);
        END IF;
    END;
BEGIN
    SELECT COUNT(*) INTO l_total FROM sl_cases
    WHERE ((case_id = &case_a AND status = 'RESOLVED')
       OR (case_id = &case_b AND status = 'WITHDRAWN'))
      AND case_type = 'DEMONSTRATION' AND reporting_inspector_id = &inspector_id
      AND closed_at >= opened_at AND response_deadline >= opened_at;
    assert_eq(l_total, 2, 'terminal statuses, finding owner and trigger timestamps');

    SELECT COUNT(*) INTO l_total FROM sl_assignments
    WHERE case_id IN (&case_a, &case_b) AND ended_at IS NULL;
    assert_eq(l_total, 0, 'automatic assignment closure');

    SELECT COUNT(*) INTO l_total FROM sl_corrective_actions
    WHERE case_id = &case_a AND action_status IN ('VERIFIED', 'REJECTED')
      AND reported_at IS NOT NULL AND verified_at >= reported_at
      AND reported_by_user_id = &owner_id AND verified_by_user_id = &inspector_id;
    assert_eq(l_total, 2, 'both corrective outcomes and trigger timestamps');

    SELECT COUNT(*) INTO l_total FROM sl_reviews
    WHERE case_id IN (&case_a, &case_b) AND reviewer_user_id = &reviewer_id
      AND justification IS NOT NULL;
    assert_eq(l_total, 3, 'exactly three authorized review decisions');

    SELECT COUNT(*) INTO l_total FROM sl_evidence
    WHERE case_id = &case_a AND uploaded_by_user_id = &owner_id
      AND file_reference = 'demo/case-a-owner-statement';
    assert_eq(l_total, 1, 'owner evidence reference');

    SELECT COUNT(*) INTO l_total FROM sl_audit_log
    WHERE entity_name = 'CASE' AND entity_id IN (&case_a, &case_b)
      AND action_name IN ('DISPUTE_REVIEWED', 'FINDING_VERIFIED', 'CORRECTION_VERIFIED')
      AND actor_user_id IS NOT NULL AND justification IS NOT NULL;
    assert_eq(l_total, 6, 'audited decisions and verification reasons');

    SELECT COUNT(*) INTO l_total
    FROM sl_audit_log
    WHERE entity_name = 'CASE' AND entity_id IN (&case_a, &case_b)
      AND (
          (action_name IN ('CASE_OPENED', 'ASSIGN_INSPECTOR', 'ASSIGN_REVIEWER')
           AND actor_user_id = &supervisor_id)
          OR (action_name IN ('FINDING_RECORDED', 'FINDING_VERIFIED', 'CORRECTION_VERIFIED')
              AND actor_user_id = &inspector_id)
          OR (action_name = 'DISPUTE_REVIEWED' AND actor_user_id = &reviewer_id)
          OR (entity_id = &case_a AND action_name IN ('OWNER_RESPONSE', 'EVIDENCE_ADDED', 'CORRECTION_REPORTED')
              AND actor_user_id = &owner_id)
          OR (entity_id = &case_b AND action_name = 'OWNER_RESPONSE' AND actor_user_id = &owner_b_id)
      );
    assert_eq(l_total, 19, 'audit attribution to the six-account fixture participants');

    SELECT COUNT(*) INTO l_total FROM sl_stg_dob_violations;
    assert_eq(l_total, 25000, 'total staged records');
    SELECT COUNT(*) INTO l_total FROM sl_stg_dob_violations WHERE processing_status = 'LOADED';
    assert_eq(l_total, 24975, 'loaded stage records');
    SELECT COUNT(*) INTO l_total FROM sl_stg_dob_violations WHERE processing_status = 'REJECTED';
    assert_eq(l_total, 25, 'rejected stage records');
    SELECT COUNT(*) INTO l_total FROM sl_rejected_records;
    assert_eq(l_total, 25, 'rejection log records');

    SELECT COUNT(*) INTO l_total FROM sl_violations;
    assert_eq(l_total, &source_count, 'historical violation count');

    DBMS_OUTPUT.PUT_LINE('PASS: Phase 3 workflow and authorization assertions.');
END;
/
