# Submission: Umuganda QR Attendance and Reporting System

Each requirement of the brief, where it is built, and where to see that it works.
Saved outputs in `docs/evidence/` come from the full database, so they can be read
without running Oracle. How to run everything: `README.md`.

| # | Requirement | Where it is built | Evidence |
|---|---|---|---|
| 0 | One-page proposal | `docs/proposal.pdf` (source `docs/proposal.md`) | the PDF |
| 1 | ≥ 10 related tables, PK/FK/constraints | `sql/*/tables.sql`: 29 tables (geography, identity, sessions, reports, alerts, history, forecast, staging, invariants) | `docs/evidence/1_tables_and_constraints.txt` |
| 2 | Real data → staging (external tables) → PL/SQL cleaning, bad rows kept with a reason, load report | `sql/geo/staging.sql` (`ext_village`, `ext_place`, `geo_pkg`), data in `data/raw/` | `docs/evidence/2_load_report.txt` |
| 3 | All rules in PL/SQL with clear errors | `sql/sessions/session_pkg.sql`, `sql/reports/report_pkg.sql`, `sql/identity/identity_pkg.sql`; error codes and named exceptions in `sql/core/core_pkg.sql` (`err_pkg`) | `docs/evidence/10_console_demo.txt` (every `NO` line is a rule refusing an action) |
| 4 | Users, roles, access checked in PL/SQL; inactive accounts blocked | `sql/identity/sec_pkg.sql` (`require_role`, `require_village_scope`); denials logged by `audit_pkg.deny` | demo lines "Not allowed for your role" and "Outside your area"; tests `t_roles_and_privacy`, `t_rule4_*` |
| 5 | ≥ 4 automatic actions by triggers (besides history) | `sql/automation/automation.sql`: attendance counter, card expiry date, material shortage alert, low-turnout and 3-absences alerts on closing (compound trigger), report-rejected alert; plus lock triggers in `sql/reports/report_pkg.sql` | `docs/evidence/5_6_triggers_history.txt` (alerts by kind) |
| 6 | History: who, what changed, when | `sql/history/history.sql` (`change_history`, `hist_pkg`, 8 history triggers) | `docs/evidence/5_6_triggers_history.txt`; demo "History of …" sections |
| 7 | Answers with charts, ≥ 3 real findings | `sql/analytics/views.sql`, `py/report.py` | `docs/answers.md`, `docs/charts/*.png`; each officer's own area in `docs/evidence/7_answers_by_role.txt` |
| 8 | Prediction comparing two methods, used to warn users | `sql/forecast/forecast_pkg.sql`: linear trend vs 3-month average, walk-forward backtest, lower error wins, FORECAST_LOW alert under 70% | `docs/evidence/8_forecast_and_answers.txt`; Q6 in `docs/answers.md` |
| 9 | Ask your system (AI, views only, read only, no invention) | `py/ask.py` and notebook `py/ask_your_system.ipynb`; read-only account `UMUGANDA_AI` (`sql/core/sys_setup.sql`, `sql/ai_grants.sql`); local Ollama | `docs/evidence/9_ask_your_system.txt` |
| 10 | Easy use: Option B, one procedure per user action | `sql/console/app_pkg.sql` (package `app`: admin_*, leader_*, officer_*, resident_*) | `docs/evidence/10_console_demo.txt` (`sql/demo.sql`) |

## PL/SQL features used

| Feature | Examples |
|---|---|
| Procedures, functions | `session_pkg.scan_qr` (function returning the id of the resident scanned), `app.leader_scan` |
| Cursors | explicit cursor with `BULK COLLECT … LIMIT 2000` in `geo_pkg.load_villages`; cursor FOR loops; `SYS_REFCURSOR` in `portal_pkg` and `dashboard_pkg` |
| Packages | 17 application packages (plus `test_pkg`), one API per module |
| Triggers | 19 (automation, locks, history) |
| Custom exceptions | `err_pkg.e_*` with `PRAGMA EXCEPTION_INIT`, one code and message per rule; caught by name in `app.leader_scan` |
| BULK COLLECT + FORALL | staging load, rejects and verdicts (`geo_pkg`), forecast backtest rows (`forecast_pkg.refresh`) |

## Data

- Real: 14,837 villages (knowbee/rwanda, MIT), 10,342 populated places (HOTOSM on HDX, ODbL).
- Simulated on top of the real villages: 10,002 residents, 4,992 sessions and 78,622 scans
  over 12 months (`sql/generator/gen_pkg.sql`). Each row went through the same PL/SQL
  packages a user would call, and a fresh build gives the same data again. Findings 1 and 2 in `docs/answers.md` come from the real
  data; the others describe the simulated year and say so.

## Checks

| Check | Result |
|---|---|
| 30 invariants on the full database (`./run.sh check`) | all hold (`docs/evidence/invariants.txt`) |
| Corruption test: break the data one way per invariant (`tests/corruption.sql`) | 27 of 27 caught (`docs/evidence/corruption.txt`) |
| Forecast recomputed independently in Python (`py/forecast_diff.py`) | 120 numbers, largest difference 2.2e-16, 0 disagreements |
| Test suite (`./run.sh test`): one test per rule, roles, analytics, triggers, console, random walk | all 14 tests pass before the data is generated and on the full database (seed 101, 200-step walk; `docs/evidence/tests.txt`) |
| Mutation test: break one line of rule code at a time (`tests/mutate.py`) | 17 of 17 broken versions caught; 1 more has no visible effect (`docs/evidence/mutation.txt`) |

Bugs found by these checks and fixed:
- A district officer could approve reports from any district (a NULL comparison in `sec_pkg.covers_village`).
- Refreshing the forecast twice repeated every warning; old warnings are now replaced (invariant `FORECAST_ALERTS_MATCH`).
- The generator scanned a card after replacing it; it now scans the card the resident holds.
- A correction to a rejected report could be written to next month's session; the console now finds the rejected one, or asks which.
- A session left open past midnight could not be closed from the console; `app.leader_close_session` now closes it.
- `app.answers` showed officers national figures for five of the six questions; every answer now stays in the officer's area (test `t_answers_stay_in_area`).
- `app.answers` counted deactivated residents as still missing; it now counts active ones, as the charts do.
