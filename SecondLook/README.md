# SecondLook — Building Violation Review and Resolution Management System

**Status: Phase 1 starter. Not a completed system.** Lecturer-approved student concept.

SecondLook is an educational prototype for managing disputed building-violation findings, owner responses, reviewer decisions, and corrective-action follow-up. The real historical dataset is **NYC Department of Buildings (DOB) Violations**, while new owner responses, assignments, cases, and decisions will be **clearly labeled demonstration data**.

Dataset catalog (plain original URL): https://catalog.data.gov/dataset/dob-violations
NYC source page: https://data.cityofnewyork.us/d/3h2n-5cm9

## What is already implemented

- `database/01_schema.sql`: 13 relational Oracle tables with PKs, FKs, checks, and indexes.
- `database/02_seed_roles.sql`: the four user roles.
- `database/03_readonly_analytics.sql`: views for historical and case overview reporting.
- `web/`: simple attractive read-only Flask website connected to Oracle. Shows **no invented numbers** if source data hasn't been loaded.
- This structure and documentation.

**Not yet implemented:** actual CSV import and PL/SQL cleaning, case-management packages and permission enforcement, authentication, evidence file security, 4 automatic triggers, auditing, validated findings, two-method prediction, AI Q&A, owner/inspector/reviewer/supervisor frontend workflows. Do not claim these features work yet.

## Quick start

1. Install Oracle Database Free (or use a lecturer-provided Oracle schema) and Oracle SQL Developer. Obtain a dedicated schema account with permissions to create tables, views, indexes, packages and triggers.
2. Open SQL Developer and connect to your schema. Run in order using **Run Script (F5)**:
   - `database/01_schema.sql`
   - `database/02_seed_roles.sql`
   - `database/03_readonly_analytics.sql`
3. Verify with: `SELECT table_name FROM user_tables WHERE table_name LIKE 'SL_%' ORDER BY table_name;` (expect 13 tables).
4. Create a Python virtual environment from project root and install dependencies:
   ```bash
   python -m venv .venv
   # Windows PowerShell: .venv\Scripts\Activate.ps1
   # macOS/Linux: source .venv/bin/activate
   pip install -r web/requirements.txt
   ```
5. Copy `.env.example` to `.env`, put in your Oracle credentials. The starter itself does not automatically load `.env`; either export the values as environment variables or use `python-dotenv` locally. Easiest invocation:
   ```bash
   python -m dotenv run -- python web/app.py
   ```
6. Open `http://127.0.0.1:5000` in your browser. It will show zeros until real data is imported.

## Core roles and flow (planned)

1. **Supervisor** assigns an inspector to an investigation or follow-up case.
2. **Inspector** records or confirms a building-violation allegation.
3. **Property owner** sees the allegation and responds, either disputing it with evidence or reporting correction.
4. **Supervisor** assigns an independent reviewer only if the violation is disputed.
5. **Review officer** confirms, withdraws, or requests additional evidence, recording reasons.
6. **Assigned inspector** verifies necessary corrective work; PL/SQL controls case closure.

Historic NYC entries are not evidence that anyone in the real world appealed, supplied documents, or was assigned a SecondLook reviewer.

## Safety and correctness rules

- Database constraints are **not sufficient** for lecturer's role requirements; next stage must add authenticated PL/SQL procedures and active-account checks.
- **Do not expose the starter website publicly:** it has no login and is read-only for local demonstration.
- Do not use fictional 14-day response deadlines as statements about actual NYC/Rwanda law.
- Missing disposition date does not automatically mean an NYC violation is still active.
- No claims of detecting corruption, authorizing demolition, or deciding legal compliance automatically.
- Do not commit `.env`, raw personal data, or large CSV files to GitHub.
- Before pushing, confirm required personal branch name with lecturer (assignment provides conflicting names). Never push to `main`; never create PR.

## Upcoming milestones

- Verify actual downloaded CSV header; build staging import and PL/SQL validation via `BULK COLLECT` and `FORALL` with reconciliation and reject reasons.
- Implement case packages, custom exceptions, security, and >=4 trigger actions plus audit.
- Add authenticated role dashboards calling those packages through Python `oracledb`.
- Produce >=3 verified findings, compare two forecasting methods on same target, implement read-only AI via safe views.

## Developer notes

Our first implementation deliberately does not invent any violation data or make any workflow look functional before its PL/SQL authorization exists. Use this project as the foundation for iterative implementation in Codex.
