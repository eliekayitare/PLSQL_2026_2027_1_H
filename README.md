# RTS-IMDS: Road Traffic Safety & Incident Management Database System

INSY 8311 Database Development with PL/SQL, AUCA. Student: Irakoze Prince (20252SEN131). Instructor: Elie Kayitare.

Traffic police record crashes on paper or in scattered files, so they can't see which road conditions, driver profiles and vehicle types lead to serious and fatal crashes, or enforce penalties consistently. RTS-IMDS is an Oracle database where every report is checked by PL/SQL business rules, citations are issued and tracked automatically, high-risk crashes raise alerts, and safety questions are answered from real police data.

![ER diagram](docs/charts/erd.png)

## Data

| | |
| --- | --- |
| Source | Kaggle, Road Traffic Accidents (Addis Ababa City police records): https://www.kaggle.com/datasets/saurabhshahane/road-traffic-accidents |
| File | `RTA Dataset.csv`, 12,316 rows, 32 columns |
| Limits | No calendar dates, plate numbers, licence numbers or IDs (removed by the publisher). The system generates its own IDs and records a report date for new accidents. |

The CSV is not in this repository. See [data/README.md](data/README.md) for how to download it.

## Users and roles

| Role | Can do |
| --- | --- |
| ADMIN | Manage users (activate/deactivate), run the data load, read the load report and audit log |
| OFFICER | Log accidents, add vehicles and drivers, issue, pay and cancel tickets, update accident status |
| ANALYST | Read reports and predictions, ask questions of the data |

Every action calls `pkg_security.check_access` first. An inactive account (ORA-20001) or a role without permission (ORA-20002) is stopped inside PL/SQL, from SQL Developer and from the website alike.

## Business rules (PL/SQL)

| Rule | Enforced by | Error |
| --- | --- | --- |
| R1 Inactive users can do nothing | `pkg_security.check_access` | ORA-20001 |
| R2 No report dated in the future | `pkg_officer.log_accident` | ORA-20010 |
| R3 SERIOUS/FATAL needs at least 1 casualty, casualties 0 to 20 | `pkg_officer.log_accident`, `pkg_load` | ORA-20011 |
| R4 Unlicensed or under-18 driver in a crash gets a ticket automatically | `trg_license_ticket` | automatic |
| R5 3+ unpaid critical tickets suspend the vehicle; suspended vehicles can't join new reports | `trg_repeat_offender`, `pkg_officer` | ORA-20013 |
| R6 Every change to accidents, tickets, vehicles and users is recorded | `trg_audit_*` | automatic |

All limits are constants in `pkg_rules`, so a rule can be changed in one place.

## Automatic actions (triggers)

| Trigger | Event | Action |
| --- | --- | --- |
| `trg_acc_alert` | New accident | FATAL or high predicted risk creates an alert |
| `trg_segment_totals` | New accident | Updates the segment total, flags a blackspot at 50 accidents |
| `trg_license_ticket` | Vehicle added to accident | R4 automatic licence ticket |
| `trg_ticket_fine` | New ticket | Fills the fine from the violation's default |
| `trg_repeat_offender` | Ticket issued, paid or cancelled | R5 suspends or reactivates the vehicle (compound trigger) |
| `trg_audit_accidents`, `_tickets`, `_vehicles`, `_users` | Changes | History with the application user, old and new value, time |

## Data cleaning

Raw rows are read by an external table (`STG_RTA_EXT`), copied to `STG_RTA_RAW`, then cleaned and loaded by `pkg_load.run_load` (cursor, BULK COLLECT LIMIT 1000, FORALL SAVE EXCEPTIONS). Bad rows are never lost: they go to `LOAD_REJECTS` with their reason.

| Problem found | Rows | Decision |
| --- | --- | --- |
| Vehicle type empty | 949 | Set to `Unknown`, kept |
| Area empty or "Unknown" | 239 + 22 | Set to `Unknown`, kept |
| Area "Rural village areasOffice areas" (two values merged) | 20 | Set to `Unknown`, kept |
| Driving experience empty or "unknown" | 828 + 33 | Set to `Unknown`, kept |
| `?` instead of a dash in vehicle types | e.g. "Lorry (41?100Q)" | Replaced with `-` |
| Driver "No Licence" / "Under 18" | 118 / 823 | Flagged NO_LICENSE / UNDERAGE (used by rule R4) |
| Junction, lanes, surface, collision empty | 887 / 384 / 172 / 155 | Set to `Unknown`, kept |
| Rows Oracle could not parse | see load report | Rejected as PARSE_ERROR |
| Exact duplicates, bad time, bad numbers, inconsistent severity | checked | Rejected with reason |

