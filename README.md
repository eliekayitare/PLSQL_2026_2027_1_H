# Weather-Aware Habit and Goal Alarm System (Kigali)

INSY 8311 - Database Development with PL/SQL - Group H
Student: Fiacre Mugisha - ID 26854 - Instructor: Elie Kayitare

## What it is
An Oracle PL/SQL system that keeps people's habits, alarms and goals, and uses **real hourly weather data from Open-Meteo** (Kigali, Huye, Musanze) to warn them before bad weather ruins an outdoor habit. All business rules live in PL/SQL. The interface is a PL/SQL package run in SQL Developer (Option B).

## Data
| Data | Source | Real or generated |
|---|---|---|
| Hourly weather for Kigali, Huye and Musanze, 2023-01-01 to 2025-12-31 (3 x 26,304 = 78,912 rows: temperature, humidity, rain, wind, weather code) | Open-Meteo Historical Weather API | **Real, public** |
| Demo users, habits, logs, goals | `sql/09_demo_data.sql` | **Simulated** (used only to test the views and analytics) |

Rows loaded / rejected: _fill in from `SELECT * FROM load_report;` after loading._

## Folder structure
```
data/       raw/ original Open-Meteo files, kigali_import.csv, huye_import.csv, musanze_import.csv (sorted, ready to import), test_bad_rows.csv (artificial test rows)
sql/        01 tables, 02 reference data, 03 weather cleaning package, 10-12 one-run weather loaders, 04 business-rule package,
            05 triggers, 06 views, 07 forecast package, 08 read-only AI user, 09 demo data
notebooks/  01_analysis.ipynb (charts + findings), 02_ask_your_system.ipynb (AI questions)
charts/     saved chart images
screenshots/ SQL Developer screenshots
report/     final PDF report
```

## How to run (in this order, in SQL Developer, "Run Script" F5)
1. `01_create_tables.sql`, `02_seed_reference_data.sql`
2. `03_weather_load_pkg.sql` (installs the cleaning package), then `10_load_kigali.sql`, `11_load_huye.sql`, `12_load_musanze.sql`. Each file loads one town in a single run (raw rows into staging, then cleaning) - no import wizard and no manual tagging. Optional: load `data/test_bad_rows.csv` separately to show the cleaning rules rejecting artificial bad rows (describe it as a test in your report).
3. `04_habit_alarm_pkg.sql`, `05_triggers.sql`, `06_views.sql`, `07_forecast_pkg.sql`
4. `09_demo_data.sql` (optional, simulated data)
5. `EXEC forecast_pkg.backtest('Kigali'); EXEC forecast_pkg.compare_methods('Kigali'); EXEC forecast_pkg.predict_next_day('Kigali');`
6. `08_ask_reader.sql` (create the read-only user), then open the notebooks.

Check everything compiled: `SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';` (should return no rows).

## Roles
| Role | Can do |
|---|---|
| USER | Own habits, alarms, goals, logs, progress reports |
| COACH | See progress of assigned users, update their goal progress |
| ADMIN | Create/deactivate users, change roles, assign coaches, view load reports |

## Business rules (where each is enforced)
| # | Rule | Enforced in |
|---|---|---|
| 1 | Inactive users cannot do anything | `habit_alarm_pkg.check_session`, `trg_habits_guard` |
| 2 | One log per habit per day, never a future date | UNIQUE constraint, `log_habit`, `trg_logs_guard` |
| 3 | Alarm only for an active habit, one active alarm per habit | unique index, `set_alarm` |
| 4 | Max active habits per user (setting, default 10) | `add_habit` |
| 5 | Goal progress cannot go down (USER) | `update_progress` |
| 6 | Coach sees assigned users only; only ADMIN changes roles | `check_access_to_user`, `set_user_role` |
| 7 | Outdoor alarms warned when rain/heat is likely | `trg_alarm_weather_warning` |
| 8 | Changes blocked on public holidays; every change recorded | guard triggers, `trg_audit_*`, `audit_log` |

## Triggers (automatic actions)
Weather warning on outdoor alarms - alert after N missed logs in a row - goal set to `achieved` at 100% - weather linked automatically to outdoor logs - holiday/inactive-owner guards - audit history (old and new values, database user and app user).

## The five questions
1. Which hours and months are driest? (`v_q1_dry_hours`, `v_q1_dry_months`)
2. Completion rate by category? (`v_q2_completion_by_category`)
3. Are outdoor habits missed more in rainy hours? (`v_q3_rain_vs_missed`)
4. Which goals are at risk? (`v_q4_goals_at_risk`)
5. Longest streaks? (`v_q5_streaks`)

## Prediction
Next-day rain and temperature, comparing a **7-day moving average** with **linear regression on 30 days**, backtested on every past day (`forecast_pkg`). The better method (lower error) is used to warn users. The data is historical, so "next day" means the day after the last day loaded.

## Findings
_Write 3 findings here after running the notebook, in your own words, with the numbers and their limits._
1.
2.
3.

## Screenshots
_Add to `screenshots/`: tables, load report, rejected rows, a rule error message, a trigger warning, the audit log, the forecast comparison, an Ask-your-system answer._

## Limits (be honest in the demo)
- Habit logs are simulated; Question 3 tests the method, not real behaviour.
- The prediction uses historical data, not a live forecast.
- Weather warnings use typical rain patterns per hour, not tomorrow's forecast.

## Notes on how this was built
Parts of the SQL, notebooks and documentation were drafted with an AI assistant (Claude), with my instructor's permission. I have read, tested and can explain the code.

## Git (submit on your project branch only)
```
git clone <your-repo-url>
cd <repo>
git checkout -b 26854_Fiacre_Mugisha_project      # never work on main, never open a pull request
# copy this folder's files in, then:
git add .
git commit -m "Add database tables and reference data"
git push -u origin 26854_Fiacre_Mugisha_project
```
Commit often with small messages (for example "Add weather load package", "Add triggers", "Add analytics notebook") so the history shows your progress. Do not commit passwords or large CSV files.
