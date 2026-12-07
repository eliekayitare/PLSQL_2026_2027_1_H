# Lake Burera Water-Level Monitoring System

An Oracle 21c and PL/SQL project for validating Lake Burera water-level data, managing user access, reporting trends and alerts, and comparing monthly forecast methods. Python scripts provide CSV loading, local Ollama question classification, and HTML charts generated from Oracle reporting views.

## Requirements

- Oracle Database 21c with a project schema
- Python 3.10 or later
- Streamlit for the web application
- Ollama running locally for the natural-language question feature

Install the Python dependencies from this directory:

```powershell
python -m pip install -r requirements.txt
```

Copy `.env.example` to `.env` and set the Oracle connection values for your installation. Keep `.env` private and never commit it.

## Database installation

Run the SQL scripts in order while connected as the project schema owner:

1. `database/01_setup_and_baseline.sql`
2. `database/02_data_management.sql`
3. `database/03_analytics_and_monitoring.sql`
4. `database/04_data_staging.sql`
5. `database/05_security_and_automation.sql`
6. `database/06_data_validation.sql`
7. `database/07_analytics_and_reporting.sql`
8. `database/08_forecasting.sql`
9. `database/09_user_interface.sql`

Initialize the application administrator with a password prompt:

```powershell
python scripts\initialize_admin.py
```

