# Reports & Analytics evidence

The reports describe the first 25,000 rows staged from the NYC DOB BIS export in file order. Oracle loaded 24,975 and rejected 25. Simulated SecondLook cases are separate. The case answers use `SL_V_SESSION_CASES` to enforce the signed-in user's existing scope.

## Historical coverage

All 24,975 loaded rows have a stored issue date. Stored dates range from 0202-08-16 to 2017-10-18. Ten are before 1900 and should be treated as suspect. There are 261 observed months across 55 observed years. Only 1975–1988 contain rows in all twelve months. No rows in the import are dated 1989–2010. An observed month can still be incomplete, and an absent month cannot be interpreted as zero NYC violations.

Run these read-only checks as the schema owner in SQL Developer:

```sql
SELECT COUNT(*) AS loaded, COUNT(issue_date) AS dated,
       MIN(issue_date) AS first_issue, MAX(issue_date) AS last_issue,
       COUNT(CASE WHEN issue_date < DATE '1900-01-01' THEN 1 END) AS suspect_early
FROM sl_violations WHERE source_system = 'NYC_DOB_BIS';

SELECT month_start, violation_count
FROM sl_v_monthly_violations ORDER BY month_start;

SELECT EXTRACT(YEAR FROM month_start) AS issue_year, COUNT(*) AS observed_months,
       SUM(violation_count) AS recorded_violations
FROM sl_v_monthly_violations
GROUP BY EXTRACT(YEAR FROM month_start) ORDER BY issue_year;
```

The case and historical evidence remain unchanged when the page shows only the two categorical charts. The relative frequency of a violation type by year is still available under question two.

## Prediction scope change

The original proposal called for next-month violation counts using a moving average and a seasonal baseline. The monthly forecast was not implemented because the Oracle batch has incomplete coverage. The original BIS ZIP has 2,478,149 source rows, 34 with missing or invalid issue dates, and 693 observed months. Reproduce the streaming coverage check with `python data/inspect_dob_coverage.py data/DOB_Violations.zip`. The [BIS catalog](https://data.cityofnewyork.us/resource/3h2n-5cm9) directs users to a separate, partly overlapping [Safety Violations feed](https://data.cityofnewyork.us/d/855j-jady) for newer records. The Safety feed investigation found no class with a verified 24-month comparable window from December 2024 through November 2026. For example, Category 1 elevator failure-to-file records occurred on six issue dates, with recent batches moving from September 2024 to August 2025 to October 2026.

### Historical disposition-duration alternative

SecondLook uses calendar days from NYC issue date to recorded disposition for the academic prediction demonstration. The imported dataset has enough dated pairs for a historical comparison without relying on monthly coverage. Of 24,975 rows, 23,043 were eligible. There were 1,921 missing dispositions, five reversed pairs, and six additional pairs with issue dates before 1900. Four more early issue dates were among the missing dispositions. Dispositions after the fixed archive cutoff of 27 November 2026 are excluded. The evaluation retained 216 same-day dispositions and 5,538 durations over 3,652 days. The longest eligible interval was 44,588 days, which could reflect a source error.

For each cutoff, train on records issued and disposed before the cutoff. Predict the test records using the overall training median and the type median. Use the overall median for types with fewer than 20 training rows, including missing types. MAE is the average absolute difference from the recorded duration. The same observations are used for both methods.

| Issue-date test cohort | Training rows | Test rows | Overall median MAE | Type median MAE |
|---|---:|---:|---:|---:|
| 1988 | 616 | 18,388 | 1,466.89 days | 1,437.82 days |
| 2011–2017 | 21,369 | 39 | 808.21 days | 808.21 days |

Reports shows the 1988 comparison and uses the same pre-1988 training data for its type selector. `SL_CASE_API.REPORT_PREDICTION` checks the active Oracle identity and returns only aggregate scores and estimates. The selector lists types observed in training. It shows the type median when at least 20 records support it and labels the overall median fallback with its supporting sample size. Types outside that selector have no displayed estimate.

The type method reduced 1988 MAE by 29.07 days, about 2%. The later cohort is small and every type prediction fell back to the overall median. The model uses only the type at prediction time. It assumes the type was known at issue and the disposition was available by its recorded date. The archive lacks revision and publication history, so later edits or backfills cannot be ruled out. The test uses only known eligible dispositions, which can favor records that eventually received a recorded disposition. The old sample, large errors and extreme dates limit use to a historical benchmark. The estimate does not measure SecondLook's simulated case resolution time or set a legal or correction deadline.

To reproduce the comparison in Oracle, run the following with the 1988 window. For the later test, substitute `2011-01-01` and `2018-01-01`.

```sql
WITH settings AS (
    SELECT DATE '1988-01-01' AS cutoff, DATE '1989-01-01' AS test_end FROM dual
), clean AS (
    SELECT TRUNC(issue_date) AS issued, TRUNC(disposition_date) AS disposed,
           UPPER(TRIM(violation_type_code)) AS type_code,
           TRUNC(disposition_date) - TRUNC(issue_date) AS duration
    FROM sl_violations
    WHERE source_system = 'NYC_DOB_BIS' AND issue_date >= DATE '1900-01-01'
      AND TRUNC(disposition_date) BETWEEN TRUNC(issue_date) AND DATE '2026-11-27'
), train AS (
    SELECT c.* FROM clean c CROSS JOIN settings s
    WHERE c.issued < s.cutoff AND c.disposed < s.cutoff
), overall AS (
    SELECT COUNT(*) AS training_rows, MEDIAN(duration) AS predicted FROM train
), by_type AS (
    SELECT type_code, MEDIAN(duration) AS predicted
    FROM train WHERE type_code IS NOT NULL
    GROUP BY type_code HAVING COUNT(*) >= 20
)
SELECT MAX(o.training_rows) AS training_rows, COUNT(*) AS test_rows,
       ROUND(AVG(ABS(c.duration - o.predicted)), 2) AS overall_mae,
       ROUND(AVG(ABS(c.duration - COALESCE(t.predicted, o.predicted))), 2) AS type_mae
FROM clean c CROSS JOIN settings s CROSS JOIN overall o
LEFT JOIN by_type t ON t.type_code = c.type_code
WHERE c.issued >= s.cutoff AND c.issued < s.test_end;
```
