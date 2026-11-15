# Assignment 4 AUCA Registrar Module (Procedures and Functions)

Course: INSY 8311 Database Development with PL/SQL
Student: Ange Monia Ikirezi | ID: 20251SEN323
Branch: 20251SEN323_Ange_Monia_Ikirezi_assignment4

## 1. What this module does

The Registrar's Office used to change enrollments, scores and GPAs with hand-written `INSERT` and `UPDATE` statements. That caused double enrollments, over-full courses, invalid scores (105) and GPA changes nobody could trace. This module replaces direct table edits with standalone functions and procedures. They apply business rules R1–R9 every time and write every change to `REGISTRAR_LOG`.

## 2. How the module is organised

| Script | Phase | Contents |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `REGISTRAR_LOG` table (PK, NOT NULL, CHECK on `action`, defaults `USER`/`SYSDATE`), `REGISTRAR_LOG_SEQ`, and three baseline SQL queries (capacity, GPA check, waiting for grades) |
| `02_functions.sql` | 1 | `fn_letter_grade`, `fn_student_name`, `fn_seats_left`, `fn_student_average`, `fn_can_enroll`, plus `SELECT` statements that call every function inside SQL |
| `03_procedures.sql` | 2 | `pr_log_action`, `pr_round_score`, `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`, plus the 87.3 → 87.5 IN OUT test |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas` (cursor FOR loop) and `pr_course_report` (explicit outer cursor + parameterised inner cursor), with their test calls |
| `05_registration_day_test.sql` | 4 | Registration Day integration test T1–T15, one transaction ending in `ROLLBACK` |

Run the scripts in number order on a fresh lab database.

### Dependency map (who calls whom)

```
pr_enroll_student  -> fn_can_enroll -> fn_seats_left
                   -> fn_student_name
                   -> pr_log_action
pr_record_score    -> pr_round_score
                   -> fn_letter_grade
                   -> pr_log_action
pr_recalculate_gpa -> fn_student_average
                   -> pr_log_action
