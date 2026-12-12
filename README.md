# Rainfall Index Crop Insurance for Rwanda

**INSY 8311 – Database Development with PL/SQL – Final project**
Mike O'neal Nyirihirwe · ID 20251SEN107 · Branch `20251SEN107_Mike_Nyirihirwe_finalproject`

An Oracle PL/SQL database for rainfall index insurance. Farmers buy a policy for a crop and a season. The system totals the real rainfall of that season in the farmer's district, creates a claim automatically when it falls below the agreed trigger, calculates the payout, and lets a claims officer approve or reject it. Every rule is enforced in the database (constraints, packages, triggers), not in an interface.

**Payout formula:** below the trigger, the payout grows in proportion until the exit level, where the full amount is paid:
`payout = sum insured × (trigger − rainfall) / (trigger − exit)`, never above the sum insured or the cap.
Example: trigger 476 mm, exit 423 mm, rainfall 450 mm → 26/53 = 49.06 % (49,056.6 on 100,000).

The full write-up is in the report: [`docs/report.pdf`](docs/report.pdf).

---

## 1. Users and roles

| Role | What they can do | Demo account |
|---|---|---|
| FARMER | See only their own data | `farmer01`, `farmer02`, `farmer03`, `farmer04` (inactive) |
| MANAGER | Buy policies for farmers of their own cooperative, see their cooperative report | `manager_huye`, `manager_musanze`, `manager_nyagatare` |
| UNDERWRITER | Change product terms (only before a season starts) | `underwriter1` |
| CLAIMS_OFFICER | Approve or reject claims (never on their own policy) | `officer1`, `officer_farmer` |
| ADMIN | Create the claims for a season | `admin1` |

All accounts are simulated. The demo password is `Demo#2026`, stored only as a SHA-256 hash.

## 2. Data

