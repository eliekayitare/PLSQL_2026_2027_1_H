# Real-account security verification

Use separate Oracle connections to the `orclpdb` service. Use existing connection credentials privately. Keep passwords, cookies, and CSRF tokens out of worksheets, shell arguments, output, and screenshots.

## Fast path after all six privilege tests pass

Run the SQL*Plus workflow in section 2 once. Keep `CASE_A`, `CASE_B`, and the final `PASS` line. The script checks both owners' read scope, unauthorized actions, the inactive user, role-specific audit attribution, and the historical import totals. Use the SQL Developer sequence only if you cannot run SQL*Plus.

Then run the Flask checks in section 3 against the same two cases. Start the 15-minute expiry check in a private browser window first. Use a separate browser profile or a regular window for the other accounts so their sign-ins and logout do not replace the expiry session.

## 1. Verify sign-in and direct privileges

In SQL Developer, connect separately as `SL_DEMO_OWNER`, `SL_DEMO_OWNER_B`, `SL_DEMO_INSP`, `SL_DEMO_REVIEW`, `SL_DEMO_SUP`, and `SL_DEMO_INACTIVE`. In each worksheet, confirm the connection and run [phase35_demo_privileges.sql](../tests/phase35_demo_privileges.sql) using **F5**.

```sql
SELECT USER AS authenticated_login, SYS_CONTEXT('USERENV', 'CON_NAME') AS pdb FROM dual;
```

Record a separate `PASS` or Oracle error per account. The script expects privilege errors for direct INSERT, UPDATE, DELETE, and private SELECT. Its direct-access probes target zero rows. The inactive test account must sign in to Oracle and be rejected by the package with ORA-20101.

## 2. Verify the workflow under the separate accounts

The [automated SQL*Plus workflow](../tests/phase3_case_workflow.sql) checks the full workflow, both correction outcomes, and rejected operations. Start in the project directory. SQL*Plus prompts privately on each connection change.

```text
sqlplus -L SECONDLOOK@localhost:1521/orclpdb
@tests/phase3_case_workflow.sql
```

For SQL Developer, use the sequence below instead. Both alternatives create **two new demonstration cases** and commit their workflow and audit rows so that separate connections can see them. Run one alternative if you only need one set of demonstration cases. Open a dedicated worksheet for each login and keep autocommit off. Stop if an unexpected error occurs. Run a command that is expected to fail by itself and record the error before continuing.

### SECONDLOOK — select the test inputs

```sql
SELECT oracle_username, user_id
FROM sl_users
WHERE oracle_username IN (
    'SL_DEMO_OWNER', 'SL_DEMO_OWNER_B', 'SL_DEMO_INSP',
    'SL_DEMO_REVIEW', 'SL_DEMO_INACTIVE'
)
ORDER BY oracle_username;

SELECT v.source_record_id
FROM sl_violations v
WHERE v.source_system = 'NYC_DOB_BIS'
  AND EXISTS (
      SELECT 1 FROM sl_stg_dob_violations s
      WHERE s.processing_status = 'LOADED'
        AND TRIM(s.isn_dob_bis_viol) = v.source_record_id
  )
  AND NOT EXISTS (
      SELECT 1 FROM sl_cases c
      WHERE c.violation_id = v.violation_id AND c.closed_at IS NULL
  )
ORDER BY v.violation_id
FETCH FIRST 2 ROWS ONLY;
```

### SL_DEMO_SUP — open two cases

In the supervisor worksheet, run with F5. Enter the owner and inspector user IDs and the two source identifiers from the preceding queries when prompted. Keep the IDs printed as `CASE_A` and `CASE_B`. For subsequent SQL blocks, enter those same IDs when prompted for `case_a` and `case_b`.

