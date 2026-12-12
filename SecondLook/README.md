# SecondLook

SecondLook is a Flask app backed by Oracle PL/SQL. It lets property owners respond to building violation findings, inspectors check corrections, reviewers decide disputes, and supervisors manage cases.

The app uses real historical records from NYC Open Data. The verified import loaded **24,975 violations** and logged **25 rejected rows**. Cases, assignments, responses, evidence references, and decisions created in SecondLook are demonstration records. [NYC DOB Violations dataset](https://data.cityofnewyork.us/d/3h2n-5cm9) · [Import and cleaning guide](docs/DOB_IMPORT.md)

## Sign in and manage cases

Sign in with an active SecondLook demo account. Oracle checks the password, role, and case access.

| Role | What it can do |
| --- | --- |
| Property owner | See their own cases, accept or dispute a finding, add evidence references, and report corrections. |
| Inspector | Open assigned cases, record or verify findings, and check reported corrections. |
| Review officer | Review assigned disputes and confirm, withdraw, or request more evidence. The inspector who reported a finding cannot review that same dispute. |
| Supervisor | Open demo cases linked to imported violations, assign staff, monitor deadlines, and extend eligible deadlines with a reason. |

Open **Cases** to find a case and choose **View case**. The case page shows the actions available to your role and the current case status. A case can close after independent withdrawal or after an assigned inspector verifies a correction. Important actions and status changes appear in the case history. [Case workflow guide](docs/CASE_MANAGEMENT.md)

## Reports & Analytics

Reports shows two charts, **Violations by Type** and **Violations by Borough**, and three findings from the imported batch. Type E had **15,057** records, Manhattan had **14,069**, and **19,892** records had an issue date in 1988.

The five reporting questions cover the properties with the most violations, common violation types and their changes over time, the longest recorded issue-to-disposition times, open or overdue cases and cases waiting for an owner response, and withdrawals compared with verified corrections. Case reports follow the signed-in user's case access. [Reporting evidence](docs/REPORTS_ANALYTICS.md)

### Prediction

The **Prediction** section compares the overall median and the violation-type median for the number of days from issue to recorded disposition. The 1988 test set gave mean absolute errors of **1,466.89 days** and **1,437.82 days**, respectively. Choose a violation type and select **Show estimate** to see its historical estimate and the number of records behind it.

Uneven monthly coverage led to a change from the proposed monthly count forecast to a historical benchmark for recorded NYC disposition times. [Prediction methods and limitations](docs/REPORTS_ANALYTICS.md#historical-disposition-duration-alternative)

## Ask SecondLook AI

Ask uses the local Gemma model `gemma3:1b` through Ollama. The model selects a reporting topic. Oracle supplies the figures from read-only reporting views.

Try **Which borough has the most violations?** or **What can you help me with?** The feature covers the total imported violations, the buildings with the most violations, common violation types, the leading borough, and the three main findings.

## Local setup on Windows

You need Python, Oracle Database 19c or later with access to the `orclpdb` service, and SQL Developer. Install Ollama if you want to use Ask SecondLook AI.

### 1. Install the Python packages

Open PowerShell in the project folder:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r web\requirements.txt
```

### 2. Prepare Oracle

If SecondLook is already installed and the import is complete, keep the existing data. Run the verification scripts below if you need to check the installation.

For a fresh installation, sign in as the `SECONDLOOK` schema owner on `orclpdb`. Run the scripts in SQL Developer with **Run Script (F5)**.

1. Run `database/01_schema.sql`, `02_seed_roles.sql`, and `03_readonly_analytics.sql` in that order.
2. Follow the [import guide](docs/DOB_IMPORT.md#execution-order) to add the staging column, install the import package, stage the NYC data, and verify the load. The import uses a private `.env` file for the schema-owner connection.
3. Run `database/07_case_schema.sql`, `08_case_triggers.sql`, `11_case_security_scope.sql`, `14_ask_historical_views.sql`, and then `09_case_api.sql`. The schema migration in `07` runs once. The views in `11` and `14` must exist before compiling the case package.
4. Ask the Oracle administrator to set up the demo logins described in the [authentication guide](docs/AUTHENTICATION.md). As `SECONDLOOK`, run `tests/phase3_enroll_demo_users.sql` and `database/13_grant_demo_case_access.sql`. The demo logins use the package for access to project data.
5. Run `database/10_verify_case_install.sql` and `database/12_verify_case_security.sql`. Check that the packages and triggers are valid.

### 3. Configure and start Flask

If you do not already have a private `.env.web` file, copy `.env.web.example` to `.env.web`. Set `ORACLE_DSN` to your Oracle host and service, such as `localhost:1521/orclpdb`. Set `SECONDLOOK_SECRET_KEY` to a private random string of at least 32 characters. Set `SECONDLOOK_LOCAL_HTTP=1` for a local demo on `127.0.0.1`. Keep schema-owner credentials and demo passwords out of `.env.web`.

```powershell
.\.venv\Scripts\python.exe -m dotenv -f .env.web run -- .\.venv\Scripts\python.exe web\app.py
```

Open [the sign-in page](http://127.0.0.1:5000/login) and use one of your active demo accounts.

### 4. Start Gemma for Ask SecondLook AI

Open Ollama from the Windows Start menu. If it is not already running, start it with `ollama serve`. In a second terminal, download Gemma if needed and check that it responds:

```powershell
ollama pull gemma3:1b
ollama run gemma3:1b "Reply with OK"
```

If PowerShell cannot find `ollama`, use `& "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" run gemma3:1b "Reply with OK"`. Flask connects to Ollama at `127.0.0.1:11434`.

## Verification

Run the Flask tests from the project folder:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

These tests use a database double. The [real-account verification guide](docs/REAL_ACCOUNT_TEST.md) explains how to check Oracle privileges, case access, and the app with separate demo logins.

## Screenshots

### Login page

![Login page](screenshots/screenshots01-login.png)

The sign-in form with both fields empty.

### Cases page

![Supervisor case list](screenshots/screenshots02-cases.png)

The supervisor's case list and statuses.

### Case details

![Case 61 details](screenshots/screenshots03-case-details.png)

Case 61 shows its linked violation and submitted evidence.

### Demo case action

The inspector verified the correction on Case 61, as shown in its history below.

### Matching case history

![Case 61 history](screenshots/screenshots04-case-history.png)

The verification and change to Resolved appear with the account and time.

### Access denial

![Access denied for Case 22](screenshots/access-denial.png)

SecondLook denied a direct request to open Case 22.

![Property owner case list](screenshots/screenshots10-owner-case-visibility.png)

The property owner's case list.

### Reports & Analytics

![Violation charts and findings](screenshots/screenshots05-reports.png)

Two violation charts and three findings.

![Reporting questions 1 and 2](screenshots/screenshots06-report-questions.png)

Building rankings and violation types by year.

![Reporting questions 3 through 5](screenshots/screenshots07-report-questions.png)

Recorded durations, open cases, and review outcomes.

### Prediction

![Prediction comparison and type E estimate](screenshots/screenshots07-prediction.png)

Both methods' errors and the estimate for type E.

### Ask SecondLook AI

![Ask SecondLook AI borough answer](screenshots/screenshot_ai_answer.png)

Manhattan leads the imported records with 14,069 violations.

### SQL Developer import verification

![Oracle import totals](screenshots/screenshots09-import-verification.png)

25,000 staged, 24,975 loaded, 25 rejected, and zero pending.

The separate read-only Oracle reconciliation returned **PASS**.

## Submission files

- [Final report](report/20251SEN176_SecondLook_Final_Report.pdf)
- [Analysis notebook](notebooks/SecondLook.ipynb)
- [Oracle SQL scripts](database/)
- [Flask application](web/)
