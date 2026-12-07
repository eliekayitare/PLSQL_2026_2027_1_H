# Lake Burera Water-Level Monitoring System

## Project summary

This project stores, validates, analyzes, and forecasts water-level readings
for Lake Burera's Ntaruka station (station code `294702`). Oracle 21c and PL/SQL
provide the database, validation, role checks, audit history, alerts, and
forecast procedures. A Streamlit application provides the user interface;
Python also provides CSV import, report generation, and read-only local-Ollama
question answering.

The application reports recorded water-level evidence. It does not provide a
live sensor feed, rainfall data, power-generation measurements, or engineering
operating limits.

## Data loading and quality

The verified database snapshot contains 311,972 staged rows:

| Source | Staged | Accepted | Rejected | Missing-value rejections |
|---|---:|---:|---:|---:|
| Historical | 5,997 | 5,997 | 0 | 0 |
| Observers | 1,038 | 1,038 | 0 | 0 |
| Telemetry | 304,937 | 186,535 | 118,402 | 118,402 |

Import reports reconcile the staged, accepted, and rejected totals. Raw
records are staged before PL/SQL validation; rejected rows and their reasons
remain available for review. The historical data has no accepted observations
from 2004 through 2008, so a comparison for that period cannot be calculated
from the available records.

The repository does not contain a verified public source URL or provenance
record for the supplied CSV files. The final academic submission should cite
the actual source and any applicable data-use terms; these must not be inferred
from the measurements.

## Database design and controls

The schema contains 15 application tables covering users and roles, stations
and data sources, imports and observations, forecasts, thresholds, alerts, and
audit history. Read-only reporting views support the application and reports.
PL/SQL responsibilities are consolidated into `PKG_SECURITY`,
`PKG_DATA_VALIDATION`, `PKG_MONITORING`, `PKG_FORECASTING`, `PKG_REPORTING`,
and `PKG_USER_INTERFACE`.

The Streamlit app authenticates application users, checks roles, uses
parameterized queries against reporting views, and sends changes through
protected package procedures. Triggers enforce DML roles, audit relevant
changes, create alerts, and record alert resolution. A unique index allows at
most one open or acknowledged alert for each station and alert type, including
concurrent threshold events.

## Analysis and forecasts

Monthly and seasonal summaries are calculated from accepted records. Calendar
month averages describe observed water levels; they are not rainfall-season
classifications. Historical extrema and period comparisons use accepted
observations and do not fill missing years.

Two stored monthly forecast methods are compared: linear trend regression and
seasonal monthly average. The latest stored runs were created on December 3,
2026, trained through September 2026, and contain monthly targets from October
2026 through March 2027. In that backtest, the seasonal monthly average had a
lower RMSE (0.535238 m) than linear trend regression (0.683962 m). These
forecasts are not daily predictions, a live feed, or evidence of hydropower
feasibility.

Statistical alert bands are derived from telemetry and used to identify
unusual recorded levels. The Q&A can identify continuous low/high periods
lasting at least one hour, splitting periods when readings return inside the
warning bands or the telemetry gap exceeds 30 minutes. These bands are not
safety or engineering limits.

## Natural-language feature

The local Ollama model classifies questions into fixed intents. Python executes
fixed, parameterized read-only queries against reporting views and formats
the results. The model does not generate SQL, receive database rows, or have a
database write path. Supported topics include historical trends, data quality,
monitoring gaps, alert thresholds and history, sustained low/high periods, and
stored monthly forecasts. Unsupported questions about rainfall, power output,
engineering limits, or other stations are refused rather than guessed.

## Application and demonstration

Install dependencies, configure the local `.env`, apply database scripts
`01` through `09` in order, and initialize an application administrator using
`scripts\\initialize_admin.py`. Start the interface with:

```powershell
streamlit run app.py
```

For a demonstration, sign in with an application account and show the
dashboard, historical/seasonal analysis, forecasts, risk alerts, import
quality, and Ask Your System. Demonstrate a supported question and one
unsupported question; make clear that the database snapshot is not live.
Generate the HTML analysis report with `scripts\\generate_analysis.py`; it
prompts for an authorized application login and does not store the password.

## Validation and remaining submission work

- Python compilation passed and all 37 unit tests passed.
- The live Oracle schema reported no invalid objects. The alert triggers
  compiled successfully, and the active-alert uniqueness index is valid.
- The sustained-period query ran against the Oracle dataset and returned
  recorded periods. Streamlit's health endpoint returned `200 ok`, and the
  sign-in page rendered in the browser.
- No authenticated write-path tests were run as part of this validation.
- Add the verified CSV source citation and prepare any course-required
  screenshots or PDF formatting before submission.

The HTML analysis page is generated from Oracle reporting views and is
available as `reports\\analysis.html`. The README contains installation,
database, application, and AI usage instructions.
