# Answers and findings

Real data: 14,837 village rows from knowbee/rwanda gave 2,148 cells and 14,837 villages after cleaning; 10,342 HOTOSM places located 121 villages.

Generated on top of them: 10,002 residents in 416 villages (one per sector, all 30 districts), 4,992 closed sessions and 78,622 QR scans, December 2025 to November 2026. Every row went through the PL/SQL packages.

## Q1. Monthly attendance rate by village, cell, sector and district

![Q1](charts/q1_attendance.png)

Nationally the rate went from 77.9% in Dec 2025 to 68.3% in Nov 2026. In Nov 2026 Kamonyi was lowest (55.3%) and Muhanga highest (83.8%). Every level is in `v_attendance_rate` (GROUP BY ROLLUP), and officers see their own area with `app.officer_dashboard`.

## Q2. Residents who missed three or more sessions in a row

![Q2](charts/q2_streaks.png)

2,257 residents (22.6%) had at least one run of 3+ misses; 620 active residents are still in one, the longest being 12 sessions. Names are in `v_missed_streak` (MATCH_RECOGNIZE) and `app.officer_absentees`; the trigger on closing a session raises an ABSENT_3_IN_A_ROW alert the moment someone reaches three.

## Q3. Planned tasks completed, by district and month

![Q3](charts/q3_tasks.png)

7,887 of 9,977 planned tasks were completed (79.1%). Completion was 82.6% in dry-season months and 74.1% in rainy-season months (March-May, October-November). Month by month: `v_task_completion`.

## Q4. Materials used most, and where shortages occur

![Q4](charts/q4_materials.png)

Burnt brick (1,513 sessions) and Wheelbarrow (1,503) were used most, but the spread is narrow (down to 1,407 for Hoe) because the simulation picks materials evenly; with real data this ranking is the useful part. 3,722 of 14,976 material lines (24.9%) got less than requested; Gicumbi had the most. Each shortage raised a MATERIAL_SHORTAGE alert (trigger).

## Q5. Challenges reported most often, and where

![Q5](charts/q5_challenges.png)

| Challenge | Reports | Most reported in |
|---|---:|---|
| Not enough tools | 1,858 | Gasabo / Kacyiru (11, tied with 1 more) |
| Low turnout | 760 | Karongi / Gitesi (9) |
| Heavy rain | 704 | Huye / Mbazi (5, tied with 1 more) |
| Minor injury on site | 117 | Gatsibo / Kiramuruzi (3) |
| Session started late | 100 | Bugesera / Ngeruka (2, tied with 7 more) |
| Work site hard to reach | 97 | Burera / Nemba (2, tied with 6 more) |
| Materials arrived late | 90 | Burera / Gitovu (2, tied with 13 more) |

## Q6. Expected attendance next month, by district

![Q6](charts/q6_forecast.png)

Two methods were backtested walk-forward over every district: the linear trend's mean absolute error was 7.02 points and the 3-month average's 6.66 points. The better one is used per district (linear in 8 of 30). 16 districts are forecast under 70% and got a FORECAST_LOW alert: Kamonyi (58.8%), Karongi (59.6%), Nyabihu (60.9%), Bugesera (63%), Nyamasheke (63%), Rubavu (63.1%), Nyarugenge (63.8%), Gatsibo (63.9%), Nyaruguru (65.8%), Ngoma (67.4%), Rwamagana (67.8%), Nyamagabe (68.1%), Kirehe (68.3%), Kicukiro (68.8%), Nyagatare (69%), Ngororero (69.8%).

