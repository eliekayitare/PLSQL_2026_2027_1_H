# Weather-Aware Habit and Goal Alarm System (Kigali)

INSY 8311 · Group H
Fiacre Mugisha (ID 26854) · Instructor: Elie Kayitare

---

## Why I built this

Most of us have a habit we want to keep, like a morning run, and a rainy day that talks us out of it. I wanted a system that notices that problem before it happens. I had students and young professionals in Kigali in mind, since they are the people most likely to set an alarm and then lose the habit when the weather turns.

This is an Oracle PL/SQL database where people save their habits, alarms and goals. Next to that sits three years of real hourly weather for Kigali, Huye and Musanze. When someone sets an outdoor alarm for an hour that is often rainy, the system warns them and points to a drier hour.

Every business rule lives in the database, in PL/SQL packages and triggers, and none of them are checked in an app. You use the system by calling the package from SQL Developer (Option B). Two Jupyter notebooks sit on top of it, one for charts and one for asking questions in plain English.

## The data

| What | Where it comes from | Real? |
|---|---|---|
| Hourly temperature, humidity, rain, wind and weather code for Kigali, Huye and Musanze, 1 Jan 2023 to 31 Dec 2025 | [Open-Meteo Historical Weather API](https://open-meteo.com/) | Real |
| Demo users, habits, logs and goals | `sql/09_demo_data.sql` | Simulated |

The weather is the only real dataset. I generated the habit data so I had something to test the views and the analysis on, and I say so wherever it matters.

**Load result:** 3 towns × 26,304 hours = **78,912 rows loaded, 0 rejected.**

The raw rows stay in `stg_weather_raw`. Anything the cleaning rules reject goes to `weather_rejects` with the reason, and every load gets a row in `load_report`. The Open-Meteo files had no bad values, so nothing was rejected. The real clean-up was in the layout: a few metadata lines above the header, column names with units, and timestamps stored as text. I also made `data/test_bad_rows.csv` with deliberately broken rows, so the cleaning rules can be tested separately from the real data.

## What's in the repo

```
data/         raw Open-Meteo files, sorted *_import.csv files, test_bad_rows.csv
sql/          01 tables · 02 reference data · 03 weather cleaning package
              10-12 weather loaders (one per town) · 04 business-rule package
              05 triggers · 06 views · 07 forecast package
              08 read-only AI user · 09 demo data
notebooks/    01_analysis.ipynb (charts and findings)
              02_ask_your_system.ipynb (plain-English questions)
charts/       chart images (copies of notebooks/charts/)
screenshots/  SQL Developer and Jupyter screenshots
report/       short PDF report
```

## How to run it

In SQL Developer, open each file and press **Run Script (F5)**, in this order:

1. `01_create_tables.sql`, then `02_seed_reference_data.sql`
2. `03_weather_load_pkg.sql`, then `10_load_kigali.sql`, `11_load_huye.sql` and `12_load_musanze.sql`. Each loader does one town in a single run, so there is no import wizard and no manual tagging.
3. `04_habit_alarm_pkg.sql`, `05_triggers.sql`, `06_views.sql`, `07_forecast_pkg.sql`
4. `09_demo_data.sql` (optional, simulated data)
5. The forecast:
   ```sql
   EXEC forecast_pkg.backtest('Kigali');
   EXEC forecast_pkg.compare_methods('Kigali');
   EXEC forecast_pkg.predict_next_day('Kigali');
   ```
6. `08_ask_reader.sql` for the read-only user (the user itself is created first, as an admin, in the pluggable database). Then open the notebooks.

To check the load, run `SELECT * FROM load_report;`. To check that everything compiled, run this, which should return no rows:

```sql
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';
```

## Who can do what

| Role | Can do |
|---|---|
| USER | Manage their own habits, alarms, goals, logs and progress |
| COACH | See the progress of their assigned users and update those users' goals |
| ADMIN | Create or deactivate users, change roles, assign coaches, view load reports |

## The business rules

| # | Rule | Where it is enforced |
|---|---|---|
| 1 | Inactive users can't do anything | `habit_alarm_pkg.check_session`, `trg_habits_guard` |
| 2 | One log per habit per day, never for a future date | UNIQUE constraint, `log_habit`, `trg_logs_guard` |
| 3 | Alarms only for active habits, one active alarm per habit | unique index, `set_alarm` |
| 4 | A user can only have so many active habits (a setting, default 10) | `add_habit` |
| 5 | A USER can't lower their goal progress | `update_progress` |
| 6 | Coaches only see their assigned users, and only an ADMIN can change roles | `check_access_to_user`, `set_user_role` |
| 7 | Outdoor alarms get a warning when rain or heat is likely | `trg_alarm_weather_warning` |
| 8 | Changes are blocked on public holidays, and every change is recorded | guard triggers, `trg_audit_*`, `audit_log` |

Rule 1 in action: I deactivated user 21, then tried to log in as that user, and the database refused with `ORA-20202: Your account is inactive. No action is allowed.`

The rain limit for rule 7 is a setting, `RAIN_WARN_PCT`. I set it to 8 after looking at my own hourly table, where the wettest afternoon hours sit between 9% and 10.5%. At the default of 25 no alarm would ever have warned. An admin can change it without touching any code.

## Triggers

These run on their own, without anyone calling them:

- a weather warning when someone sets an outdoor alarm
- an alert after a set number of missed logs in a row
- a goal switches to *achieved* when its progress reaches 100%
- weather gets linked to outdoor logs automatically
- guards for public holidays and inactive owners
- an audit trail with old and new values, the database user and the app user

## Five questions I asked the data

| # | Question | View | Answer |
|---|---|---|---|
| 1 | Which hours and months are driest? | `v_q1_dry_hours`, `v_q1_dry_months` | In Kigali, 09:00 is the driest hour (1.0% of hours have rain) and 14:00 the wettest (10.5%). The monthly chart is `notebooks/charts/q1_months.png`. |
| 2 | Which habit category is completed most? | `v_q2_completion_by_category` | Wellbeing 75.2%, Study 75.1%, Fitness 74.7%. They are all close, because the logs are simulated. |
| 3 | Are outdoor habits missed more in rainy hours? | `v_q3_rain_vs_missed` | 28.0% missed in rainy hours against 24.8% in dry hours (simulated, see below) |
| 4 | Which goals are at risk? | `v_q4_goals_at_risk` | 18 of 30 in-progress goals are behind the expected pace |
| 5 | Who has the longest streaks? | `v_q5_streaks` | Demo User 30, Morning Run, 34 days |

A rainy hour here means 0.5 mm of rain or more.

## Predicting tomorrow's weather

`forecast_pkg` compares two simple methods for guessing the next day's rain and temperature:

1. a 7-day moving average
2. a linear regression over the last 30 days

I tested both on every past day (1,066 days for Kigali), and the method with the smaller error is the one used for warnings.

| Method | Rain error (mm) | Temperature error (°C) |
|---|---|---|
| 7-day moving average | 2.451 | 0.721 |
| Linear regression | 2.523 | 0.811 |

Because the data is historical, "next day" means the day after the last day I loaded, 1 January 2026.

## What I found

**1. Kigali's rain comes in the afternoon.** Rain of 0.5 mm or more shows up in only 1.0% of hours around 09:00, but in 10.5% of hours around 14:00. That is three years of data for one town, so it describes the usual pattern and says nothing about any single day.

![Kigali: how often it rains, by hour](notebooks/charts/q1_hours.png)

**2. The simpler forecast won, but only just.** The 7-day moving average beat linear regression on both rain (2.45 mm against 2.52 mm) and temperature (0.72 °C against 0.81 °C). The gap is small. Neither method catches heavy-rain days, and in the chart below the real rain spikes well above both prediction lines. I would call it a rough guide, not a forecast.

![Forecast error: moving average vs linear regression](notebooks/charts/forecast_error.png)

**3. The rain and missed-habit gap is not real.** In my simulated logs, 28.0% of habits were missed in rainy hours (511 logs) against 24.8% in dry hours (6,693 logs). But I built the simulation with no rain effect at all, so that gap is only chance. It shows the pipeline works, not how real people behave. Answering this question properly needs real users.

## Asking the system questions in plain English

`02_ask_your_system.ipynb` lets you type something like *"Which type of habit do people complete most?"*. A local model (Llama 3.2, run through Ollama) writes a SQL query, the query runs, and the model explains the result.

To keep it safe:

- only a single `SELECT` is allowed
- only the approved analytics views can be queried
- it runs as a read-only database user that can only read those views

I tested the validator with five bad queries: a `DELETE`, a `SELECT` on `users`, a stacked `DROP TABLE`, a password lookup and a comment trick. All five were blocked.

![Ask your system: three questions and answers](screenshots/ask_system.png)

## Limits

- The habit logs are simulated, so question 3 tests my method and says nothing about real behaviour.
- The prediction uses past weather, not a live forecast, so treat it as a rough guide.
- The weather warning on an alarm uses typical rain for that hour, not tomorrow's weather. The next-day forecast warning looks at the day's total rain and not the hour, so it can warn about a morning run even when mornings are dry.
- Logs are only linked to weather for dates inside the loaded data (2023 to 2025). A log dated today has no weather attached.
- The AI sometimes gets it wrong. Once it said there was "no information about the driest hour" when the answer was in the table, and once it called a 3-point gap in made-up data "a significant increase". The validator and the read-only user keep it safe, but a person should always check what it says.

## How I built this

I used an AI assistant (Claude) to help draft some of the SQL, the notebooks and this documentation, with my instructor's permission. I ran and tested everything myself, and I can explain how it works.

## Git

I only work on my own project branch (`26854_Fiacre_Mugisha_project`), never on `main`, and I never open a pull request. I commit in small steps ("Add database tables and reference data", "Add weather data and loading scripts", "Add business rules package and triggers" and so on) so the history shows how the project grew.

No real passwords are committed. The first admin account in `sql/04_habit_alarm_pkg.sql` and the test users use placeholder passwords meant for demos only. The weather files are in `data/` so the source can be checked and the load repeated.
