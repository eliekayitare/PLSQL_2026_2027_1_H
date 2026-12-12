# Answers and findings

Real data: 14,837 village rows from knowbee/rwanda gave 2,148 cells and 14,837 villages after cleaning; 10,342 HOTOSM places located 121 villages.

Generated on top of them: 10,042 residents in 416 villages (one per sector, all 30 districts), 4,992 closed sessions and 78,427 QR scans, December 2025 to November 2026. Every row went through the PL/SQL packages.

## Q1. Monthly attendance rate by village, cell, sector and district

![Q1](charts/q1_attendance.png)

Nationally the rate went from 77.8% in Dec 2025 to 68.2% in Nov 2026. In Nov 2026 Nyarugenge was lowest (52.5%) and Nyabihu highest (81.3%). Every level is in `v_attendance_rate` (GROUP BY ROLLUP), and officers see their own area with `app.officer_dashboard`.

## Q2. Residents who missed three or more sessions in a row

![Q2](charts/q2_streaks.png)

2,331 residents (23.2%) had at least one run of 3+ misses; 661 active residents are still in one, the longest being 12 sessions. Names are in `v_missed_streak` (MATCH_RECOGNIZE) and `app.officer_absentees`; the trigger on closing a session raises an ABSENT_3_IN_A_ROW alert the moment someone reaches three.

## Q3. Planned tasks completed, by district and month

![Q3](charts/q3_tasks.png)

7,927 of 9,973 planned tasks were completed (79.5%). Completion was 82.7% in dry-season months and 74.9% in rainy-season months (March-May, October-November). Month by month: `v_task_completion`.

## Q4. Materials used most, and where shortages occur

![Q4](charts/q4_materials.png)

Gravel (1,525 sessions) and Broom (1,510) were used most, but the spread is narrow (down to 1,386 for Hoe) because the simulation picks materials evenly; with real data this ranking is the useful part. 3,757 of 14,976 material lines (25.1%) got less than requested; Gicumbi had the most. Each shortage raised a MATERIAL_SHORTAGE alert (trigger).

## Q5. Challenges reported most often, and where

![Q5](charts/q5_challenges.png)

| Challenge | Reports | Most reported in |
|---|---:|---|
| Not enough tools | 1,914 | Gasabo / Remera (11) |
| Low turnout | 724 | Kamonyi / Kayumbu (11) |
| Heavy rain | 691 | Gasabo / Gisozi (5) |
| Session started late | 108 | Bugesera / Gashora (2, tied with 12 more) |
| Minor injury on site | 101 | Gicumbi / Shangasha (3) |
| Materials arrived late | 96 | Bugesera / Kamabuye (2, tied with 6 more) |
| Work site hard to reach | 76 | Gatsibo / Nyagihanga (2, tied with 6 more) |

## Q6. Expected attendance next month, by district

![Q6](charts/q6_forecast.png)

Two methods were backtested walk-forward over every district: the linear trend's mean absolute error was 7.06 points and the 3-month average's 6.74 points. The better one is used per district (linear in 7 of 30). 15 districts are forecast under 70% and got a FORECAST_LOW alert: Nyarugenge (59.3%), Nyaruguru (61.3%), Rusizi (61.7%), Kicukiro (61.8%), Rubavu (62.3%), Bugesera (62.4%), Gakenke (64.7%), Gisagara (65.3%), Kamonyi (65.4%), Kayonza (66.7%), Nyamasheke (67.1%), Ngoma (67.4%), Rulindo (67.5%), Ruhango (68.3%), Huye (69.7%).

