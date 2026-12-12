# Traffic Jam Prediction and Road-Work Permit System

INSY 8311 Database Development with PL/SQL, final project.

| | |
|---|---|
| **Student** | IRABIZI Yannick Noah |
| **Student ID** | 20252SEN113 |
| **Group** | H |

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

## Database design

17 tables with primary keys, foreign keys and named check constraints (`sql/01_tables.sql`).

![ER diagram](erd.svg)

## Project files

```
20252SEN113_IRABIZI_Yannick_noah_finalproject.pdf   project proposal
README.md                 this document
erd.svg                   ER diagram
video.mp4                 demo video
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
  analysis.ipynb          method 2 (regression), method comparison, 7-day forecast saved to Oracle
  ask_system.ipynb        AI questions over the v_ai_ views (notebook)
  ask_core.py             the AI logic, shared by the notebook, terminal and web page
  ask_cli.py              ask from the terminal:  python ask_cli.py
  ask_web.py              ask from a web page:    python ask_web.py, then http://localhost:8000
charts/
  q1_hourly_profile.png         Q1 traffic by hour and day type
  q2_day_types.png              Q2 working days, weekends, holidays
  q3_weather.png                Q3 rain and snow
  q4_monthly_jams.png           Q4 jam hours per month
  prediction_test_week.png      both methods against real traffic
  prediction_method_errors.png  error of each method
  forecast_next_7_days.png      forecast 1-7 Oct 2018 with jam hours
requirements.txt          Python packages
.env.example              settings template (copy to .env, never commit .env)
```

## How to run it

1. **As SYSTEM (once):** create the project user and the data folder:
   ```sql
   CREATE USER traffic_app IDENTIFIED BY "Traffic2026";
   GRANT CONNECT, RESOURCE, CREATE VIEW TO traffic_app;
   ALTER USER traffic_app QUOTA UNLIMITED ON USERS;
   CREATE OR REPLACE DIRECTORY data_dir AS 'C:\oracle_data';
   GRANT READ, WRITE ON DIRECTORY data_dir TO traffic_app;
   ```
   Copy `Metro_Interstate_Traffic_Volume.csv` into `C:\oracle_data`. Then run the first two statements of `sql/10_ai_reader.sql` (`CREATE USER ai_reader` and `GRANT CREATE SESSION`).
