# Weather-Aware Habit and Goal Alarm System (Kigali)

INSY 8311 – Database Development with PL/SQL · Group H
**Demo video:** [26854_Fiacre_Mugisha_demo.mp4](26854_Fiacre_Mugisha_demo.mp4) (about 8 minutes)
Student: Fiacre Mugisha (ID 26854) · Instructor: Elie Kayitare

---

## What is this?

We all have a habit we want to keep, like a morning run, and a rainy day that talks us out of it. I wanted a system that notices that before it happens.

So I built an Oracle PL/SQL database where people save their habits, alarms and goals. It also holds three years of **real hourly weather** for Kigali, Huye and Musanze. If someone sets an outdoor alarm for an hour when rain is likely, the system warns them.

Every business rule lives in the database itself, in PL/SQL packages and triggers, not in an app. You use it by running the package from SQL Developer (Option B). Two Jupyter notebooks sit on top for charts and for asking questions in plain English.

## The data

| What | Where it comes from | Real? |
|---|---|---|
| Hourly temperature, humidity, rain, wind and weather code for Kigali, Huye and Musanze, 1 Jan 2023 to 31 Dec 2025 | [Open-Meteo Historical Weather API](https://open-meteo.com/) | Real |
| Demo users, habits, logs and goals | `sql/09_demo_data.sql` | Simulated, only to test the views |

The weather is the only real dataset. I made up the habit data so I had something to test the views and analytics on, and I say so wherever it matters.

### Loading and cleaning

**Load result:** 3 towns × 26,304 hours = **78,912 rows loaded, 0 rejected.** The raw rows stay in `stg_weather_raw`, and anything the cleaning rules reject lands in `weather_rejects` with the raw row and a reason, so no bad row is lost.

Real data this clean never exercises the rejection rules, so I wrote `data/test_bad_rows.csv` with deliberately broken rows. The cleaning package caught every one and kept it with its reason:

| Problem in the row | Reason stored |
|---|---|
| Date in the wrong format (`01/06/2023 10:00`) | Bad time format |
| An hour that was already loaded | Already loaded |
| Text where a number belongs (`warm`) | Non-numeric measurement |
| Temperature of 99 | Temperature outlier |
| Humidity of 150 | Humidity out of range |
| Negative rain | Rain out of range |
| Wind of 500 | Wind out of range |
| Every measurement empty | All measurements missing |
| No timestamp | Missing time |

![Rejected rows kept with the reason](screenshots/03_cleaning_rejected_rows.png)

## Database design

20 related tables, each with a primary key. 11 of them have foreign keys (19 in total), and unique and check constraints protect the values that must not repeat or go out of range.

![Tables with primary keys, foreign keys, unique and check constraints](screenshots/01_database_design_keys.png)

## What's in the repo

```
data/         raw Open-Meteo files, the sorted *_import.csv files, test_bad_rows.csv
sql/          01 tables · 02 reference data · 03 weather cleaning package
              10-12 weather loaders (one per town) · 04 business-rule package
              05 triggers · 06 views · 07 forecast package
              08 read-only AI user · 09 demo data
notebooks/    01_analysis.ipynb (charts and findings)
              02_ask_your_system.ipynb (plain-English questions)
charts/       saved chart images
screenshots/  numbered SQL Developer, Jupyter and Git screenshots (01 to 29)
report/       final PDF report
```

## How to run it

In SQL Developer, open each file and press **Run Script (F5)**, in this order:

1. `01_create_tables.sql`, then `02_seed_reference_data.sql`
2. `03_weather_load_pkg.sql`, then `10_load_kigali.sql`, `11_load_huye.sql` and `12_load_musanze.sql`. Each loader handles one town in a single run, so there's no import wizard and no manual tagging.
3. `04_habit_alarm_pkg.sql`, `05_triggers.sql`, `06_views.sql`, `07_forecast_pkg.sql`
4. `09_demo_data.sql` (optional, simulated)
5. Run the forecast:
   ```sql
   EXEC forecast_pkg.backtest('Kigali');
   EXEC forecast_pkg.compare_methods('Kigali');
   EXEC forecast_pkg.predict_next_day('Kigali');
   ```
6. `08_ask_reader.sql` creates the read-only user. Then open the notebooks.

For the notebooks: `py -m pip install oracledb pandas matplotlib requests jupyter`, then `py -m jupyter notebook` from the `notebooks` folder.

To check the load, run `SELECT * FROM load_report;`. To check that everything compiled, run this, which should return no rows:

```sql
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';
```

## Packages and how to use them (Option B)

There are three PL/SQL packages with 21 subprograms between them.

| Package | Subprograms |
|---|---|
| `habit_alarm_pkg` | `login`, `logout`, `current_username`, `create_user`, `set_user_active`, `set_user_role`, `assign_coach`, `show_load_report`, `add_habit`, `set_alarm`, `log_habit`, `add_goal`, `update_progress`, `show_my_habits`, `show_user_progress`, `show_notifications` |
| `forecast_pkg` | `backtest`, `compare_methods`, `predict_next_day` |
| `weather_load_pkg` | `start_load`, `clean_weather` |

The `show_` procedures print formatted results with `DBMS_OUTPUT`:

```sql
SET SERVEROUTPUT ON
EXEC habit_alarm_pkg.login('<username>','<password>');
EXEC habit_alarm_pkg.show_my_habits;
EXEC habit_alarm_pkg.show_notifications;
EXEC habit_alarm_pkg.show_user_progress(21);
```

![Package procedures](screenshots/08_package_procedures.png)
![Procedures printing results with DBMS_OUTPUT](screenshots/11_dbms_output_reports.png)

## Who can do what

| Role | Can do |
|---|---|
| USER | Manage their own habits, alarms, goals, logs and progress reports |
| COACH | See the progress of their assigned users and update those users' goals |
| ADMIN | Create or deactivate users, change roles, assign coaches, view load reports |

Every action first checks who is logged in. Here a USER tries an ADMIN action and the database refuses with a clear message:

```
ORA-20203: Your role (USER) is not allowed to do this. Needed: ADMIN
```

![A USER blocked from an ADMIN action](screenshots/10_role_blocked_admin_action.png)

## The business rules

| # | Rule | Where it's enforced |
|---|---|---|
| 1 | Inactive users can't do anything | `habit_alarm_pkg.check_session`, `trg_habits_guard` |
| 2 | One log per habit per day, never for a future date | UNIQUE constraint, `log_habit`, `trg_logs_guard` |
| 3 | Alarms only for active habits, one active alarm per habit | unique index, `set_alarm` |
| 4 | A user can only have so many active habits (a setting, default 10) | `add_habit` |
| 5 | A USER can't lower their goal progress | `update_progress` |
| 6 | Coaches only see their assigned users, and only ADMIN can change roles | `check_access_to_user`, `set_user_role` |
| 7 | Outdoor alarms get a warning when rain or heat is likely | `trg_alarm_weather_warning` |
| 8 | Changes are blocked on public holidays, and every change is recorded | guard triggers, `trg_audit_*`, `audit_log` |

Here is rule 1 working. I deactivated user 21, then tried to log in as them, and the database refused with `ORA-20202: Your account is inactive. No action is allowed.`

![Inactive user blocked](screenshots/09_business_rule_inactive_user.png)

## Triggers

There are 13 triggers, all enabled. They run on their own, without anyone calling them.

| Kind | Trigger | Table | What it does |
|---|---|---|---|
| Automatic action | `trg_alarm_weather_warning` | `alarms` | Warns when an outdoor alarm is set for a rainy or hot hour |
| Automatic action | `trg_logs_missed_streak` | `habit_logs` | Sends an alert after a set number of missed logs in a row |
| Automatic action | `trg_progress_achieved` | `goal_progress` | At 100% progress, sets the goal to *achieved* and sends a congratulations notification |
| Guard | `trg_habits_guard`, `trg_alarms_guard`, `trg_goals_guard`, `trg_logs_guard` | `habits`, `alarms`, `goals`, `habit_logs` | Block changes that break a rule, such as public holidays or inactive owners |
| History | `trg_audit_habits`, `_goals`, `_logs`, `_progress`, `_users`, `_alarms` | six tables | Record old and new values, the database user, the app user and the time |

![All 13 triggers, enabled](screenshots/05_triggers_list.png)

### Seeing a trigger fire

I logged 100% progress for goal 21. One insert set off a chain of triggers:

1. `trg_progress_achieved` changed the goal's status to `achieved`.
2. It added a `GOAL_ACHIEVED` notification for the goal's owner (the count went from 1 to 2).
3. The audit triggers wrote rows to `audit_log` for both the `goal_progress` insert and the `goals` update.

![Trigger firing: goal achieved, notification created, audit rows written](screenshots/07_trigger_firing_goal_achieved.png)

### History

`audit_log` records who changed what and when.

![audit_log](screenshots/06_audit_log_history.png)

## Five questions I asked the data

| # | Question | View | Answer |
|---|---|---|---|
| 1 | Which hours and months are driest? | `v_q1_dry_hours`, `v_q1_dry_months` | In Kigali, 09:00 is the driest daytime hour and 14:00 the wettest. July is the driest month. |
| 2 | Which habit category is completed most? | `v_q2_completion_by_category` | Wellbeing 75.2%, Study 75.1%, Fitness 74.7%, Work 74.7% |
| 3 | Are outdoor habits missed more in rainy hours? | `v_q3_rain_vs_missed` | 28.0% missed in rainy hours vs 24.8% in dry hours (simulated, see below) |
| 4 | Which goals are at risk? | `v_q4_goals_at_risk` | 19 of 30 in-progress goals are behind the expected pace |
| 5 | Who has the longest streaks? | `v_q5_streaks` | Demo User 30, Morning Run, 34 days |

![Question 1: rain by hour and month](screenshots/19_q1_rain_hour_month.png)
![Questions 2, 3 and 4](screenshots/20_q2_q3_q4.png)
![Question 4 and 5 charts](screenshots/22_q4_q5_charts.png)

## Predicting tomorrow's weather

`forecast_pkg` compares two simple methods for guessing the next day's rain and temperature:

1. a 7-day moving average
2. a linear regression over the last 30 days

I tested both on every past day (1,066 days for Kigali) and the one with the smaller error is the one that warns users.

| Method | Rain error (mm) | Temperature error (°C) |
|---|---|---|
| 7-day moving average | 2.451 | 0.721 |
| Linear regression | 2.523 | 0.811 |

Because the data is historical, "next day" means the day after the last day I loaded, 1 January 2026.

![Moving average vs linear regression](screenshots/23_prediction_forecast.png)

## What I found

**1. Kigali's rain comes in the afternoon.** Rain of 0.5 mm or more shows up in only 1.0% of hours around 09:00, but in 10.5% of hours around 14:00. Rain by month follows Kigali's two rainy seasons, with a clear dry stretch around June to August. This is three years of data for one town, so it describes the usual pattern and says nothing about any single day.

![Kigali: how often it rains, by hour](notebooks/charts/q1_hours.png)

**2. The simpler forecast won, but only just.** The 7-day moving average beat linear regression on both rain (2.45 mm vs 2.52 mm) and temperature (0.72 °C vs 0.81 °C). The gap is small. Neither method catches heavy-rain days, and in the chart below the real rain spikes well above both prediction lines.

![Forecast error: moving average vs linear regression](notebooks/charts/forecast_error.png)

**3. The rain and missed-habit gap isn't real.** In my simulated logs, 28.0% of habits were missed in rainy hours (511 logs) against 24.8% in dry hours (6,693 logs). But I built the simulation without any rain effect, so that gap is just chance. It tells me the pipeline works, not how real people behave. Answering this question properly needs real users.

## Asking the system questions in plain English

`02_ask_your_system.ipynb` lets you type something like *"Which type of habit do people complete most?"*. A local model (Llama 3.2, run through Ollama) writes a SQL query, the query runs, and the model explains the result.

To keep it safe:

- only a single `SELECT` is allowed
- only the approved analytics views can be queried
- it runs as a read-only database user (`ask_reader`)

I tested the validator with five bad queries: a `DELETE`, a `SELECT` on `users`, a stacked `DROP TABLE`, a password lookup, and a comment trick. All five were blocked.

![Safety layers and the read-only connection](screenshots/25_ask_system_setup.png)
![The system answering from view data only](screenshots/26_ask_your_system.png)
![Unsafe SQL blocked](screenshots/27_safety_test.png)

## Screenshots

All screenshots are in `screenshots/`, numbered in the order of the project, and combined with captions in `screenshots/screenshots.pdf`.

| # | What it shows |
|---|---|
| 01 | Tables with primary keys, foreign keys, unique and check constraints |
| 02 | Weather load report (26,304 rows per town) |
| 03 | Rejected rows kept with the reason |
| 04 | Demo data and the Q3, Q4 and Q5 views |
| 05 | The 13 triggers |
| 06 | `audit_log` history |
| 07 | A trigger firing: goal achieved, notification and audit rows |
| 08 | The three PL/SQL packages and their procedures |
| 09 | Inactive user blocked (ORA-20202) |
| 10 | USER blocked from an ADMIN action (ORA-20203) |
| 11 | Package procedures printing with `DBMS_OUTPUT` |
| 12–14 | Python and pip setup |
| 15–17 | Jupyter started and home page |
| 18 | Notebook title and Oracle connection |
| 19–22 | Questions 1 to 5 and their charts |
| 23 | Moving average vs linear regression |
| 24 | Ollama and Llama 3.2 ready |
| 25–27 | Ask your system: setup, answers and the safety test |
| 28–29 | Git commits and push |

## Limits

- The habit logs are simulated, so Question 3 tests my method and says nothing about real behaviour.
- The prediction uses past weather, not a live forecast, so treat it as a rough guide.
- The weather warnings use typical rain patterns for each hour, not tomorrow's actual forecast.
- The AI sometimes gets it wrong. Once it said there was "no information about the driest hour" when the answer was right there in the data, and it called a 3-point gap in made-up data "a significant increase". The validator and the read-only user keep it safe, but a person should always check what it says.

## How I built this

I used an AI assistant (Claude) to help draft some of the SQL, notebooks, documentation and the arrangement of my screenshots. I ran and tested everything myself and I can explain how it works.

## Git

I only work on my own project branch, never on `main`, and I never open a pull request.

```bash
git checkout -b 26854_Fiacre_Mugisha_project
git add .
git commit -m "Add database tables and reference data"
git push -u origin 26854_Fiacre_Mugisha_project
```

I commit in small steps ("Add business rules package and triggers", "Add views, forecast package and demo data", "Add analytics notebooks, charts and README") so the history shows how the project grew. No real passwords or large CSV files are committed.

![Git commits and push](screenshots/28_git_commits.png)