```sql
SET SERVEROUTPUT ON
SET VERIFY OFF
DECLARE
    l_case_a NUMBER;
    l_case_b NUMBER;
BEGIN
    secondlook.sl_case_api.open_case('&source_a', &owner_a_id, l_case_a);
    secondlook.sl_case_api.open_case('&source_b', &owner_b_id, l_case_b);
    secondlook.sl_case_api.assign_staff(l_case_a, &inspector_id, 'INSPECTOR');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('CASE_A=' || l_case_a);
    DBMS_OUTPUT.PUT_LINE('CASE_B=' || l_case_b);
END;
/
```

### Role-by-role commands

Run each row under the account shown. For a command starting with `EXEC`, run it with **F5** in that account's worksheet. This table uses the same two fixture cases throughout.

| Order | Connection | SQL Developer command | Expected result |
| --- | --- | --- | --- |
| 1 | `SL_DEMO_INACTIVE` | `EXEC secondlook.sl_case_api.record_finding(&case_a, 'Denied inactive test')` | ORA-20101. |
| 2 | `SL_DEMO_INSP` | `EXEC secondlook.sl_case_api.record_finding(&case_b, 'Denied unassigned test')` | ORA-20106. |
| 3 | `SL_DEMO_SUP` | `EXEC secondlook.sl_case_api.assign_staff(&case_b, &inspector_id, 'INSPECTOR')` followed by `COMMIT;` | Assigned. |
| 4 | `SL_DEMO_INSP` | `EXEC secondlook.sl_case_api.record_finding(&case_a, 'Demo finding A')` and `EXEC secondlook.sl_case_api.record_finding(&case_b, 'Demo finding B')` followed by `COMMIT;` | Both await owner responses. |
| 5 | `SL_DEMO_OWNER` | `SELECT secondlook.sl_case_api.case_status(&case_a) FROM dual;` | `AWAITING_OWNER`. |
| 6 | `SL_DEMO_OWNER` | `SELECT secondlook.sl_case_api.case_status(&case_b) FROM dual;` | ORA-20102. |
| 7 | `SL_DEMO_OWNER_B` | `SELECT secondlook.sl_case_api.case_status(&case_b) FROM dual;` | `AWAITING_OWNER`. |
| 8 | `SL_DEMO_OWNER_B` | `SELECT secondlook.sl_case_api.case_status(&case_a) FROM dual;` | ORA-20102. |
| 9 | `SL_DEMO_OWNER_B` | `EXEC secondlook.sl_case_api.add_owner_evidence(&case_a, 'DEMO_NOTE', 'demo/denied')` | ORA-20102. |
| 10 | `SL_DEMO_OWNER` | `EXEC secondlook.sl_case_api.assign_staff(&case_a, &inspector_id, 'INSPECTOR')` | ORA-20102. |
| 11 | `SL_DEMO_OWNER` | `EXEC secondlook.sl_case_api.extend_deadline(&case_a, 2, 'Denied owner extension')` | ORA-20102. |
| 12 | `SL_DEMO_SUP` | `EXEC secondlook.sl_case_api.extend_deadline(&case_a, 2, NULL)` | ORA-20105. |
| 13 | `SL_DEMO_SUP` | `EXEC secondlook.sl_case_api.extend_deadline(&case_a, 2, 'Demo extension for verification')` followed by `COMMIT;` | Deadline extended with an audit event. |
| 14 | `SL_DEMO_OWNER` | `EXEC secondlook.sl_case_api.add_owner_evidence(&case_a, 'DEMO_NOTE', 'demo/verification-a')` and `EXEC secondlook.sl_case_api.respond_as_owner(&case_a, 'DISPUTE', 'Demo dispute A')` followed by `COMMIT;` | Evidence recorded and case disputed. |
| 15 | `SL_DEMO_OWNER_B` | `EXEC secondlook.sl_case_api.respond_as_owner(&case_b, 'DISPUTE', 'Demo dispute B')` followed by `COMMIT;` | Case disputed. |
| 16 | `SL_DEMO_INSP` | `EXEC secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Denied inspector decision')` | ORA-20102. |
| 17 | `SL_DEMO_REVIEW` | `EXEC secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Denied unassigned review')` | ORA-20106. |
| 18 | `SL_DEMO_SUP` | `EXEC secondlook.sl_case_api.assign_staff(&case_a, &inspector_id, 'REVIEWER')` | ORA-20108, original reporting inspector. |
| 19 | `SL_DEMO_SUP` | `EXEC secondlook.sl_case_api.assign_staff(&case_a, &reviewer_id, 'REVIEWER')` and `EXEC secondlook.sl_case_api.assign_staff(&case_b, &reviewer_id, 'REVIEWER')` followed by `COMMIT;` | Independent reviewer assigned. |
| 20 | `SL_DEMO_REVIEW` | `EXEC secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', NULL)` | ORA-20105. |
| 21 | `SL_DEMO_REVIEW` | `EXEC secondlook.sl_case_api.review_dispute(&case_a, 'CONFIRM', 'Demo independent confirmation')` and `EXEC secondlook.sl_case_api.review_dispute(&case_b, 'WITHDRAW', 'Demo independent withdrawal')` followed by `COMMIT;` | A requires correction and B is withdrawn. |
| 22 | `SL_DEMO_OWNER` | `EXEC secondlook.sl_case_api.report_correction(&case_a, 'Demo correction submitted')` followed by `COMMIT;` | A awaits verification. |
| 23 | `SL_DEMO_INSP` | `EXEC secondlook.sl_case_api.verify_correction(&case_a, 'VERIFIED', 'Demo correction verified')` followed by `COMMIT;` | A is resolved. |

