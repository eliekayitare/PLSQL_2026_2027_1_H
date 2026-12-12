# Cyber Incident Tracker

**Student:** Christian KARURANGA  
**Student ID:** 27839  
**Project type:** Oracle PL/SQL with a Streamlit presentation UI (Option A) and SQL Developer / SQLcl package interface (Option B)

This project turns the proposal into a database-first incident review system using the real AWS honeypot attack observations supplied with the workspace. It supports import and cleaning, analyst investigations, audit history, role-based actions, aggregate reporting, a historical volume forecast and a read-only natural-language question feature.

## Project contents

- `sql/` â€” schema, reference data, trusted login context, business packages, triggers, ETL, reporting views, user interface, grants and setup scripts.
- `data/raw/` â€” the original Kaggle CSV (about 48.85 MB), unmodified.
- `data/analysis_summary.json` â€” machine-readable data-quality, descriptive and forecast results.
- `python/analyze_dataset.py` â€” reproduces the source-data analysis and summary.
- `python/ask_system.py` â€” AI question feature with fixed read-only queries over approved views.
- `streamlit_app.py` â€” small dashboard, grounded Q&A, forecast comparison, incident actions, and import page. Actions call role-checked PL/SQL packages.
- `FIXES.md` — bugs found and fixed when the scripts were first run on Oracle 21c XE.
- `PRESENTATION_GUIDE.md` â€” Oracle connection setup, account configuration, launch steps, optional local AI model, and a presentation flow.
- `BEGINNER_ORACLE_SETUP.html` â€” beginner tutorial with an eight-step checklist, progress bar, and saved checkboxes for SQL Developer and app setup.
- `.env.example` â€” safe template for local Oracle connection settings; copy to `.env` and fill in your own credentials.
- `notebooks/cyber_incident_analysis.ipynb` â€” charts, forecasting comparison, save-forecast action and AI question workflow.
- `screenshots/` â€” findings charts and SQL Developer interface preview for this README.
- `outputs/Cyber_Incident_Tracker_Report.pdf` â€” short report describing the design, cleaning, findings and forecast.

## Real source data

