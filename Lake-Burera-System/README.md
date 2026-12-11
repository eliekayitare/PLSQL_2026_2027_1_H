# Lake Burera Water-Level Monitoring, Seasonal Analysis and Prediction System for Hydropower Planning

| Project detail | Value |
|---|---|
| Course | INSY 8311 — Database Development with PL/SQL |
| Student | Mugisha Adore Christian |
| Student ID | 28859 |
**Institution:** Adventist University of Central Africa (AUCA)

## Project overview

This project organizes water-level observations for Ntaruka station on Lake
Burera into an Oracle database and provides tools to validate, analyze, report
on, and forecast those stored measurements. It brings historical, observer, and
telemetry records into a common workflow, keeps rejected import rows with
reasons, and exposes role-controlled pages for monitoring and analysis.

Water-level history can help users understand recorded variation and prepare
questions for operational planning around Ntaruka Hydropower Plant. This system
is a decision-support and academic project: it does not measure live conditions,
calculate electricity generation, set engineering safety limits, or recommend
plant operations. Water level alone is not enough to establish hydropower
feasibility.

## Project objectives

- Monitor stored water-level observations for station `294702` (Ntaruka).
- Summarize historical, monthly, and seasonal patterns where observations exist.
- Validate imported records and retain rejected records with reasons.
- Compare monthly forecast methods and store forecast results.
- Identify readings and stored forecasts outside configured statistical bands.
- Provide role-appropriate dashboards, reports, audit history, and grounded
  answers to supported questions.

## How the system works

```text
CSV files
   |
   v
Python importer ---> Oracle staging tables
                           |
                           v
                  PL/SQL validation
                    /           \
                   v             v
       accepted observations   rejected rows + reasons
                   |
        +----------+-----------+
        |                      |
        v                      v
  Oracle views/packages   PL/SQL forecast and alert logic
        |                      |
        +----------+-----------+
                   v
      Streamlit pages, HTML report, and Q&A
```

The Python importer stages raw rows. PL/SQL checks them and stores accepted
observations separately from rejected rows. Reporting views feed the web
application and analysis report. Forecasts and alerts are stored database
records, not live sensor readings.

## Users and roles

Application role checks are performed in PL/SQL as well as in the web
application.

| Role | Main access |
|---|---|
| **ADMIN** | All pages; create application users and change other users' account status; inspect rejected-row details and audit history; run forecasts; process batches; acknowledge and resolve alerts. |
| **OPERATOR** | Monitoring and reporting pages; process completed import batches; acknowledge and resolve alerts. The Forecasting page is not available to this role. |
| **ANALYST** | Monitoring, historical and seasonal analysis, reporting, and forecast comparison; run new forecasts. No user administration or alert-status actions. |
| **VIEWER** | Read-only monitoring, historical analysis, stored forecast results, risk-alert information, and Ask Your System. No protected write actions. |

Dashboard, Water Monitoring, Historical & Seasonal Analysis, Risk Alerts, Data
Management, and Ask Your System are available to all roles. Forecasting is
available to ADMIN, ANALYST, and VIEWER; only ADMIN and ANALYST can run a new
comparison. Users & Audit is ADMIN-only.

## Technologies

| Technology | Use |
|---|---|
| Oracle Database 21c | Stores application accounts, imports, observations, forecasts, alerts, and audit history. |
| SQL and PL/SQL | Tables, constraints, validation, authorization, reporting views, forecasting, alert generation, and audit triggers. |
| Python 3.10+ and `python-oracledb` | Oracle connectivity, import scripts, report generation, and application backend. |
| Pandas | Tabular analysis and Streamlit data presentation. |
| Streamlit | Role-aware web application. |
| Ollama | Local question-intent classification for Ask Your System. |
| NumPy, Matplotlib, and Seaborn | Exploratory analysis and plots in the Jupyter notebook. |
| Statsmodels and scikit-learn | Holt-Winters model and forecast-error metrics in the notebook. |
| Git and GitHub | Source version control and repository hosting. |