| District | Linear | 3-mo avg | Error L | Error M | Used | Forecast | People |
|---|---:|---:|---:|---:|---|---:|---:|
| Nyarugenge | 57.5% | 59.3% | 7.5 | 6.82 | MA3 | 59.3% | 145 of 244 |
| Nyaruguru | 61.3% | 62.6% | 7.55 | 7.92 | LINEAR | 61.3% | 199 of 324 |
| Rusizi | 61.7% | 63.1% | 5.31 | 5.58 | LINEAR | 61.7% | 266 of 432 |
| Kicukiro | 61.8% | 63.8% | 5.21 | 5.7 | LINEAR | 61.8% | 135 of 219 |
| Rubavu | 62.3% | 65.4% | 6.93 | 8.05 | LINEAR | 62.3% | 128 of 205 |
| Bugesera | 62.4% | 64.6% | 6.9 | 7.18 | LINEAR | 62.4% | 223 of 358 |
| Gakenke | 65.7% | 64.7% | 6.9 | 6.08 | MA3 | 64.7% | 309 of 478 |
| Gisagara | 65.3% | 64.3% | 6.3 | 6.83 | LINEAR | 65.3% | 203 of 311 |
| Kamonyi | 65.2% | 65.4% | 7.88 | 7.34 | MA3 | 65.4% | 142 of 217 |
| Kayonza | 66.7% | 66.1% | 5.06 | 5.58 | LINEAR | 66.7% | 175 of 262 |
| Nyamasheke | 65.7% | 67.1% | 8.35 | 7.87 | MA3 | 67.1% | 216 of 322 |
| Ngoma | 65.4% | 67.4% | 7.56 | 7.44 | MA3 | 67.4% | 222 of 330 |
| Rulindo | 67.5% | 67.5% | 7.44 | 6.86 | MA3 | 67.5% | 222 of 328 |
| Ruhango | 68.4% | 68.3% | 5.12 | 5.06 | MA3 | 68.3% | 141 of 207 |
| Huye | 70.8% | 69.7% | 7.78 | 7.04 | MA3 | 69.7% | 226 of 325 |
| Nyanza | 71% | 70.3% | 6.36 | 5.53 | MA3 | 70.3% | 155 of 220 |
| Gicumbi | 72.5% | 70.6% | 7.9 | 7.88 | MA3 | 70.6% | 350 of 496 |
| Muhanga | 68.9% | 71% | 8.78 | 7.47 | MA3 | 71% | 180 of 253 |
| Karongi | 73.1% | 73.4% | 6.46 | 6.1 | MA3 | 73.4% | 203 of 277 |
| Nyamagabe | 77.6% | 76% | 8.65 | 8.35 | MA3 | 76% | 289 of 380 |
| Rutsiro | 79% | 76.6% | 7.21 | 6.57 | MA3 | 76.6% | 232 of 303 |
| Burera | 77.9% | 76.9% | 6.49 | 6.2 | MA3 | 76.9% | 302 of 393 |
| Rwamagana | 79.4% | 78% | 6.32 | 6.1 | MA3 | 78% | 211 of 270 |
| Nyagatare | 78.1% | 78.6% | 6.15 | 5.47 | MA3 | 78.6% | 273 of 347 |
| Gasabo | 79.3% | 79% | 6.62 | 6.36 | MA3 | 79% | 253 of 320 |
| Gatsibo | 80.3% | 79.9% | 7.36 | 6.71 | MA3 | 79.9% | 251 of 314 |
| Musanze | 82.8% | 80.5% | 9.41 | 8.75 | MA3 | 80.5% | 250 of 311 |
| Nyabihu | 83.3% | 81% | 6.79 | 6.55 | MA3 | 81% | 246 of 304 |
| Ngororero | 85.4% | 83% | 6.98 | 5.63 | MA3 | 83% | 250 of 301 |
| Kirehe | 84.6% | 83% | 8.53 | 7.22 | MA3 | 83% | 231 of 278 |

## Findings

From the real source data:

1. **One cell was listed twice.** Kirehe › Mahama has both "Munini" (9 villages) and "Umunini" (1 village, Ihuriro): the same cell with the Kinyarwanda prefix *U-*. The raw file therefore has 2,149 cells; after folding the variant there are 2,148, the official count.
2. **OpenStreetMap names few villages.** 9,522 of 10,342 HOTOSM places (92%) have no name, and 488 named ones match no village in their sector. Only 121 villages (0.8%) could be placed on a map, so a location layer needs another source.

From the generated sessions (they show what the system reports, not real Rwandan behaviour):

3. **Rain costs work.** Task completion falls from 82.7% in dry months to 74.9% in rainy ones, and HEAVY_RAIN is among the most reported challenges.
4. **Long absence is common but specific.** 23.2% of residents had a run of 3+ misses and 661 are still in one (longest 12 sessions); because the system names them, leaders can follow up person by person instead of chasing a village-wide rate.
5. **Shortages are common.** 25.1% of material lines received less than requested, most often in Gicumbi, Gakenke, Rulindo.