The source is [AWS Honeypot Attack Data on Kaggle](https://www.kaggle.com/datasets/casimian2000/aws-honeypot-attack-data), marked CC0/public domain. It contains 451,581 observations covering March 3 to September 8, 2013. The project preserves each row as an observation. It flags repeated normalized fingerprints instead of deleting them because minute-resolution timestamps do not establish that repeated rows are ingestion errors.

### Data quality decisions

| Source issue | Treatment |
| --- | --- |
| 83 nonblank trailing-field rows | All matched the known unquoted `Washington, D.C.` comma shift. The PL/SQL ETL reconstructs the locale and shifts the remaining fields back to their intended columns. An unrecognized trailing field is rejected with its raw staged record and reason. |
| 406,770 missing event types | Kept as `UNKNOWN`; the project does not infer an event type. |
| 44,811 missing source ports and 44,811 missing destination ports | Kept `NULL`; not converted to zero. |
| 108,030 exact raw repeats after the first copy | Kept as separate observations and flagged by a normalized SHA-256 fingerprint. |
| Missing location names or coordinates | Kept as unknown/`NULL`. Where a country code has another row with a country name, the ETL uses that reference label; it does not infer a location from an IP. |
| Malformed time, protocol, port, IP or event type | Rejected with a code and readable reason; the raw row remains in staging and the reject table. |

The 83 malformed address strings are repaired only when the pattern exactly matches `Washington` plus `D.C.`. Data before/after counts and validation totals are in `data/analysis_summary.json`.

## Database design and roles

There are 20 related application tables: app roles, users and assignments; monitored hosts, countries, protocols, event types, statuses, severities and source IPs; import batches, raw staging and rejected rows; incidents, notes, daily summaries and alerts; forecasts; and incident/action history. Each table has a primary key or composite primary key, and relationships use foreign keys and check constraints.

| Application role | Main permitted work |
| --- | --- |
| Security Analyst | Review dashboard and reports, investigate events, add notes, change allowed incident statuses, acknowledge alerts and save forecasts. |
| IT Administrator | Review incidents and alerts, add notes, change status and manage monitored hosts. |
| System Administrator | Bootstrap the first account, administer application users and roles, maintain reference data, import data and use administrative actions. |
| Data Importer | Stage and promote source batches, review import results and maintain ingestion dimensions. |
| Decision Maker | Read aggregate reports and forecasts. |

All callable application actions check an active application account and an assigned application role in PL/SQL. Table triggers also check direct DML from SQL Developer. Account, role grant/revocation, status, investigation, import, forecast and other user actions are recorded with an actor and timestamp. Application users are stored separately from database login users. Accounts are deactivated instead of deleted. Do not grant application users direct table DML.

## Rules and automatic actions

- New incidents require an event time, monitored host, protocol and event type; source event attributes and calculated severity are immutable.
- Protocols must be TCP, UDP or ICMP; ports must be whole numbers from 0 through 65,535; IPv4 octets must be in range; coordinates must be within latitude/longitude bounds.
- Status transitions are `NEW -> INVESTIGATING -> RESOLVED -> CLOSED`; reopening a resolved incident requires IT Administrator or System Administrator. Status changes require a reason.
- Notes are append-only; incident rows, raw staging, rejects and history cannot be deleted through normal application actions.
- Four automatic event actions: calculate severity on incident insert; update per-host/day totals; open an alert for high/critical service targets; set/clear resolution time during a valid status transition. A separate forecast trigger creates an alert if a saved forecast exceeds its training-period threshold.
- Incident changes, user actions, import decisions and forecast saves are recorded with an actor and timestamp.

## Install and run in Oracle

Target: Oracle Database 19c or later. The scripts were executed and fixed against Oracle 21c XE (see FIXES.md); the full CSV imported with 451,581 rows loaded and 0 rejected.

### Quick path on a local Oracle XE (you are your own DBA)

1. Create `C:\cyber_data` and copy the CSV into it.
2. As SYS in the pluggable database, run `sql/00_dba_setup_local_xe.sql`. It creates `CYBER_OWNER`, the `DATA_DIR` directory (pointing at `C:\cyber_data`) and the reader/writer accounts, and asks for the three passwords. Example: `sqlplus sys@localhost:1521/XEPDB1 as sysdba @sql/00_dba_setup_local_xe.sql`
3. As `CYBER_OWNER`, run `sql/install.sql`, then `sql/07_external_table.sql`, then `sql/10_view_only_grants.sql`.
4. Run `sql/create_admin_and_user.sql`. It creates the first administrator and one analyst account for the web app in a single step (passwords are typed at visible prompts, 12+ characters, letters and digits only).
5. Copy `.env.example` to `.env` and fill in the reader/writer passwords. `CYBER_SCHEMA=CYBER_OWNER` tells the app which schema owns the packages and views.
6. Start the app (`streamlit run streamlit_app.py`), sign in as the administrator, and run **Import data** once. Wait for the status `PROMOTED`; running the import twice loads the data twice.

See `FIXES.md` for the changes needed to run the scripts on a real Oracle database.

1. Copy `data/raw/AWS_Honeypot_marx-geo.csv` to a folder accessible to the **database server process**. An external table reads a server-side path, not a path on the student's laptop.
2. Ask the DBA to create and grant the server directory. Example (replace the path and schema):

   ```sql
   CREATE OR REPLACE DIRECTORY DATA_DIR AS '/path/on/oracle-server/cyber-data';
   GRANT READ, WRITE ON DIRECTORY DATA_DIR TO <PROJECT_SCHEMA>;
   GRANT CREATE ANY CONTEXT TO <PROJECT_SCHEMA>;
   ```

3. Open SQL Developer as the project schema owner. Run `sql/install.sql` with **Run Script (F5)**. It creates the 20 tables, seeds references, sets up the trusted session context and compiles PL/SQL packages, triggers and read-only views.
4. Run `sql/07_external_table.sql` with F5 after the DBA creates `DATA_DIR`. Keep the CSV filename exactly `AWS_Honeypot_marx-geo.csv` in that directory. Oracle also writes its physical-record reject and load log files there.
5. Create the initial application administrator with `sql/bootstrap_admin.sql` (F5). Use a password of at least 12 characters. Bootstrap succeeds only while `APP_USERS` is empty.
6. Log in and print the interface menu:

   ```sql
   SET SERVEROUTPUT ON
   BEGIN
     cyber_ui_pkg.login('YOUR_ADMIN_USERNAME', 'YOUR_PASSWORD');
     cyber_ui_pkg.show_menu;
   END;
   /
   ```

7. Grant application roles using `CYBER_UI_PKG.REGISTER_USER` or `ASSIGN_ROLE`. An importer or administrator stages and promotes the CSV using:

   ```sql
   VARIABLE batch_id NUMBER
   BEGIN
     cyber_ui_pkg.import_kaggle_file('AWS_Honeypot_marx-geo.csv', :batch_id);
     DBMS_OUTPUT.PUT_LINE('Batch ID: ' || :batch_id);
   END;
   /
   BEGIN
     cyber_ui_pkg.show_import_report(:batch_id);
   END;
   /
   ```

8. Run `CYBER_UI_PKG.DASHBOARD` and `CYBER_UI_PKG.ANSWER_PROPOSAL_QUESTIONS` for formatted SQL Developer results. System Administrators manage roles with `CYBER_UI_PKG.ASSIGN_ROLE` and `REVOKE_ROLE`. In Python, install `requirements.txt` and run the notebook for charts, the forecasting comparison and natural-language questions.

For the Streamlit presentation interface, follow [PRESENTATION_GUIDE.md](PRESENTATION_GUIDE.md). It keeps business rules in PL/SQL, uses approved views for read-only charts and AI questions, and displays Oracle's validation errors in the page.

### Optional least-privilege Python accounts

Before running `sql/10_view_only_grants.sql`, have the DBA create `CYBER_AI_READER` and `CYBER_ANALYST_WRITER` with `CREATE SESSION`. The reader receives SELECT only on `VW_AI_*` aggregates and EXECUTE on `CYBER_AI_AUTH_PKG` (a narrow read-only login/role-check package). The writer receives package execution for the role-checked user interface and importer. Neither account receives direct table DML. Configure connection values with `CYBER_AI_DSN`, `CYBER_AI_USER`, `CYBER_AI_PASSWORD`, `CYBER_WRITER_DSN`, and `CYBER_WRITER_PASSWORD`; app user and password can be entered at prompts.

For the question feature, install [Ollama](https://ollama.com/) locally and download a small model such as `llama3.2:3b`. The question router uses fixed queries against approved views, never interpolates question text into SQL, and starts a read-only transaction. If the model is not available or its numeric claims cannot be grounded in the returned rows, a deterministic view-based response is used.

## Findings from the full supplied CSV

1. China accounts for 191,394 observations (42.38%); the United States has 90,005 (19.93%). These are source IP geolocation labels in the dataset, not verified attacker identities.
2. TCP is the most frequent protocol with 327,991 observations (72.63%). TCP destination port 1433 is the largest protocol/port group with 109,425 observations (24.23%).
3. `groucho-tokyo` has 126,189 observations (27.94%), the most of the nine monitored hosts. The busiest day is July 24, 2013 with 13,474 observations.
4. The event type is missing for 406,770 rows (90.08%). This limits event-type conclusions, so these rows remain `UNKNOWN`.

![Events by source country](screenshots/country_findings.png)

![Observed daily event counts and forecast](screenshots/daily_volume_forecast.png)

![Forecast method comparison](screenshots/forecast_methods.png)

![Option B SQL Developer workflow preview](screenshots/sql_developer_interface_preview.png)

## Forecast

The target is the next calendar day's observation count. A chronological split uses the first 152 days for training and the last 38 for holdout evaluation. The last-day naive method has MAE 763.342 and RMSE 2,203.998; the trailing seven-day mean has MAE 1,115.004 and RMSE 2,291.054. The selected last-day method forecasts 691 observations for September 9, 2013 from the September 8 count. The training-period 90th-percentile review threshold is 2,526.5, so this saved historical forecast does not create an alert. This is an educational forecast on old honeypot observations, not current threat intelligence.

## AI question examples

- â€œWhich countries have the most recorded events?â€
- â€œWhat protocols were observed?â€
- â€œWhich destination port has the most events?â€
- â€œWhat is the date range in the imported data?â€
- â€œWhich recorded hour has the most observations?â€
- â€œWhat was the latest saved forecast?â€
- â€œHow many rows were rejected?â€

The system answers only facts exposed by the approved aggregate views. It cannot query raw incidents or write data through the AI database account.

## Reproducibility and deliverables

- Rerun `python/analyze_dataset.py` to regenerate the raw-data summary.
- Run `python/build_artifacts.py` to rebuild the charts and PDF report from that summary.
- Run `python/build_project_zip.py` to rebuild the complete submission archive.
- Open `notebooks/cyber_incident_analysis.ipynb` to generate charts from the database's approved views and compare forecasts.
- Read `outputs/Cyber_Incident_Tracker_Report.pdf` for the short report.
- See `screenshots/` for the report and README visuals.
- See `data/README.md` for source and file details.

## Source

Kaggle, [AWS Honeypot Attack Data](https://www.kaggle.com/datasets/casimian2000/aws-honeypot-attack-data), CC0/public domain. The file was provided locally at `C:\Users\Chance\Documents\data\AWS_Honeypot_marx-geo.csv` and copied unchanged into this project.