| District | Linear | 3-mo avg | Error L | Error M | Used | Forecast | People |
|---|---:|---:|---:|---:|---|---:|---:|
| Kamonyi | 58.8% | 62.1% | 7.3 | 7.56 | LINEAR | 58.8% | 154 of 262 |
| Karongi | 59.6% | 60.1% | 4.07 | 5.14 | LINEAR | 59.6% | 174 of 292 |
| Nyabihu | 60.1% | 60.9% | 6.39 | 6.12 | MA3 | 60.9% | 174 of 286 |
| Bugesera | 63% | 66.6% | 6.28 | 6.62 | LINEAR | 63% | 208 of 330 |
| Nyamasheke | 63% | 64.2% | 4.85 | 5.3 | LINEAR | 63% | 190 of 302 |
| Rubavu | 62.1% | 63.1% | 7.04 | 6.47 | MA3 | 63.1% | 160 of 253 |
| Nyarugenge | 63.8% | 64.3% | 6.15 | 6.52 | LINEAR | 63.8% | 142 of 223 |
| Gatsibo | 62.3% | 63.9% | 8.24 | 8.09 | MA3 | 63.9% | 181 of 283 |
| Nyaruguru | 62% | 65.8% | 6.23 | 5.41 | MA3 | 65.8% | 206 of 313 |
| Ngoma | 68.2% | 67.4% | 5.4 | 4.94 | MA3 | 67.4% | 217 of 322 |
| Rwamagana | 67.8% | 69.1% | 7.37 | 7.42 | LINEAR | 67.8% | 214 of 315 |
| Nyamagabe | 68.1% | 68.2% | 4.12 | 4.18 | LINEAR | 68.1% | 281 of 413 |
| Kirehe | 69.3% | 68.3% | 7.61 | 7.24 | MA3 | 68.3% | 180 of 264 |
| Kicukiro | 69.6% | 68.8% | 8.26 | 6.77 | MA3 | 68.8% | 158 of 229 |
| Nyagatare | 67.5% | 69% | 9.39 | 8.72 | MA3 | 69% | 226 of 328 |
| Ngororero | 70% | 69.8% | 6.48 | 5.85 | MA3 | 69.8% | 186 of 266 |
| Gasabo | 70.5% | 70.8% | 8.07 | 7.3 | MA3 | 70.8% | 231 of 326 |
| Musanze | 72.3% | 71.7% | 7.9 | 6.89 | MA3 | 71.7% | 220 of 307 |
| Kayonza | 74.9% | 71.7% | 8.45 | 8.29 | MA3 | 71.7% | 193 of 269 |
| Nyanza | 77% | 74.8% | 6.28 | 6.04 | MA3 | 74.8% | 173 of 231 |
| Gisagara | 78.7% | 75.7% | 6.59 | 5.28 | MA3 | 75.7% | 203 of 268 |
| Rusizi | 80.8% | 77.1% | 7.36 | 6.43 | MA3 | 77.1% | 284 of 368 |
| Ruhango | 77.5% | 77.5% | 10.06 | 8.88 | MA3 | 77.5% | 166 of 214 |
| Gicumbi | 77.8% | 77.8% | 7.44 | 7.75 | LINEAR | 77.8% | 342 of 439 |
| Huye | 79.2% | 78.5% | 7.7 | 7.48 | MA3 | 78.5% | 273 of 348 |
| Rulindo | 80.1% | 79.2% | 6.95 | 6.95 | MA3 | 79.2% | 301 of 380 |
| Gakenke | 81.9% | 81.5% | 7.17 | 6.89 | MA3 | 81.5% | 357 of 438 |
| Rutsiro | 85% | 83% | 6.25 | 5.19 | MA3 | 83% | 259 of 312 |
| Burera | 86.3% | 83.5% | 7.58 | 6.87 | MA3 | 83.5% | 348 of 417 |
| Muhanga | 84.7% | 83.5% | 7.74 | 7.23 | MA3 | 83.5% | 227 of 272 |

## Findings

From the real source data:

1. **One cell was listed twice.** Kirehe › Mahama has both "Munini" (9 villages) and "Umunini" (1 village, Ihuriro): the same cell with the Kinyarwanda prefix *U-*. The raw file therefore has 2,149 cells; after folding the variant there are 2,148, the official count.
2. **OpenStreetMap names few villages.** 9,522 of 10,342 HOTOSM places (92%) have no name, and 488 named ones match no village in their sector. Only 121 villages (0.8%) could be placed on a map, so a location layer needs another source.

From the generated sessions (they show what the system reports, not real Rwandan behaviour):

3. **Rain costs work.** Task completion falls from 82.6% in dry months to 74.1% in rainy ones, and HEAVY_RAIN is among the most reported challenges.
4. **Long absence is common but specific.** 22.6% of residents had a run of 3+ misses and 620 are still in one (longest 12 sessions); because the system names them, leaders can follow up person by person instead of chasing a village-wide rate.
5. **Shortages are common.** 24.9% of material lines received less than requested, most often in Gicumbi, Burera, Gakenke.