| Data | Source | Status |
|---|---|---|
| Daily rainfall (`precipitation_sum`), 30 districts, 2016-01-01 to 2025-12-31 | [Open-Meteo Historical Weather API](https://open-meteo.com/en/docs/historical-weather-api), downloaded with `scripts/download_rainfall.py` | **Real:** 109,590 rows (30 × 3,653 days) |
| Cooperatives, farmers, user accounts, products, terms, policies, claims | Generated in `sql/04_seed_data.sql` | **Simulated**, labelled "(simulated)" and flagged |

The raw CSV is not committed; run `scripts/download_rainfall.py` to produce it.

## 3. Database design

17 tables with primary keys, foreign keys, unique, check and default constraints (`sql/01_schema.sql`).

![ERD](docs/erd.png)

Main path: `farmer → policy → product_term (product, season) → claim`; `district_location → rainfall_daily` supplies the rainfall. Access: `role`, `user_account`. Quality and history: `rainfall_staging`, `rainfall_rejected`, `load_report`, `audit_log`, `notification`.

Key decisions: one product per district (rainfall differs too much for one national trigger); the claim stores a snapshot of rainfall, trigger, exit and sum insured; restrict, not cascade, on financial and audit data.

## 4. How to rebuild the database

Run as **CROPINS** in SQL Developer with F5, in this order:

| # | Script | What it does |
|---|---|---|
| 1 | `sql/01_schema.sql` | 17 tables and constraints |
| 2 | `sql/02_districts.sql` | 30 districts with coordinates |
| 3 | `sql/03a_external_table.sql` | Directory and external table over `rainfall_raw.csv` |
| 4 | `sql/03b_rain_load_pkg.sql` | Load package (BULK COLLECT / FORALL, rejects, load report) |
| 5 | `sql/03c_load_and_checks.sql` | Runs the load and the data-quality checks |
| 6 | `sql/04_seed_data.sql` | Roles, crops, seasons and the simulated data |
| 7 | `sql/04a_auth_pkg.sql`, `sql/04b_auth_tests.sql` | Security package and its tests |
| 8 | `sql/05a_policy_pkg.sql`, `sql/05b_policy_tests.sql` | Policy package (adds Season B 2027) and tests |
| 9 | `sql/06a_claims_pkg.sql`, `sql/06b_claims_tests.sql` | Claims package and tests |
| 10 | `sql/07a_triggers.sql`, `sql/07b_trigger_tests.sql` | Six triggers and tests |
| 11 | `sql/08a_terms_report_pkg.sql`, `sql/08b_tests.sql` | Terms and report packages and tests |
| 12 | `sql/09_analytics.sql` | The 5 questions |
| 13 | `sql/10_ai_views.sql` | Read-only views for the AI |
| 14 | `sql/10b_ai_user.sql` | **Run as SYSTEM:** read-only user `cropins_ai` |
| 15 | `sql/11_app_pkg.sql`, `sql/11b_app_tests.sql` | Option B interface package and tests |
| 16 | `sql/12_prediction_compare.sql`, `sql/12b_prediction_view.sql` | Prediction back-test and final prediction view |

## 5. Data loading and cleaning

`rainfall_raw.csv → rainfall_ext (external table) → rainfall_staging → rain_load_pkg → rainfall_daily`. Good rows are inserted with FORALL; bad rows go to `rainfall_rejected` with a reason; every run is recorded in `load_report`.

- Real load: **109,590 read, 109,590 loaded, 0 rejected.**
- The rejection path was proven with a labelled test file (`data/test/rainfall_test.csv`, 8 deliberate bad rows: unknown district, invalid date, date out of range, missing, non-numeric, negative, 500 mm, duplicate). All 8 were rejected with their own reason.
- Finding: neighbouring districts are correlated (Kicukiro and Nyarugenge record the same value on 431 rainy days), so payouts in neighbouring districts tend to happen together.

![Load report](docs/screenshots/p3_load_report.png)
![Profile](docs/screenshots/p3_profile.png)
![Wettest days](docs/screenshots/p3_wettest_days.png)
![Neighbour pairs](docs/screenshots/p3_neighbour_pairs.png)

## 6. Business rules, roles and PL/SQL

| Rule | Enforced by |
|---|---|
| One policy per farmer, crop and season | `uq_policy_rule1`, `policy_pkg` |
| Policy bought before the season starts | `policy_pkg.buy_policy` (ORA-20202) |
| Rainfall between 0 and the maximum | `ck_rain_mm`, `rain_load_pkg` |
| One claim per policy, only below the trigger | `uq_claim_policy`, `ck_claim_below`, `claims_pkg` |
| Payout never above the sum insured | `calc_payout`, `ck_claim_payout`, `trg_claim_payout` (ORA-20403) |
| Officer cannot decide on their own policy | `claims_pkg.decide_claim` (ORA-20306) |
| Approved payouts cannot be edited | `trg_claim_lock` (ORA-20401) |
| Product terms locked once the season starts | `trg_term_freeze` (ORA-20402) |
| Inactive users blocked; roles and cooperative scoping | `auth_pkg` (ORA-20101 to 20104) |

- **Packages:** `auth_pkg`, `policy_pkg`, `claims_pkg`, `terms_pkg`, `report_pkg`, `rain_load_pkg`, `app_pkg`; function `calc_payout`.
- **BULK COLLECT with FORALL:** `claims_pkg.process_season` and `rain_load_pkg`.
- **Explicit cursor:** `report_pkg.cooperative_report`.
- **Custom exceptions:** codes -20101 to -20503, each with a clear message.
- **Six triggers:** claim audit history, approved-claim lock, term freeze, payout check, notifications, term audit.
- **Audit:** every refused action is written to `audit_log` in an autonomous transaction.

![calc_payout](docs/screenshots/p4_calc_payout.png)
![Security errors](docs/screenshots/p4_auth_errors.png)
![Denied actions in audit_log](docs/screenshots/p4_audit_denied.png)
![Claims created](docs/screenshots/p4_claims_created.png)
![Terms locked](docs/screenshots/p4_terms_tests.png)
![Audit history](docs/screenshots/p4_audit_update.png)
![Notification](docs/screenshots/p4_notification.png)

## 7. Easy way to use the system (Option B)

`app_pkg` has one procedure per user action. Each takes the acting username; the role and status checks run inside the database. Results and refusals are printed with `DBMS_OUTPUT`. Run `SET SERVEROUTPUT ON` first.

| User action | Call |
|---|---|
| Manager buys a policy for a farmer | `EXEC app_pkg.buy_policy('manager_huye', farmer_id, crop_id, season_id, sum_insured);` |
| Admin creates the claims for a season | `EXEC app_pkg.create_claims('admin1', season_id);` |
| Claims officer approves or rejects a claim | `EXEC app_pkg.decide_claim('officer1', claim_id, 'APPROVED', 'reason');` |
| Underwriter changes product terms | `EXEC app_pkg.update_terms('underwriter1', term_id, trigger_mm, exit_mm, max_sum);` |
| Manager sees their cooperative report | `EXEC app_pkg.coop_report('manager_huye');` |

Tests: `sql/11b_app_tests.sql`.

![Option B tests](docs/screenshots/p7_option_b_tests.png)

## 8. Answers, findings and prediction

Questions (`sql/09_analytics.sql`): Q1 riskiest district-seasons, Q2 payouts by cooperative and season, Q3 payout cap scenarios, Q4 payouts per year, Q5 Season B 2027 prediction.

The 570 simulated policies (30 farmers × 19 seasons) were run against the real rainfall: **160 claims (28 %)**, total payout **23,139,559 RWF** (simulated) on 114,000,000 of cover.

![Payout per year](docs/screenshots/chart1_payout_per_year.png)
![Payout by cap](docs/screenshots/chart2_payout_by_cap.png)
![Riskiest districts](docs/screenshots/chart3_riskiest_districts.png)

**Finding 1 – payouts cluster in a few bad years.** 2017 alone produced 7.29 of the 23.14 million (about 31 %); 2020, 2021 and 2025 produced none. An insurer needs reserves for bad years, not for an average year.

**Finding 2 – farmers in the same area are hit together, and Season B is riskier.** Claims come in groups of 10 (one cooperative, one district). Season B produced 90 of the 160 claims. The most variable district-seasons are Ngororero B (51.8 %), Nyamagabe A (39.2 %) and Nyabihu B (34.0 %).

**Finding 3 – the payout cap controls the budget.** 100 % cap: 23,139,559; 80 %: 20,356,552 (−12 %); 60 %: 16,131,409 (−30 %).

### Prediction: two methods compared

Season B 2027 rainfall was predicted with two methods: a **straight-line trend** and the **10-year average**. To compare them fairly, both were back-tested: predict Season B 2025 using only 2016–2024, then compare with the real 2025 rainfall in all 30 districts (`sql/12_prediction_compare.sql`).

| Method | Average error (30 districts) | Districts where closer |
|---|---|---|
| Straight-line trend | 141 mm | 15 |
| 10-year average | **129 mm** | 15 |

The average was slightly more accurate, so the system uses it (`v_ai_prediction`, `sql/12b_prediction_view.sql`); the trend is kept as a second opinion. With one back-test year the result is indicative.

| District | Average 2027 | Trend 2027 | Trigger 2027 | Expected result |
|---|---|---|---|---|
| Huye | 504 mm | 608 mm | 419 mm | Above trigger – no payout expected |
| Musanze | 452 mm | 421 mm | 370 mm | Above trigger – no payout expected |
| Nyagatare | 296 mm | 325 mm | 249 mm | Above trigger – no payout expected |

The view warns users with `CLOSE TO TRIGGER - WATCH` when the prediction is less than 10 % above the trigger. A payout in 2027 remains possible: historically about one season in four paid out.

![Prediction back-test](docs/screenshots/p8_prediction_compare.png)
![Prediction view](docs/screenshots/p6_prediction_view.png)

## 9. Ask your system (AI)

`notebook/ask_your_system.ipynb` lets a user type a question in normal words and get an answer from the data.

- It connects as **`cropins_ai`**, a read-only user that can only `SELECT` from the five `v_ai_` views (`sql/10b_ai_user.sql`). It cannot see tables and cannot change data.
- It sends the view rows and the question to a free-tier model (Groq, `openai/gpt-oss-120b`), with rules: answer only from the data, never invent numbers, and reply "Not in the data." otherwise.
- Secrets (the database password and the Groq key) are read from Windows environment variables, never written in the code.

To run it: set `CROPINS_AI_PASSWORD` and `GROQ_API_KEY` as Windows user environment variables, then `pip install oracledb requests jupyter`, `cd notebook`, `jupyter notebook`, and run all cells.

![Ask your system](docs/screenshots/p6_ask_your_system.png)
![Read-only: view works](docs/screenshots/p6_ai_view_ok.png)
![Read-only: no table access](docs/screenshots/p6_ai_no_table.png)
![Read-only: no changes](docs/screenshots/p6_ai_no_delete.png)

## 10. Limitations

- Farmers, policies and claims are simulated; only the rainfall is real. All amounts are simulated, in RWF.
- District coordinates are approximate centres, and the season dates approximate the Rwanda cropping calendar. Season C is not modelled.
- Triggers and exits come from the same ten years used to test the system, so the 28 % payout rate is a back-test, not a forecast.
- The prediction uses only 9–10 seasons per district, and the back-test only one year.
- The AI uses a free-tier API, so answers can be delayed by its rate limit, and it needs internet.
