# Assignment 4: The AUCA Registrar Module – Procedures and Functions

**Course:** INSY 8311 – Database Development with PL/SQL
**Student Name:** Kwihangana Enock
**Student ID:** 20252SEN187
**Branch Name:** `20252SEN187_enock_kwihangana_assignment4`

## 1. How the module is organised

Run the scripts in this order as the `lecturer` user on XEPDB1:

| Script | Phase | Objects / content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` table, `REGISTRAR_LOG_SEQ`, 3 baseline queries |
| `02_functions.sql` | 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll` + test SELECTs |
| `03_procedures.sql` | 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa` + tests (rolled back) |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas`, `pr_course_report` + tests |
| `05_registration_day_test.sql` | 4 | Registration Day integration test, ends with `ROLLBACK` |
| `20252SEN187_enock_kwihangana_assignment4.pdf` | – | Report: code, screenshots, test table |

Which object calls which:

- `fn_can_enroll` → `fn_seats_left`
- `pr_enroll_student` → `fn_can_enroll`, `fn_student_name`, `pr_log_action`
- `pr_record_score` → `pr_round_score`, `fn_letter_grade`, `pr_log_action`
- `pr_recalculate_gpa` → `fn_student_average`, `pr_log_action`
- `pr_recalculate_all_gpas` → `pr_recalculate_gpa`
- `pr_course_report` → `fn_seats_left`, `fn_letter_grade`

The module is structured in dependency order from the bottom up. First, the logging table and sequence are created in Phase 0 so audit logs have a place to go. Next, the five helper functions are created in Phase 1 before any procedures because the procedures rely on them to validate rules and calculate values (for example, `pr_enroll_student` calls `fn_can_enroll` and `fn_student_name`). Finally, batch procedures and the integration test come last since they orchestrate the core procedures built in Phase 2.

## 2. Design decisions

- **Why `fn_can_enroll` returns VARCHAR2 instead of BOOLEAN:** SQL queries (such as `SELECT fn_can_enroll(...) FROM dual`) cannot evaluate PL/SQL `BOOLEAN` types—doing so raises `ORA-00902: invalid datatype` or `ORA-06552`. Returning a `VARCHAR2` allows the function to be tested directly inside standard SQL `SELECT` statements while also returning the exact rule failure reason (such as `'COURSE FULL'` or `'GPA TOO LOW'`) instead of a plain `FALSE`.
- **Why no function or procedure has COMMIT/ROLLBACK (R9):** Keeping transaction control out of stored subprograms ensures the caller controls whether changes are permanent or undone. Because `pr_log_action` runs in the same transaction without `AUTONOMOUS_TRANSACTION`, ending the test scripts with `ROLLBACK` cleanly wipes both test enrollments/scores and test audit log rows so the scripts can be re-run repeatedly on the same database.
- **How R4 finds the course level from the course code:** Using `REGEXP_SUBSTR(v_course_code, '[0-9]')` extracts the first digit from codes like `CS501` or `MATH201`. Checking if that digit equals `'5'` identifies 500-level courses regardless of how many letters are in the department prefix.
- **Why `pr_record_score` reads the old score with `MAX()`:** Using `SELECT MAX(score)...` always returns a single row (with `NULL` values if the `enrollment_id` does not exist) instead of raising `NO_DATA_FOUND`. This lets the procedure still validate the score range first, then detect a missing enrollment cleanly using `SQL%ROWCOUNT = 0` after the `UPDATE`.

## 3. Phase 3 results compared with the Phase 0 GPA check

Numbers from my run:

| Check | Result |
|---|---|
| Phase 0 GPA check (difference > 0.5) | 1 student (1050 Xander Morris: stored 3.00, R7 gives 3.62) |
| `pr_recalculate_all_gpas` default (`p_min_graded` = 1) | changed 47, unchanged 0 |
| `pr_recalculate_all_gpas(p_min_graded => 3)` | changed 5, unchanged 0 |

The Phase 0 baseline query filtered with `WHERE ABS(s.gpa - g.r7_gpa) > 0.5`, which only caught large discrepancies like student 1050 (3.00 vs 3.62). However, almost every student's initial stored GPA in the starter table was a rounded number (such as `3.80` or `3.30`) that differed slightly by `0.01` to `0.49` from their exact calculated R7 average (`AVG(score) / 25`). Since `pr_recalculate_all_gpas` updates any GPA where `p_new_gpa != p_old_gpa`, all 47 active students with at least one graded course were updated.

## 4. Phase 4 results

All tests gave the expected result except two (details in the PDF):

- T13: 1010 went 2.80 → 3.50 (expected 3.05)
- T15: 70 enrollments after ROLLBACK (expected 75)

My `ENROLLMENTS` table started with 70 rows instead of 75 because five rows from the original starter script (enrollment IDs 8, 20, 26, 50, and 70) were missing from my schema. Two of those missing rows belonged to student 1010 (scores 70 and 71), so during T13 the only graded score for 1010 was the new `87.5` from T8 (`87.5 / 25 = 3.50` instead of `(70 + 71 + 87.5) / 3 / 25 = 3.05`). For T15, returning to 70 rows confirms `ROLLBACK` restored the exact starting count.

## 5. Challenges

- **ORA-00904 in the Phase 4 test cursor:** When writing `c_requests` with a `UNION ALL` of literal rows from `dual`, placing `ORDER BY req_no` directly after the `UNION ALL` caused `ORA-00904: "REQ_NO": invalid identifier` because the column alias was only defined in the first `SELECT` branch. Wrapping the `UNION ALL` inside an inline view (`FROM (...) ORDER BY req_no`) resolved the error.
- **Investigating the T13/T15 discrepancy:** Seeing `3.50` instead of `3.05` and `70` instead of `75` initially looked like a bug in `pr_recalculate_gpa`. Querying `enrollments` and comparing against the starter script revealed the 5 missing baseline rows in my schema and confirmed the PL/SQL math was accurate.

## 6. Lessons learned

- **Parameter modes (`IN`, `OUT`, `IN OUT`):** `IN` is read-only for inputs, `OUT` passes results or status messages back to the caller (like `p_message` and `p_new_gpa`), and `IN OUT` lets a procedure modify a variable in place (like `pr_round_score` changing `87.3` directly to `87.5`).
- **Default values and named notation:** Giving parameters `DEFAULT` values (like `p_min_graded IN NUMBER DEFAULT 1` or `p_department DEFAULT NULL`) makes procedures flexible, and named notation (`p_min_graded => 3`) lets callers pass specific arguments without worrying about parameter order.
- **SQL vs PL/SQL interoperability:** Functions that avoid DML and return SQL-compatible data types (`NUMBER`, `VARCHAR2`) can be called directly inside `SELECT` queries, reducing duplicate logic across reports and procedures.
- **Transaction control:** Keeping `COMMIT` and `ROLLBACK` out of stored procedures prevents partial commits during multi-step workflows and makes automated testing safe and repeatable.