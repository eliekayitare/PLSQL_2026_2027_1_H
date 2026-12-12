# Phase 3 case management

The case workflow uses the existing 13 tables and the four seeded application roles. Every new case is explicitly labeled `DEMONSTRATION` and must point to a NYC DOB violation with a matched `LOADED` staging record. The workflow reads historical data and writes to the demonstration tables. Earlier import scripts are unnecessary for an installed and reconciled Phase 2.

## Installation order

Connect as `SECONDLOOK` to the `orclpdb` service. Use a dedicated SQL Developer worksheet with no pending work. Open the files and run each with **F5**.

1. `database/07_case_schema.sql` adds the Oracle login mapping, original reporting inspector and correction report time. It also adds the unique index that allows one active assignment per case and role. Run this migration once. Before applying it to any schema that already has assignments, check for duplicate active assignments with the query below. If installation is interrupted, inspect existing columns, constraints, and indexes before applying any missing statements.
2. `database/08_case_triggers.sql` installs the four automatic workflow actions.
3. `database/11_case_security_scope.sql` installs the internal Oracle case scope.
4. `database/09_case_api.sql` installs the definer-rights package and package body.
5. `database/10_verify_case_install.sql` verifies the two uniqueness indexes, four roles, four triggers, and package validity. It also lists compilation errors.

```sql
SELECT case_id, assignment_type, COUNT(*) AS active_assignments
FROM sl_assignments
WHERE ended_at IS NULL
GROUP BY case_id, assignment_type
HAVING COUNT(*) > 1;
```

## Demo identities and least-privilege grants

Follow the [Phase 3.5 authentication guide](AUTHENTICATION.md) for the full setup and grants.

A DBA connected to the same PDB creates separate, unquoted local Oracle accounts `SL_DEMO_SUP`, `SL_DEMO_INSP`, `SL_DEMO_REVIEW`, `SL_DEMO_OWNER`, and the test-only `SL_DEMO_OWNER_B` and `SL_DEMO_INACTIVE` for the integration test. Set unique passwords privately using your normal DBA process. Give each account `CREATE SESSION`. As `SECONDLOOK`, grant each account `EXECUTE ON sl_case_api`. For example, using the inspector as the recipient:

```sql
-- DBA on orclpdb
GRANT CREATE SESSION TO SL_DEMO_INSP;

-- SECONDLOOK on orclpdb
GRANT EXECUTE ON sl_case_api TO SL_DEMO_INSP;
```

Keep direct table writes and broad database privileges out of demo accounts. Call procedures as `SECONDLOOK.SL_CASE_API` from each account. The package reads Oracle's authenticated `SESSION_USER` and checks its active SecondLook role on every call. A supplied user ID identifies the target of an assignment or case, never the caller. Only the schema owner can enroll demo accounts. Publish or share no demo passwords.

Run `tests/phase3_enroll_demo_users.sql` as `SECONDLOOK` after provisioning all six test accounts. It creates fictional application names and email addresses and returns their IDs. It can also be used as an example for calling `register_demo_user` individually. The package preserves existing rows when an account or email is already in use.

## Workflow

| Actor | Procedure | Effect |
| --- | --- | --- |
| Supervisor | `open_case`, `assign_staff` | Opens a demonstration case for a demo owner and assigns an active inspector. Assigns an active independent reviewer only once the owner disputes the finding. Reassignment ends the previous assignment. |
| Assigned inspector | `record_finding` | Records the original reporter and a required reason, then sends the case to the owner. |
| Case owner | `respond_as_owner`, `add_owner_evidence` | Disputes the case for independent review or accepts it for correction. Evidence consists of a reference and optional explanation. |
| Assigned reviewer | `review_dispute` | Confirms, withdraws, or requests further verification using `MORE_EVIDENCE`. All decisions require a reason. The original inspector is excluded from independent review. |
| Assigned inspector | `verify_finding` | Records `SUPPORTED` or `NOT_SUPPORTED` with a reason and returns the finding to independent review. |
| Case owner | `report_correction` | Records the correction and sends it to the assigned inspector. |
| Assigned inspector | `verify_correction` | Verifies the correction and closes the case as `RESOLVED`, or rejects the correction and returns it to the owner. Both outcomes require reasons. |

A withdrawal closes the case as `WITHDRAWN`. Owner responses, assignment changes, evidence registration, reviews, verifications, and status transitions create audit events as part of the same transaction. Authorized participants can read the case status, case audit history, and evidence references through the package. A closed case remains readable to the supervisor, owner and staff whose assignments ended at closure. Evidence references are demonstration metadata. File uploads and access to underlying files are outside Phase 3.

Four independent triggers set a 14-day demonstration deadline on entering an owner-action status, timestamp terminal cases, end active assignments on closure, and timestamp corrective submissions and verification outcomes. The deadline is informational for this demonstration. A caller explicitly commits or rolls back successful operations. A failed call rolls back its own changes to a savepoint.

## Cases in Flask

After an existing installation, run `database/09_case_api.sql` and `database/12_verify_case_security.sql` as `SECONDLOOK`. The case pages use the added session-scoped package reads for summaries, details and supervisor choices. No table or view migration is required.

Start Flask with `python -m dotenv -f .env.web run -- python web/app.py`. Sign in as a demo account and open **Cases**. Supervisors can use **New Case** on the Cases page to link an original NYC source record ID to an active demo owner. Submit workflow changes from Case Details using the account assigned to that stage. Evidence is recorded as a reference. Cases close when an assigned inspector verifies a correction or an independent review officer withdraws the finding. The package has no separate supervisor close action.

## Integration tests

The installation check runs in SQL Developer. As `SECONDLOOK`, run `tests/phase3_trigger_smoke.sql` with F5 to check the package, denied actions, audit, and four triggers. The test temporarily binds the schema-owner session to separate fixture users and rolls back all fixture rows and mappings. This checks the role rules in the package. The SQL*Plus integration test also checks actual sign-ins and grants. Run the full multi-account test with SQL*Plus so its `CONNECT` commands can prompt for each login. Start as `SECONDLOOK` in the project root.

```text
sqlplus SECONDLOOK@localhost:1521/orclpdb
@tests/phase3_enroll_demo_users.sql
@tests/phase3_case_workflow.sql
```

Use the actual host and port if different. The workflow test selects two eligible historical IDs and creates two new demonstration cases. It commits progress to let the next account act. The test checks all three review decisions, rejected and verified corrections, deadlines, closure, assignment endings, evidence references, audit rows, and the historical violation count. It also expects errors for inactive users, an owner attempting staff assignment or enrollment, an unassigned reviewer, the reporting inspector, a duplicate open case, a missing reason, and invalid transitions. A failure can leave partial demonstration history. The imported data stays available for Phase 2 reconciliation.
