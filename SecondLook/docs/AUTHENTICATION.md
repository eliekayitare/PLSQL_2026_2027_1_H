# Phase 3.5 authentication and access

## Identity and trust boundary

Each participant signs in with a separate local Oracle account in `orclpdb`. At login Flask opens a Thin driver connection as that account, then calls `SECONDLOOK.SL_CASE_API.SESSION_PROFILE`. Oracle verifies the password using its native password verifier. Set the demo accounts up with a modern verifier such as 12C. Flask has no password database and does not retain the password after login.

Oracle's authenticated `SESSION_USER` is matched to the unique `SL_USERS.ORACLE_USERNAME` entry. The definer-rights package rechecks the active flag and role on each call. The login name is passed through the driver's authentication API, while case IDs, dates and reasons are passed as bind arguments. A browser-supplied user ID, role, header or cookie field never determines the actor. The application never sets `CLIENT_IDENTIFIER` for authorization. Direct callers can change that metadata, but it does not change `SESSION_USER`.

Flask creates a new random opaque token after each successful login and revokes the old one. The browser receives an HttpOnly, SameSite=Strict cookie marked Secure by default. A single Flask process keeps a bounded in-memory map of token hashes to authenticated connections. Sessions expire after 15 minutes. Logout requires a POST with a CSRF token, closes the account connection, and makes previously issued cookies unusable. Login and deadline writes also require CSRF tokens. An inactive mapping is rejected even when its Oracle account still has a valid password. A failed login gives a generic message.

## Rights by role

| Role | Permitted scope |
| --- | --- |
| Owner | Own cases and evidence. Submit responses, evidence references, and correction reports. Read permitted decisions and case progress. |
| Inspector | Assigned cases and supporting evidence. Record findings and verify assigned findings or corrections. |
| Reviewer | Assigned cases, supporting evidence, and independent decisions with reasons. The reporting inspector is excluded from the same dispute. |
| Supervisor | All demonstration cases, qualified staff assignments, case monitoring, complete case history, and justified deadline extensions. Decisions have no edit or delete API. |

Any eligible owner-action deadline can be extended by 1–30 whole days per request with a reason. The package starts the extension from the later of the existing deadline and the database clock and logs the old deadline, new deadline, reason and actor. Internal actor IDs and administrative events are withheld from the ordinary case timeline.

The DBA provisions database logins. `SECONDLOOK` owns the tables and packages and enrolls identities. Demo logins have `CREATE SESSION` and `EXECUTE` on `SL_CASE_API` only for this project. Do not grant them table DML, direct case/evidence/audit reads, roles with broad privileges, or grant options. The four original reporting views and new scoped view stay internal. The dashboard API exposes only historical violation aggregates and a count of cases visible to the current user. Detailed case, evidence and timeline reads use the same Oracle row scope.

## Upgrade and DBA setup

On an existing Phase 3 schema, run these files with **F5** as `SECONDLOOK@orclpdb` in order:

1. `database/11_case_security_scope.sql`
2. `database/09_case_api.sql`
3. `database/10_verify_case_install.sql`
4. `database/12_verify_case_security.sql`

For a fresh Phase 3 installation, run `07_case_schema.sql`, `08_case_triggers.sql`, `11_case_security_scope.sql`, then `09`, `10` and `12`. The original data import does not need to be rerun.

Connect a DBA to **orclpdb**. Confirm the container with `SHOW CON_NAME`. For each absent login in the list below, the DBA can create a password-authenticated local user through the SQL Developer user editor, with a unique password supplied privately. A SQL*Plus alternative is shown for one account. Repeat it for the other names. Skip creation and password changes for pre-existing logins unless you intend to rotate them.

```sql
CREATE USER SL_DEMO_OWNER NO AUTHENTICATION ACCOUNT LOCK;
PASSWORD SL_DEMO_OWNER
ALTER USER SL_DEMO_OWNER ACCOUNT UNLOCK;
GRANT CREATE SESSION TO SL_DEMO_OWNER;
```