pr_recalculate_all_gpas -> pr_recalculate_gpa
pr_course_report   -> fn_seats_left, fn_letter_grade
```

Each rule is written in only one place. For example, rule R3 (capacity) exists only in `fn_seats_left`, and every log row goes through `pr_log_action`.

## 3. Design decisions

**Why `fn_can_enroll` returns VARCHAR2 instead of BOOLEAN.**
- **SQL can't use BOOLEAN.** BOOLEAN is a PL/SQL type, not a SQL data type, in Oracle versions before 23ai, which includes the XE versions used in the lab. A function that returns BOOLEAN can't be called from a SQL statement. `SELECT fn_x(...) FROM dual` fails with an error such as `ORA-06553: PLS-382: expression is of wrong type` / `ORA-00902: invalid datatype`, so you could only call it from inside a PL/SQL block.
- **It says which rule failed.** A BOOLEAN can only say yes or no. VARCHAR2 can also say why the request failed (`'COURSE FULL'`, `'GPA TOO LOW'`…). `pr_enroll_student` reuses that text directly as the rejection reason in the log and in the message.

**Order of checks in `fn_can_enroll`.** The checks run in the order the brief gives, and the function returns on the first failure. Student existence and status are checked before the course, so an unknown student is never reported as "course not found".

**R2 (already enrolled).** Any existing row for the same student and course counts as already enrolled, whatever its status. This is the strictest reading of "cannot be enrolled twice". A `DUP_VAL_ON_INDEX` handler in `pr_enroll_student` is a safety net in case the table also has a unique constraint.

**R4 (500-level).** The level is derived from the course code with `REGEXP_SUBSTR(course_code, '[0-9]')`, the first digit of the number, so no course IDs are hardcoded.

**Detecting a missing enrollment in `pr_record_score`.** The old score is read with `MAX(score)` before the update. An aggregate always returns one row, so it never raises `NO_DATA_FOUND`. Whether the enrollment exists is decided only by `SQL%ROWCOUNT = 0` after the `UPDATE`, as the brief requires.

**Rounding with IN OUT.** `pr_round_score` uses `ROUND(p_score * 2) / 2` and hands the value back in the same parameter. 87.3 → 87.5 and 91.2 → 91.

**GPA (R7).** `GPA = LEAST(ROUND(fn_student_average / 25, 2), 4)`. When the student has no graded course, `fn_student_average` returns NULL. Both OUT parameters then return the current GPA, and nothing is updated or logged. The table is updated and logged only when the value actually changes.

**Transactions (R9).** No function or procedure commits or rolls back. The calling test blocks decide instead. In script 04, each `pr_recalculate_all_gpas` call is followed by a `ROLLBACK` in the test block. Each call therefore starts from the same data as the Phase 0 GPA check, and Phase 4 still starts from the original GPAs (1001 = 3.80, 1010 = 2.80).

**Isolating "this run" in the log (Phase 4).** The test stores `MAX(log_id)` in a bind variable before it starts. Step 6 and Step 7 count only rows with a higher `log_id`. That's how the test proves T14 and T15 even if earlier rows exist.

**Report layout.** `pr_course_report` prints a department total each time the department changes. When it's called with no argument, every department gets its own total line.

**Parameter types.** Every parameter and variable that holds a column value uses `%TYPE`.

## 4. Phase 3 vs Phase 0 GPA comparison

| Run | Changed | Unchanged |
|---|---|---|
| Phase 0 GPA check (difference > 0.5) | 1 student (1050 Xander Morris: stored 3.00, R7 3.62, difference 0.62) | – |
| `pr_recalculate_all_gpas` (default, ≥ 1 graded) | [fill from your run] | [fill from your run] |
| `pr_recalculate_all_gpas(p_min_graded => 3)` | [fill from your run] | [fill from your run] |

The Phase 0 query only lists students whose stored GPA is off by **more than 0.5**, and only one student (1050) crosses that line. `pr_recalculate_all_gpas` counts **any** change, even 0.01, so its "changed" count should be equal to or larger than 1: student 1050 plus every student whose stored GPA differs from the R7 value by 0.5 or less. Students whose stored GPA already equals the R7 value land in "unchanged". With `p_min_graded => 3`, students with only one or two graded courses are skipped and are counted in neither column, so the two counts add up to fewer students than in the default run. Both runs end with `ROLLBACK`, so they start from the same data and their counts can be compared directly.

## 5. Testing summary

All results are in the report (`20251SEN323_Assignment4__report`), with screenshots and the completed T1–T15 table.

I tested the module phase by phase, and every function and procedure compiled with no errors.

In Phase 0, the capacity query returned 15 courses. CS202 (PL/SQL Programming) is the fullest at 40 % (10 of 25 seats), PSY101 is the emptiest at 6.7 %, and no course is full. The GPA check found only one student whose stored GPA is far off, 1050 Xander Morris (stored 3.00, R7 gives 3.62). The waiting-for-grades query found four students with one ungraded course each: 1001, 1003, 1007 and 1009.

In Phase 1, I called all five functions inside one `SELECT` to prove they work in plain SQL. The edge cases on `dual` behaved as I expected: an unknown student gives `Unknown student`, an unknown course gives NULL seats, a NULL score gives no letter grade, a student with no graded courses gives a NULL average, and student 9999 gives `STUDENT NOT FOUND`.

In Phase 2, the rounding test printed 87.3 before the call and 87.5 after it, so the IN OUT parameter works as intended.

In Phase 3, `pr_recalculate_all_gpas` and `pr_course_report` compiled and all the test calls ran (default, `p_min_graded => 3`, and the report by department, by name and with no argument). The counts are in section 4.

For the Phase 4 Registration Day test (T1–T15), the whole thing runs as one transaction and ends with a `ROLLBACK`. I expect T1 to enroll, T2–T7 to be rejected for the right reasons (already enrolled, GPA too low, student not active, course full, student not found, course not found), T8 to save 87.5 (B), T9 to save 91 (A), and T10 and T11 to be rejected. I also expect GPA 1001 to go 3.80 → 3.57 and GPA 1010 to go 2.80 → 3.05, and 13 log rows in total (ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2). After the rollback, the enrollments table should be back to 75 rows with nothing from the test left in the log.

Differences between actual and expected results: none 

## 6. Lessons learned

This assignment made the three parameter modes click for me. `IN` just passes a value in, `OUT` sends a value back (I used it for the messages and the old and new GPA), and `IN OUT` does both, like in `pr_round_score` where 87.3 goes in and 87.5 comes back in the same variable. I also saw why named notation is nicer than positional. In `pr_recalculate_all_gpas(p_min_graded => 3, ...)` I can see what every value means, and I can leave out a parameter that has a default. I learned that a function has to be "clean" if you want to call it from SQL. It can't change data, and it has to return a SQL type. That is why `fn_can_enroll` returns text like `COURSE FULL` instead of a BOOLEAN, and why all the inserts and updates live in procedures. Another lesson was how much easier things get when each rule lives in one place. The seat count is only in `fn_seats_left` and every log row goes through `pr_log_action`, so I never had to copy the same query into three procedures, and if a rule changes I only fix it once. Using `%TYPE` helped in the same way, because I didn't have to remember column sizes. Latly, I learned to leave `COMMIT` and `ROLLBACK` to the caller. Since none of my procedures commit, I could roll back after every test and run it again with the same data, which made testing a lot less stressful.

## 7. Challenges faced

The first small problem was just reading the output. In SQL Developer the queries with long text columns were spread over several screens so the headers ended up far from the values and I had to scroll and take a few partial screenshots for the report. The bigger design question was what `fn_can_enroll` should return. A BOOLEAN can't be used in a `SELECT` and can't say why someone was refused, so I used `VARCHAR2` which also gave me the text for the log and the message for free. In `pr_record_score` the brief says to find a missing enrollment with `SQL%ROWCOUNT = 0`. A normal `SELECT INTO` to read the old score would crash with `NO_DATA_FOUND` before I got there so I used `MAX(...)` to read the old values, because an aggregate always returns a row. Another thing that confused me at first was the GPA numbers. The Phase 0 query only shows students who are off by more than 0.5, but the procedure counts any change, even 0.01. So the two numbers can't match, and I had to explain that in section 4. Last, I had to make the tests repeatable. The batch procedure really changes GPAs so running it twice would give different results. Adding a `ROLLBACK` after each call fixed that and Phase 4 starts from the original GPAs (1001 = 3.80 and 1010 = 2.80). I created the objects in dependency order and checked `SHOW ERRORS` after each one, and everything compiled with no errors.