2. **As TRAFFIC_APP:** open `sql/install.sql` in SQL Developer and press F5. Then run the PL/SQL block of `sql/10_ai_reader.sql`, which grants SELECT on every `v_ai_` view to `ai_reader`.
3. **Python** (in the project's top folder):
   ```
   python -m venv .venv
   .venv\Scripts\activate
   pip install -r requirements.txt
   ```
   Copy `.env.example` to `.env` and fill in your passwords and the Oracle Instant Client folder (needed for Oracle 11g). Then run `notebooks/analysis.ipynb`.
4. **AI:** install Ollama, run `ollama pull llama3.2`, then from the `notebooks` folder run `ask_system.ipynb`, or `python ask_cli.py` (terminal), or `python ask_web.py` and open http://localhost:8000.
5. **Demo:** `sql/09_tests.sql`, section by section.

## Workflow

1. **Load:** the CSV is read through an external table into staging.
2. **Clean:** `pkg_load` (BULK COLLECT and FORALL) splits each hour into a traffic record and its weather conditions, rejects invalid rows with a reason and prints a load report.
3. **Forecast:** two methods predict the next 7 days hour by hour; both are stored with their error on 4 known weeks.
4. **Alert:** trigger `trg_jam_alert` creates a jam alert when a forecast hour of the method in use reaches the jam threshold.
5. **Request:** a traffic officer requests a road-work permit for a location, date and hours.
6. **Decide:** a city planner approves or rejects it; `trg_permit_block` refuses approval in a forecast jam hour.
7. **Ask:** a road user checks expected traffic or asks the AI, which reads only from the `v_ai_` views.
8. **Record:** every change and decision is written to the audit table with who, what and when.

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

Every rejected row is kept in `load_rejects` with its reason. The load report is printed by `EXEC pkg_ui.run_load(fn_user_id('admin_grace'), 'Y');` (demo step 5 in `09_tests.sql`) and can be read later from the view `v_ai_load_quality`.

## Findings

All figures below use working-day daytime traffic (07:00–18:59) unless stated otherwise. A **jam hour** is an hour with 6,000 vehicles or more.

### Q1. When is traffic heaviest?

![Q1 hourly profile](charts/q1_hourly_profile.png)

On working days traffic has two peaks: the morning rush at 07:00 and the evening rush at 16:00–17:00. These are the only hours forecast to pass the 6,000 jam threshold in the week of 1–7 October 2018. Weekends have no rush-hour peak and rise slowly to a flat afternoon of about 4,300–4,600 vehicles per hour.

### Q2. How much lower is traffic on public holidays?

![Q2 day types](charts/q2_day_types.png)

**Finding 1: public holidays carry 31% less daytime traffic than working days.** A working day averages 5,288 vehicles per hour, a public holiday 3,660 (1,628 fewer). A holiday behaves like a weekend (3,740), so the system treats holidays separately in the regression; a forecast based only on the weekday would predict a rush hour that never comes.

### Q3. Do rain and snow change traffic?

![Q3 weather](charts/q3_weather.png)

**Finding 2: snow cuts traffic by about 16%, rain barely changes it.**

| Weather | Avg vehicles/hour | Change vs dry | Hours |
|---|---|---|---|
| No rain | 5,291 | — | 13,009 |
| Light rain (≤ 2.5 mm/h) | 5,252 | −39 (−0.7%) | 667 |
| Heavy rain (> 2.5 mm/h) | 5,070 | −221 (−4.2%) | 98 |
| No snow | 5,289 | — | 13,759 |
| Snow | 4,449 | −840 (−15.9%) | 15 |

Snow is based on only 15 recorded hours, so that figure is a strong hint rather than a firm result. Rain is not a reason to change the permit rules.

### Q4. How many jam hours per month, and is the number rising?

![Q4 monthly jams](charts/q4_monthly_jams.png)

**Finding 3: jam hours follow the seasons and are not rising.** Between 1.4% (July 2016) and 12.8% (mid-2013) of recorded hours in a month are jams. The share rises and falls within each year (low months 1–5%, busy months 10–13%). The 2018 peak (10.6%) is below the 2013 peak (12.8%), so there is no upward trend.

## Prediction

Two methods were tested on the same 4 weeks (3–30 Sep 2018, 672 hours):

- **LAST_WEEK** (PL/SQL, `pkg_forecast`): the same hour one week earlier.
- **REGRESSION** (scikit-learn, `analysis.ipynb`): linear regression on weekday-and-hour plus a public-holiday flag, trained on 11 Jun 2015 – 31 Aug 2018 (after the data gap, before the test weeks).

| Method | Test hours | Average error (MAE, vehicles/hour) | Used by the system |
|---|---|---|---|
| REGRESSION | 672 | **233.43** | Yes |
| LAST_WEEK | 672 | 289.46 | No |

The regression is off by **56 vehicles per hour less** on average (19% smaller error), so the system uses it to create jam alerts and to block permits in jam hours (rule R1). Both errors are stored in Oracle and shown in `v_ai_method_errors`.

![Prediction method errors](charts/prediction_method_errors.png)

![Forecasts against real traffic in a test week](charts/prediction_test_week.png)

### Forecast for 1–7 October 2018

![Forecast next 7 days](charts/forecast_next_7_days.png)

The regression forecasts **11 jam hours**, all on working days (Mon 1 – Fri 5 Oct), and the trigger created **11 jam alerts**:

| Day | Forecast jam hours (vehicles) |
|---|---|
| Mon 1 Oct | 16:00 (6,098) |
| Tue 2 Oct | 07:00 (6,079), 16:00 (6,419) |
| Wed 3 Oct | 07:00 (6,129), 16:00 (6,441), 17:00 (6,062) |
| Thu 4 Oct | 07:00 (6,269), 16:00 (6,441), 17:00 (6,045) |
| Fri 5 Oct | 07:00 (6,035), 16:00 (6,091) |

A road-work permit that covers any of these hours is refused by `trg_permit_block`. Night-time work (for example 01:00–04:00) is allowed.

## AI assistant

The AI acts as the project's SQL developer. It turns a question into one SELECT over the `v_ai_` views, Python checks that the query is a single SELECT reading only those views, the query runs as `AI_READER` (an Oracle user that can only SELECT from the views), and the AI answers from the returned rows only.

| Question type | What happens |
|---|---|
| Answerable from the data | SQL is run and the answer cites the source views |
| About the system but not in the data (e.g. accidents in 2017) | Model replies `NONE`, the user is told the data does not hold it |
| Off topic (e.g. tomorrow's weather) | Model replies `OFF_TOPIC`, the question is refused |
| Attempt to change data or read tables | Blocked by Oracle: `AI_READER` has no other privileges |

## Demo

`video.mp4` shows the full demo. `sql/09_tests.sql` contains each step:

| Part | Shows |
|---|---|
| Setup | Resets alerts, incidents and permits; `officer_eric` set INACTIVE |
| Keys | Primary keys, foreign keys and named checks per table |
| Load | Data load, load report and rejected rows with their reasons |
| R1 | Permit in a jam hour (Tue 2 Oct 15:00–17:00) refused by `trg_permit_block` |
| R3 | Night permit approved; overlapping permit at the same location refused |
| R2 | Planner cannot approve a permit they requested; another planner can |
| Rejection | Permit rejected without a note (refused), then with a note |
| R4 | Second open incident at a location refused; allowed after the first is closed |
| R5 | Alerts escalated after 2 hours unacknowledged; acknowledging twice refused |
| R7 | Volume of 9,500 blocked by a constraint |
| R6 | Inactive officer stopped; road user cannot approve; `e_access_denied` caught; menus differ by role; deactivated user stopped; admin cannot deactivate themselves |
| Triggers and audit | Forecasts, alerts, incident durations, trigger list and the audit log |
| Live change | Method comparison, expected traffic and a permit request in a jam hour |
