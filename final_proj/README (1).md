# Traffic Jam Prediction and Road-Work Permit System

INSY 8311 Database Development with PL/SQL, final project.
Student: *your name, ID* · Group: *your group*

## The problem

Road works and incidents are often handled without knowing when traffic will be heavy, so lane closures land in rush hour and cause avoidable jams. This system predicts heavy-traffic hours from historical data, warns traffic officers before forecast jams, and refuses road-work permits during those hours.

## Data

**Metro Interstate Traffic Volume**, UCI Machine Learning Repository, CC BY 4.0:
<https://archive.ics.uci.edu/dataset/492/metro+interstate+traffic+volume>

Hourly westbound traffic on Interstate 94 (Minneapolis–St Paul, USA), October 2012 to September 2018, with weather and public holidays. **48,204 rows**, 9 columns.

## Users and roles

| Role | Can do |
|---|---|
| Road user | View expected traffic and jam hours, ask the AI |
| Traffic officer | Request permits, log and close incidents, acknowledge jam alerts |
| City planner | Request permits, approve or reject permits, make forecasts |
| Admin | Manage users, load data, make forecasts, escalate alerts |

## Business rules

| Rule | Enforced by |
|---|---|
| R1. No road-work permit is approved for a forecast jam hour | trigger `trg_permit_block` |
| R2. Nobody decides a permit they requested | `pkg_planner` + check constraint |
| R3. No two approved closures overlap at the same location | `pkg_officer`, `pkg_planner` |
| R4. Only one open incident per location | `pkg_officer` |
| R5. A jam alert not acknowledged within 2 hours is escalated | `pkg_alerts` |
| R6. Inactive accounts can do nothing; every action checks the role | `pkg_security` |
| R7. A traffic record has a valid hour, a volume of 1–8,000 and no duplicate hour | `pkg_load` + constraints |

## Project files

```
sql/
  00_drop_all.sql         removes tables and sequences (clean rebuild)
  01_tables.sql           17 tables with keys and constraints
  02_sequences.sql        ID sequences (Oracle 11g)
  03_functions.sql        helper functions
  04_packages.sql         all packages (rules, security, load, forecast, roles, interface)
  05_triggers.sql         ID, business and audit triggers
  06_reference_data.sql   roles, permissions, users, roads, locations
  07_views.sql            v_ai_ views: one per question, also used by the AI
  08_load.sql             external table, data load, prediction method 1
  09_tests.sql            the demo script
  10_ai_reader.sql        read-only user for the AI
  install.sql             runs 00-08 in order
notebooks/
  db.py                   database connection (reads .env)
  prediction.ipynb        method 2 (regression), comparison, forecasts saved to Oracle
  analysis.ipynb          answers, charts and the 3 findings
  ask_system.ipynb        AI questions over the v_ai_ views (notebook)
  ask_core.py             the AI logic, shared by the notebook, terminal and web page
  ask_cli.py              ask from the terminal:  python ask_cli.py
  ask_web.py              ask from a web page:    python ask_web.py, then http://localhost:8000
charts/                   chart images saved by the notebooks
requirements.txt          Python packages
.env.example              settings template (copy to .env, never commit .env)
```

## How to run it

1. **As SYSTEM (once):** create the project user, the data folder and the AI user:
   ```sql
   CREATE USER traffic_app IDENTIFIED BY "Traffic2026";
   GRANT CONNECT, RESOURCE, CREATE VIEW TO traffic_app;
   ALTER USER traffic_app QUOTA UNLIMITED ON USERS;
   CREATE OR REPLACE DIRECTORY data_dir AS 'C:\oracle_data';
   GRANT READ, WRITE ON DIRECTORY data_dir TO traffic_app;
   ```
   Copy `Metro_Interstate_Traffic_Volume.csv` into `C:\oracle_data`, then run Part A of `sql/10_ai_reader.sql`.
2. **As TRAFFIC_APP:** open `sql/install.sql` in SQL Developer and press F5. Then run Part B of `sql/10_ai_reader.sql`.
3. **Python** (in the project's top folder):
   ```
   python -m venv .venv
   .venv\Scripts\activate
   pip install -r requirements.txt
   ```
   Copy `.env.example` to `.env` and fill in your passwords and the Oracle Instant Client folder (needed for Oracle 11g). Then run `notebooks/prediction.ipynb`, then `notebooks/analysis.ipynb`.
4. **AI:** install Ollama, run `ollama pull llama3.2`, then from the `notebooks` folder run `ask_system.ipynb`, or `python ask_cli.py` (terminal), or `python ask_web.py` and open http://localhost:8000.
5. **Demo:** `sql/09_tests.sql`, section by section.

## Data cleaning

| Problem found | Rows | Decision |
|---|---|---|
| Same hour repeated because the hour had two weather conditions | 7,548 | Not an error: traffic stored once, each condition stored in `weather_conditions` |
| Exact copies of a row | 17 | Rejected, `DUPLICATE_ROW` |
| Same hour and weather, different temperature (some on daylight-saving nights) | 64 | First reading kept, rest rejected, `DUPLICATE_ROW` |
| Temperature of 0 Kelvin | 10 | Rejected, `IMPOSSIBLE_TEMP` |
| Rainfall of 9,831 mm in one hour | 1 | Rejected, `IMPOSSIBLE_RAIN` |
| Zero vehicles in an hour | 2 | Rejected, `OUTLIER_VOLUME` |
| Holiday marked only at midnight, "None" as text | — | Holiday stored by date so it covers the whole day; "None" means no holiday |
| Temperature in Kelvin | all | Converted to Celsius |
| 10-month gap (Aug 2014 – Jun 2015) | — | Kept as a gap; the regression trains only on data after it |

Every rejected row is kept in `load_rejects` with its reason. *Replace the row counts above with the ones from your own load report.*

*Screenshot: load report*

## Findings

*Paste the 3 findings printed by `analysis.ipynb`, with their numbers.*

*Charts: `charts/q1_hourly_profile.png`, `q2_day_types.png`, `q3_weather.png`, `q4_monthly_jams.png`*

## Prediction

Two methods tested on the same 4 weeks (3–30 Sep 2018): **LAST_WEEK** (same hour one week earlier) and **REGRESSION** (linear regression on weekday-and-hour plus holiday). The method with the smaller average error is used by the system to create jam alerts and to block permits in jam hours (rule R1).

*Paste the error of each method and `charts/prediction_method_errors.png`, `forecast_next_7_days.png`.*

## Screenshots

*Add: ER diagram, a rule blocked and passing, an inactive user stopped, a trigger result, the audit log, an AI answer and an AI refusal.*