**Load report:** _paste the output of `EXEC pkg_admin.show_load_report(1);` here_

## Questions and findings

| # | Question | View |
| --- | --- | --- |
| Q1 | Which areas and road settings have the most serious and fatal accidents? | `v_q1_areas`, `v_q1_blackspots` |
| Q2 | How do weather, light and surface change the serious/fatal share? | `v_q2_conditions` |
| Q3 | Which vehicle types are most involved in accidents after dark? | `v_q3_night_vehicles` |
| Q4 | Which hours and days have the most serious and fatal accidents? | `v_q4_hour_day` |
| Q5 | Which driver profiles have the highest serious/fatal share? | `v_q5_driver_profile` |

![Q1](docs/charts/q1_areas.png)
![Q2](docs/charts/q2_conditions.png)
![Q3](docs/charts/q3_night_vehicles.png)
![Q4](docs/charts/q4_hour_day.png)
![Q5](docs/charts/q5_driver_profile.png)

**Three findings** (computed in `notebook/analysis.ipynb`, section 7):

1. _paste finding 1_
2. _paste finding 2_
3. _paste finding 3_

## Prediction

Target: will a new accident be serious or fatal? Two methods on the same stratified 80/20 split (seed 42):

| Method | Brier (lower is better) | AUC (higher is better) |
| --- | --- | --- |
| Historical rate (light x collision x time band) | _ | _ |
| Logistic regression (numpy) | _ | _ |

The better method is saved in `PREDICTION_EVAL` (`is_best = 'Y'`) and its risk per condition group in `RISK_PREDICTIONS`. `pkg_officer.log_accident` stores the predicted risk on every new accident, and `trg_acc_alert` raises a HIGH_RISK alert above `pkg_rules.c_high_risk_pct`.

![Prediction](docs/charts/prediction_compare.png)

## Ask your system

`app/ask.py` turns a plain-words question into one SELECT, checks it (single SELECT, `v_ai_*` views only), runs it as `AI_READER` (SELECT on 4 views only) in a read-only transaction, and answers only from the returned rows. If the data can't answer, it replies "I don't have that data". Model: Groq free tier (or local Ollama).

## Website (Option A)

`app/webApp.py` (Flask). The page only calls PL/SQL packages and shows their messages; no rule is written in Python.

## How to run

1. As SYSTEM on XEPDB1: `sql/01_schema_users.sql`
2. Put the CSV at `C:\oracle_data\rta\rta.csv`
3. As RTS_IMDS: `sql/00_run_all.sql` (tables, seed, staging, packages, triggers, views, load)
4. Notebook: `notebook/analysis.ipynb`, run all (charts, findings, prediction, AI)
5. Website: set `RTS_DB_PASSWORD`, `AI_DB_PASSWORD` (and `GROQ_API_KEY`), then `python app/webApp.py` and open http://localhost:8501
6. Demo: `sql/10_demo.sql`, one step at a time

## Screenshots

| | |
| --- | --- |
| Load report | ![](docs/screenshots/load_report.png) |
| Rule broken (ORA-20011) | ![](docs/screenshots/rule_error.png) |
| Inactive user / wrong role | ![](docs/screenshots/access.png) |
| Triggers and history | ![](docs/screenshots/triggers.png) |
| Ask the data | ![](docs/screenshots/ask.png) |
| Website | ![](docs/screenshots/website.png) |

## Files

```
sql/00_run_all.sql            run 02 to 09 + load
sql/01_schema_users.sql       schema, AI user, CSV directory (SYSTEM)
sql/02_tables.sql             14 tables + constraints
sql/02b_prediction_eval.sql   prediction comparison table
sql/03_seed.sql               roles, permissions, demo users
sql/04_staging.sql            external table, raw staging, load runs and rejects
sql/05_pkg_load.sql           cleaning and bulk load
sql/06_pkg_rules_security.sql rule constants, access check, custom exceptions
sql/07_pkg_actions.sql        admin and officer actions
sql/08_triggers.sql           automatic actions and audit
sql/09_views.sql              question views, AI views, analyst package
sql/10_demo.sql               live demo script
notebook/analysis.ipynb       charts, findings, prediction, AI
app/ask.py                    AI ask feature
app/webApp.py                 website
docs/                         ERD, charts, screenshots
```