### SECONDLOOK — review the audit and counts

```sql
SELECT case_id, case_type, status, closed_at
FROM sl_cases WHERE case_id IN (&case_a, &case_b)
ORDER BY case_id;

SELECT a.entity_id AS case_id, u.oracle_username AS actor, a.action_name,
       a.old_value, a.new_value, a.justification
FROM sl_audit_log a
LEFT JOIN sl_users u ON u.user_id = a.actor_user_id
WHERE a.entity_name = 'CASE' AND a.entity_id IN (&case_a, &case_b)
ORDER BY a.audit_id;

SELECT processing_status, COUNT(*) AS rows_in_state
FROM sl_stg_dob_violations GROUP BY processing_status;
SELECT COUNT(*) AS loaded FROM sl_violations;
SELECT COUNT(*) AS rejects FROM sl_rejected_records;
```

Expect two demonstration cases with A `RESOLVED` and B `WITHDRAWN`, attributed authorized decisions, and a justified `DEADLINE_EXTENDED` event for the manual sequence. The import should remain 24,975 loaded, 25 rejected, and zero pending.

## 3. Verify Flask against Oracle

Follow [AUTHENTICATION.md](AUTHENTICATION.md) to create a private `.env.web`, install the dependencies, and run `python -m dotenv -f .env.web run -- python web/app.py`. For a local HTTP check, use `SECONDLOOK_LOCAL_HTTP=1` and browse to `http://127.0.0.1:5000/login`. Keep the schema-owner environment and the web environment separate.

- Sign in as each of the five active demo accounts using the browser form. On the dashboard, confirm that the authenticated account can open `/api/cases`. In the test fixtures, Owner A sees A and Owner B sees B. The assigned inspector and reviewer can see both fixture cases, and the supervisor can see both. Other cases can appear if the account is also authorized for them.
- Under Owner B, open `/api/cases/<CASE_A>/evidence` and `/api/cases/<CASE_A>/history`. Expect HTTP 403. Owner A can open those same URLs. Compare case history as Owner A and supervisor. Only the supervisor receives the attributed audit rows and assignment events.
- Use **Sign out**. Visit `/api/cases` and expect HTTP 401. Sign back in and repeat the check after 15 minutes to verify expiry.
- Sign in as `SL_DEMO_INACTIVE` with its valid Oracle credentials. Expect the generic sign-in failure. The protected case endpoint should remain unavailable.