Create `SL_DEMO_SUP`, `SL_DEMO_INSP`, `SL_DEMO_REVIEW`, `SL_DEMO_OWNER`, `SL_DEMO_OWNER_B` and `SL_DEMO_INACTIVE` for the full test suite. The last two exercise owner isolation and application deactivation. Use an Oracle password profile that limits failed logins. Verify password and privilege metadata in the PDB:

```sql
SELECT username, account_status, password_versions, profile FROM dba_users
WHERE REGEXP_LIKE(username, '^SL_DEMO_[A-Z0-9_]+$');

SELECT grantee, privilege, admin_option FROM dba_sys_privs
WHERE REGEXP_LIKE(grantee, '^SL_DEMO_[A-Z0-9_]+$');

SELECT grantee, granted_role FROM dba_role_privs
WHERE REGEXP_LIKE(grantee, '^SL_DEMO_[A-Z0-9_]+$');
```

Expected direct system privilege is only `CREATE SESSION` without admin option, with no granted roles. Verify modern password verifiers without legacy 10G verifiers. Then as `SECONDLOOK` run `tests/phase3_enroll_demo_users.sql`, `database/13_grant_demo_case_access.sql`, and `database/12_verify_case_security.sql`. The grant script grants package execution only. If already in use, rotate the password value that was previously in the example environment file. Use SQL*Plus `PASSWORD` or the DBA's password-change workflow.

## Verification and web start

See the [real-account verification checklist](REAL_ACCOUNT_TEST.md) for the full SQL Developer sequence, expected denials, and Oracle-backed Flask checks.

Run the two rollback-only SQL tests as `SECONDLOOK` in SQL Developer. Each one uses temporary isolated demo fixtures.

- `tests/phase3_trigger_smoke.sql`
- `tests/phase35_oracle_security.sql`

After provisioning, connect separately as each demo account and run `tests/phase35_demo_privileges.sql` with **F5**. It checks direct-access denial and confirms changes to `CLIENT_IDENTIFIER` leave the authenticated role intact. Run the cross-account workflow in SQL*Plus from the project root as documented in [CASE_MANAGEMENT.md](CASE_MANAGEMENT.md). It commits demonstration cases, so each participating login can see its authorized data. The inactive login should authenticate to Oracle for that test and fail SecondLook application authorization.

For the Flask foundation, copy `.env.web.example` to `.env.web`. Put the project DSN and a deployment-specific random secret of at least 32 characters in that private file. Do not load `.env` or any schema-owner password into the Flask process. For a local HTTP-only demonstration on `127.0.0.1`, set `SECONDLOOK_LOCAL_HTTP=1`. Then run:

```powershell
python -m pip install -r web/requirements.txt
python -m unittest discover -s tests -p test_phase35_auth.py -v
python -m dotenv -f .env.web run -- python web/app.py
```

Open `http://127.0.0.1:5000/login` in local HTTP mode. Use the sign-in form with each demo account. The web foundation includes `/api/me`, `/api/cases`, scoped evidence and history reads, and the deadline extension endpoint. A future same-origin client sends the CSRF token from `/api/me` in `X-CSRF-Token` when posting deadline changes. The Flask tests authenticate using a driver double. Actual demo sign-ins and per-account database grants need the DBA setup above.

## Limitations

Use one local Flask process. The store holds up to 32 live Oracle connections, clears sessions on restart, and reaps expired connections on incoming requests. Oracle account lockout and password policy are DBA responsibilities. To revoke an active user's application access, set the SecondLook mapping inactive as schema administrator. Use HTTPS and a protected Oracle connection for any non-local deployment. Keep schema-owner credentials outside the Flask process and outside files readable by its OS account. External hosting, rate limiting across hosts, MFA, evidence-file authorization, and on-disk session persistence are outside this local foundation.