The PL/SQL forecasting package does **not** use the notebook's Holt-Winters
model. Plotly is not used by the current application.

## Data source and coverage

The project uses the Historical, Observers, and Telemetry Stage records for
Ntaruka station (ID `294702`) listed by the
[Rwanda Water Resources Board (RWB) Water Portal](https://www.waterportal.rwb.rw/index.php/location_ng_info/294702).
The portal identifies the station as Ntaruka (Lake Burera), reports the
parameter as Stage in metres, and lists the three source groups and their
coverage dates. The repository does not record a download timestamp or a
separate archival/version manifest for the CSV files.

The bundled CSVs contain **311,972 staged rows**:

| Dataset | Staged rows | Accepted | Rejected for missing water-level value | Published period / available coverage |
|---|---:|---:|---:|---|
| Historical | 5,997 | 5,997 | 0 | Portal period: 1974-01-01 to 2014-08-10; observations are not present in every year. |
| Observer | 1,038 | 1,038 | 0 | 2016-03-20 to 2017-02-28. |
| Telemetry | 304,937 | 186,535 | 118,402 | 2018-02-27 to 2026-09-21. |
| **Total** | **311,972** | **193,570** | **118,402** | Stored data, not a live feed. |

All rows in the bundled files have timestamps; the 118,402 telemetry rejections
are rows with no water-level value, not rows with missing timestamps. Rejected
rows are retained in the database with their source row and validation reason.

Coverage dates describe the earliest and latest records, not continuous
observations. In particular, the historical data has no accepted readings for
2004–2008, so the system cannot calculate or verify water-level conditions for
that period. Other gaps are visible in the notebook's year-coverage and monthly
plots. Telemetry ends on 2026-09-21, so September 2026 is only partially
observed.

Water levels are reported as stage measurements relative to the station's
gauge reference. They should not be interpreted as absolute lake elevation,
engineering thresholds, or power output.

## Database design

The project SQL scripts define 15 application tables. The connected Oracle
schema currently returns 16 rows from `USER_TABLES`: those 15 application
tables plus `DBTOOLS$MCP_LOG`, a SQLcl/MCP tooling log table that is not
defined by the project scripts and is not part of the application data model.

| Area | Tables | Responsibility |
|---|---|---|
| Identity and reference data | `APP_ROLES`, `APP_USERS`, `STATIONS`, `DATA_SOURCES` | Application roles/accounts, monitoring station, and source metadata. |
| Import and validation | `IMPORT_BATCHES`, `STAGING_WATER_LEVELS`, `WATER_LEVEL_READINGS`, `REJECTED_RECORDS`, `IMPORT_REPORTS` | Batch lifecycle, raw staging, accepted observations, retained rejections, and reconciliation totals. |
| Forecasting and risk | `FORECAST_METHODS`, `FORECAST_RUNS`, `FORECASTS`, `WATER_LEVEL_THRESHOLDS`, `RISK_ALERTS` | Forecast method/run metadata, stored predictions, statistical bands, and alert records. |
| Audit | `AUDIT_LOG` | User-attributed security and data-change history. |

Primary keys, foreign keys, unique constraints, check constraints, and indexes
protect identities, relationships, and important data rules. The
[database data model diagram](database/data_model.md) shows the tables and
key relationships.

Core PL/SQL packages:

- `PKG_SECURITY` — login, password hashing, role checks, user administration,
  account status, and audit writes.
- `PKG_DATA_VALIDATION` — import-batch lifecycle, bulk validation, processing,
  and reprocessing.
- `PKG_MONITORING` — configuration of telemetry statistical bands.
- `PKG_FORECASTING` — forecast-method initialization, comparisons, and saved
  forecast runs.
- `PKG_REPORTING` — SQL Developer reporting procedures.
- `PKG_USER_INTERFACE` — protected application and SQL Developer actions.

Database triggers guard protected DML and record account, batch, reading,
forecast, alert, and alert-status events. Reading changes are summarized per
SQL statement rather than written as one audit event per measurement. A
function-based unique index limits each station and alert type to one open or
acknowledged alert at a time.

## Business rules and security

- Login requires an existing **ACTIVE** application account and valid
  credentials. Account statuses are `ACTIVE`, `INACTIVE`, and `LOCKED`.
- Protected operations check the signed-in user's role in PL/SQL.
- User creation requires a password of at least 12 characters. The initial
  administrator is configured through a password prompt, not a committed SQL
  password.
- Import validation checks station codes, timestamps, numeric water-level
  values, and duplicate observations. Invalid records remain in
  `REJECTED_RECORDS` with reasons rather than being silently discarded.
- Import reports reconcile accepted and rejected rows.
- Forecast horizons are limited by PL/SQL to 1–12 months, and the forecast
  package requires sufficient monthly telemetry history. The current web input
  allows selecting up to 24 months; values above 12 are rejected by the
  database.
- Threshold bands are calculated from telemetry percentiles. They are
  statistical anomaly indicators, not engineering or hydropower safety limits.
  When an ADMIN configures bands, the monitoring package also checks stored
  telemetry and can create a critical alert for the latest unalerted reading
  at or below the new low-critical threshold.
- New reading and forecast inserts can generate alerts through database
  triggers. Alert status changes and resolutions are recorded.
- The Q&A feature refuses topics that the stored data cannot support rather
  than inventing observations or power-generation results.

## Project structure

```text
Lake-Burera-System/
├── .env.example                  # Safe configuration template; no real secret
├── .streamlit/
│   └── config.toml               # Streamlit UI configuration
├── app.py                        # Streamlit application
├── data/
│   ├── historical.csv
│   ├── observer.csv
│   └── telemetry.csv
├── database/
│   ├── 01_setup_and_baseline.sql
│   ├── 02_data_management.sql
│   ├── 03_analytics_and_monitoring.sql
│   ├── 04_data_staging.sql
│   ├── 05_security_and_automation.sql
│   ├── 06_data_validation.sql
│   ├── 07_analytics_and_reporting.sql
│   ├── 08_forecasting.sql
│   ├── 09_user_interface.sql
│   └── data_model.md
├── notebooks/
│   └── lake_burera_analysis.ipynb # Exploratory analysis and model comparison
├── reports/
│   └── analysis.html             # Generated HTML analysis report
├── screenshots/
│   ├── dashboard.png
│   ├── water-monitoring.png
│   ├── historical-seasonal-analysis.png
│   ├── ask-your-system-processing.png
│   └── user-management.png
├── scripts/
│   ├── ask_system.py
│   ├── generate_analysis.py
│   ├── import_data.py
│   └── initialize_admin.py
└── tests/
    ├── test_ask_system.py
    └── test_streamlit_app.py
```

## Installation and setup

### Prerequisites

- Oracle Database 21c and a project schema with permission to create the
  required tables, packages, views, indexes, and triggers.
- Python 3.10 or later.
- SQL Developer, SQLcl, or another Oracle SQL client.
- Ollama installed locally if using Ask Your System.

### Install Python packages

From PowerShell, open the project directory and create a virtual environment:

```powershell
Set-Location .\Lake-Burera-System
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
```

Install the application dependencies:

```powershell
python -m pip install "oracledb>=2.0" "python-dotenv>=1.0" "pandas>=2.0" "streamlit>=1.40"
```

To run the analysis notebook, install its additional packages:

```powershell
python -m pip install numpy matplotlib seaborn statsmodels scikit-learn ipykernel
```

### Configure Oracle and the application

Copy the safe template and edit `.env` with your own connection settings:

```powershell
Copy-Item .env.example .env
```

Set `ORACLE_USER`, `ORACLE_PASSWORD`, and `ORACLE_DSN` in `.env`. Set
`APP_USERNAME` if you want scripts to prefill the application username. For
Ask Your System, set `OLLAMA_URL`, `OLLAMA_MODEL`, and optionally
`OLLAMA_REQUEST_TIMEOUT_SECONDS`. Keep `.env` private and never commit it.

### Create the database

Connect as the project schema owner and run the SQL scripts in order:

1. `database/01_setup_and_baseline.sql`
2. `database/02_data_management.sql`
3. `database/03_analytics_and_monitoring.sql`
4. The `CREATE TABLE STAGING_WATER_LEVELS` block in
   `database/04_data_staging.sql`
5. `database/05_security_and_automation.sql`
6. `database/06_data_validation.sql`
7. `database/07_analytics_and_reporting.sql`
8. `database/08_forecasting.sql`
9. `database/09_user_interface.sql`

The staging script also contains a diagnostic query and an interactive
forecast demonstration after its table definition. Do not run that trailing
demonstration as part of schema creation: it requires the packages from steps
5–9, imported telemetry, and enough history to forecast.

Initialize the application administrator:

```powershell
python scripts\initialize_admin.py
```

Choose and confirm a password of at least 12 characters at the hidden prompt.
The initializer verifies the account without printing or storing the password.

### Load the bundled data

For a **fresh database only**, run:

```powershell
python scripts\import_data.py
```

The importer prompts for application sign-in, stages the three CSV files,
validates them through PL/SQL, configures telemetry percentile bands, and
processes the batches. Review the import report afterwards. Do not rerun this
CSV importer against an already loaded database; use the protected batch
actions to process or reprocess existing batches.

## Running the application and reports

Start the website from the `Lake-Burera-System` directory:

```powershell
streamlit run app.py
```

Sign in with an application account. The application pages provide:

- **Dashboard:** latest stored reading, telemetry summaries, unresolved alerts,
  trend, recent readings, and latest saved forecast.
- **Water Monitoring:** source/date filtering, threshold context, charts, and
  CSV export.
- **Historical & Seasonal Analysis:** yearly summaries, extremes, calendar
  month patterns, selected measurements, and a 2004–2008 data-availability
  check.
- **Forecasting:** backtest history, saved monthly predictions and intervals,
  actual-versus-predicted values, and authorized forecast runs.
- **Risk Alerts:** configured statistical bands, alert history, and authorized
  acknowledgement/resolution.
- **Data Management:** import quality and authorized batch processing.
- **Users & Audit:** ADMIN-only account management and audit history.
- **Ask Your System:** answers to supported questions based on stored data.

## Application screenshots

These screenshots show the Streamlit interface. Displayed readings and account
rows reflect the database state when the images were captured.

### Dashboard

![Dashboard with latest telemetry metrics and trend](screenshots/dashboard.png)

### Water monitoring

![Water Monitoring page with source and date filters](screenshots/water-monitoring.png)

### Historical and seasonal analysis

![Historical and Seasonal Analysis page with yearly observations](screenshots/historical-seasonal-analysis.png)

### Ask Your System

![Ask Your System page while a question is processing](screenshots/ask-your-system-processing.png)

This image was captured while the request was still processing; it demonstrates
the interface, not a completed answer.

### User management

![Admin user-management page](screenshots/user-management.png)

Generate or refresh the HTML analysis report with an authorized application
account:

```powershell
python scripts\generate_analysis.py
```

The report is written to `reports\analysis.html`. The SQL Developer interface
is available through `PKG_USER_INTERFACE`; review successful changes and use
`COMMIT` to save or `ROLLBACK` to undo the current transaction.

## Data analysis and forecasting

The [Jupyter notebook](notebooks/lake_burera_analysis.ipynb) loads all three
CSV files, normalizes timestamps, checks missing values and overlaps, plots
monthly averages, examines seasonal patterns and data coverage, and compares
two notebook forecasting models.

### Notebook results

1. **Calendar-month variation:** across the combined valid observations, June
   has the highest average calendar-month level (about **1.0964 m**) and
   September the lowest (about **0.4432 m**). This is descriptive: the sources
   have different sampling frequencies and coverage, so it is not a
   source-balanced or causal seasonal analysis.
2. **2004–2008 coverage:** the historical dataset has **zero observations**
   in this period. No average, drought comparison, or conclusion about actual
   water conditions during those years can be calculated from this dataset.
3. **Notebook forecast comparison:** on its shared 12-month holdout
   (October 2025–September 2026), Seasonal Naive scored MAE **0.7038 m** and
   RMSE **0.8762 m**; Holt-Winters scored MAE **0.7523 m** and RMSE
   **0.9143 m**. Seasonal Naive was lower on both metrics in this test only.
   The test's final month is partial because telemetry ends on September 21,
   2026; these scores do not guarantee future accuracy.

The notebook uses Seasonal Naive and additive, damped-trend Holt-Winters
Exponential Smoothing. Separately, `PKG_FORECASTING` in PL/SQL compares a
seasonal monthly-average method with a linear-trend method. Do not describe
these as the same two models. The database package reports MAE, RMSE, and
MAPE for its own backtest; lower MAE/RMSE indicate smaller errors on that
comparison period.

## Ask Your System

The local Ollama model classifies a question into a supported intent. Python
then runs fixed, parameterized `SELECT` statements against reporting views and
formats the returned records. The model does not receive database rows or
generate SQL. The assistant can answer supported questions about:

- Latest telemetry and recent-period summaries.
- Historical yearly/date-range results, extremes, and calendar-month patterns.
- Import totals, latest batch status, rejection reasons, and limited rejected
  row details.
- Telemetry timestamp gaps, reported separately from rejected missing values.
- Configured statistical thresholds, alert counts/history, and sustained
  threshold periods.
- Stored monthly forecasts, forecast comparison metrics, and forecast values
  compared with statistical bands.
- An integrated operational brief and its own capabilities/limitations.

It declines questions the project data cannot support, including rainfall,
weather, electricity generation, engineering operating limits, other stations,
and daily forecasts that are not stored. It reports stored observations, not
live sensor values.

**Database-account limitation:** the web application connects with the Oracle
credentials configured in `.env`. The Q&A code uses fixed reads from reporting
views, but the project has not been configured or verified to connect through
a separate least-privilege Oracle read-only account. Do not claim that a
separate AI database account is in place.

To use the standalone question script, configure and start local Ollama with
the model set in `.env`, then run:

```powershell
python scripts\ask_system.py
```

## Limitations

- The application reads imported database records; it is not a live telemetry
  connection.
- **118,402** telemetry rows have timestamps but no water-level value and are
  rejected with a reason. Long timestamp gaps are not proof of an outage or an
  exact count of missing samples.
- Historical coverage is irregular. There are no accepted observations for
  2004–2008, and a published start/end date does not mean data exists for every
  intervening period.
- Water-level values are stage relative to the gauge reference, not absolute
  lake elevations or engineering limits.
- Thresholds are statistical indicators, not safety or hydropower operating
  limits.
- Monthly forecasts depend on the accepted telemetry history and are not daily
  forecasts, live predictions, or generation estimates.
- Forecast evidence comes from limited test periods; results can change with
  new observations.
- The current Forecasting page permits entering more than the PL/SQL maximum
  of 12 months; the database rejects horizons above 12.

## Future improvements

- Record data download dates, version details, checksums, and reproducible
  source provenance.
- Integrate verified rainfall, inflow, and hydropower generation data to
  support richer analysis.
- Add and validate observations to improve coverage of historical gaps.
- Evaluate forecast models using multiple rolling test periods and complete
  test months.
- Add more monitoring stations and station-specific data-quality checks.
- Configure and verify a dedicated least-privilege Oracle read-only account for
  analytical Q&A.

## Tests

From the project directory, run the Q&A and Streamlit tests with:

```powershell
python -m unittest discover -s tests
```

These tests cover supported question routing and data-scope safeguards, answer
formatting, role-scoped page access, and the unauthenticated login screen. They
do not replace testing against the target Oracle installation.