The initializer is located in `scripts\`. It prompts for the application
password and verifies the account without displaying or storing that password.

The initial password must contain at least 12 characters. Do not put it in a SQL file or commit it.

## Data loading and recovery

For a **fresh database**, place the three supplied CSV files in `data\` and run:

```powershell
python scripts\import_data.py
```

The loader stages the records, configures telemetry percentile alert bands, and invokes PL/SQL validation. For an existing installation with batches already staged, do not rerun the CSV importer: sign in through `PKG_USER_INTERFACE` in SQL Developer and use its batch actions instead. Review `show_import_quality` before and after processing. Telemetry percentile bands are statistical anomaly indicators, not engineering safety limits.

## Streamlit web application

Start the application from this directory after installing dependencies and
setting up the `.env` file:

```powershell
streamlit run app.py
```

Sign in with an application account initialized by `PKG_SECURITY`. The web UI
uses an Oracle connection pool, checks active account status and roles through
`PKG_SECURITY`, and delegates writes to the protected `PKG_USER_INTERFACE`
procedures. Its pages cover the dashboard, filtered water monitoring,
historical and seasonal analysis, saved forecasts, risk alerts, import quality,
administrator user management, audit history, and the grounded Ask Your
System chat. The app uses fixed SQL with bind parameters; user questions never
become SQL. The Streamlit deployment/developer toolbar is hidden so the app
shows only project controls.

The UI keeps database connections and application authentication state on the
server. Use the sign-out control when finished. Do not expose the app directly
to the public internet without TLS, deployment secrets, network restrictions,
and an appropriate production session policy.

## SQL Developer interface

After signing in with `PKG_USER_INTERFACE.sign_in`, run the package procedures for dashboard and monthly reports, import quality, open alerts, forecasts, and authorized user or batch actions. `PKG_USER_INTERFACE.show_menu` lists the main calls. Protected actions verify the application account and role in PL/SQL; the database session itself does not replace application sign-in.

Typical sequence for an existing installation:

1. Sign in as the initialized administrator.
2. Configure telemetry bands from the completed telemetry batch.
3. Reprocess the corrected historical batch if required.
4. Process completed pending batches and review the import report.
5. Initialize forecast methods, run a forecast comparison, then review the results.

Review successful changes before issuing `COMMIT`. Use `ROLLBACK` if you do not want to save the current transaction.

## Database architecture

The schema contains 15 application tables:

| Area | Tables | Purpose |
|---|---|---|
| Foundation | `APP_ROLES`, `APP_USERS`, `STATIONS`, `DATA_SOURCES` | Role assignments, application accounts, Ntaruka station and source metadata |
| Import | `IMPORT_BATCHES`, `STAGING_WATER_LEVELS`, `WATER_LEVEL_READINGS`, `REJECTED_RECORDS`, `IMPORT_REPORTS` | Batch lifecycle, raw staging, accepted observations, rejected rows and reconciliation |
| Forecasting and risk | `FORECAST_METHODS`, `FORECAST_RUNS`, `FORECASTS`, `WATER_LEVEL_THRESHOLDS`, `RISK_ALERTS` | Model metadata, validation runs, stored predictions and intervals, statistical bands and alerts |
| Auditing | `AUDIT_LOG` | User-attributed security and data-change history |

Primary/unique keys and foreign keys enforce identities and relationships.
Indexes support repeated source-file checks, recent rejected-record lookups,
alert status/history filters, and time-ordered audit searches. A function-based
unique index permits at most one open or acknowledged alert per station and
alert type, including alerts generated concurrently from readings or forecasts.
Read-only views
include `V_CURRENT_WATER_LEVEL`, `V_WATER_LEVEL_OBSERVATIONS`,
`V_HISTORICAL_EXTREMES`, `V_YEARLY_WATER_LEVELS`,
`V_MONTHLY_WATER_LEVELS`, `V_SEASONAL_WATER_LEVELS`,
`V_IMPORT_QUALITY`, `V_FORECAST_VALUES`, `V_FORECAST_COMPARISON`,
`V_ACTIVE_RISK_THRESHOLDS`, `V_OPEN_RISK_ALERTS`, and
`V_RISK_ALERT_HISTORY`.

The PL/SQL responsibilities are consolidated rather than split into every
package name in some course checklists: `PKG_SECURITY` handles login,
password hashing, role checks, user administration and audit writes;
`PKG_DATA_VALIDATION` manages import batches and bulk validation;
`PKG_MONITORING` configures statistical thresholds;
`PKG_FORECASTING` evaluates and stores forecasts; `PKG_REPORTING` produces
read-only reports; and `PKG_USER_INTERFACE` exposes protected application
actions. Triggers enforce DML roles, record batch/user/reading/forecast/alert
events, generate threshold alerts, and timestamp alert resolution. Reading
changes are summarized per SQL statement so large imports do not create one
audit row per measurement.

## Verified data snapshot

The connected project database contains 311,972 staged records: 5,997
historical rows and 1,038 observer rows were accepted; telemetry contains
186,535 accepted rows and 118,402 missing-value rejections. Import reports
reconcile these counts. There are no accepted observations for 2004–2008, so
the application reports that a drought-period comparison cannot be calculated
from this dataset. Telemetry ends on 2026-09-21; the latest saved forecast runs
were created on 2026-12-03, trained through September 2026, and contain six
monthly targets per method (October 2026–March 2027). Forecasts are not a live
feed and cannot establish hydropower feasibility.

The repository does not document a verified public source URL or provenance
record for the supplied CSV files. Add the actual source citation to the final
submission rather than inferring it from the data contents.

## Charts and findings

After data and forecasts are available, generate the analysis page:

```powershell
python scripts\generate_analysis.py
```

The script asks for an authorized application username and password; it does
not save the password. It writes `reports\analysis.html` using the monthly,
import-quality, and forecast reporting views. Findings are calculated from
the current database contents; they are not hard-coded.

The implementation and validation summary is in
`reports\submission_report.md`.

## Ask the system

Start Ollama and make sure the model tag in `.env` under `OLLAMA_MODEL` is
installed. For example:

```powershell
ollama pull qwen2.5-coder-32k:latest
```

The local model request timeout defaults to 120 seconds to allow for cold
model loading. Set `OLLAMA_REQUEST_TIMEOUT_SECONDS` in `.env` if your machine
needs more or less time.

Run the question tool:

```powershell
python scripts\ask_system.py
```

Ask “What can I ask?” to see the supported topics and data limits.

The assistant supports latest telemetry conditions, recent-period summaries,
yearly and monthly history, calendar-month patterns, import quality, forecast
accuracy, stored monthly forecast values, rejection-reason summaries, rejected
records from the latest import, latest import status, telemetry coverage gaps,
current readings against configured alert thresholds, alert counts by type,
severity and status, sustained low/high telemetry periods, saved forecast
values compared with those thresholds, open alerts, recent alert history, an
integrated operational brief, and a local capabilities/limitations response.
Sustained periods mean readings at or beyond the configured statistical
warning bands for at least one hour; a period is split if telemetry returns
inside the bands or the gap between samples exceeds 30 minutes.
Historical year and date-range questions search accepted records from
HISTORICAL, OBSERVERS, and TELEMETRY sources and identify missing years rather
than filling them. Current-condition and recent-period questions remain limited
to telemetry.
Monitoring-gap answers count intervals longer than the dataset's dominant
15-minute telemetry interval between valid staged timestamps. They report
importer rejections for missing values separately; a long interval is not by
itself proof of a sensor outage or an exact count of missing samples.
Rejected-record details are limited to the latest import and at most 20 rows.
Alert thresholds are statistical anomaly bands, not engineering or
power-generation limits. Forecast comparisons use only saved monthly values;
they cannot determine power feasibility. Open alert records can persist after
the latest reading changes until they are explicitly resolved. The integrated
brief combines the latest stored reading, threshold context, alert history,
latest import, and saved forecasts; it is not an operating recommendation.
It explicitly declines unsupported questions such as rainfall, electricity
generation, engineering operating limits, and other stations.
The stored monthly forecasts are based on the latest completed forecast run;
they are not regenerated by a question. Check their training data date and
target months before using them. The bundled telemetry data ends on
2026-09-21. Daily forecasts are unavailable because no daily forecast run is
stored in the database; the Q&A does not create predictions from raw readings.

Ollama only classifies the question into a fixed intent. Python runs fixed,
parameterized `SELECT` statements against read-only reporting views and formats
the results. The model never receives database rows, generates SQL, or has a
database write path. The data is not a live sensor feed; answers report the
latest available observation timestamp.
For an existing database, apply changed definitions from
`database/03_analytics_and_monitoring.sql`,
`database/05_security_and_automation.sql`, and
`database/07_analytics_and_reporting.sql` before using the complete UI and
reporting features. These scripts add the active-alert uniqueness rule,
auditing and alert improvements, and read-only rejection-details,
staged-timestamp, and active-threshold views.

Run the local Q&A formatting and data-scope tests from this directory:

```powershell
python -m unittest discover -s tests
```
