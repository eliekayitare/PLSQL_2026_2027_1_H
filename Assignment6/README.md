# Assignment 6 – Guarding the Registrar Data (Triggers)

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Ange Monia Ikirezi (20251SEN323)

In Assignment 5 the rules only held if staff went through my packages. Anyone typing plain SQL could still put bad data into the tables. In this assignment I moved the rules into the database itself, using one support package and eight triggers, so they apply no matter how the data is changed.

## How to run

The triggers reuse `reg_constants_pkg` and `reg_util_pkg` from Assignment 5, so those need to be in the schema first. Then, connected as `lecturer` on `XEPDB1`, I run the scripts in order with Run Script (F5):

1. `01_setup_and_baseline.sql` – creates the audit table and measures the data before any trigger exists
2. `02_trg_support_pkg.sql` – error codes, the error format and maintenance mode
3. `03_validation_triggers.sql` – the BEFORE row triggers
4. `04_audit_cascade_triggers.sql` – the mutating-table experiment, then the audit, cascade and statement-level triggers
5. `05_report_pkg_audit.sql` – adds `audit_report` to `report_pkg`
6. `06_go_live_test.sql` – the Go-Live test, rolled back at the end
7. `07_trigger_management.sql` – disables and re-enables a trigger, checks everything is valid, and runs the baseline again

## What the data looked like before

- **13 enrollments** had a stored grade that did not match the score (enrollments 2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69 and 73).
- **No course** was over capacity.
- **No student** had a badly formatted name or e-mail.

## The triggers

| Trigger | Table | When it fires | Rules |
|---|---|---|---|
| trg_students_validate | STUDENTS | before each row, insert or update | R1 |
| trg_students_status_cascade | STUDENTS | after each row, when the status leaves Active | R8 |
| trg_enrollments_maintenance | ENROLLMENTS | once before any insert, update or delete | R10 |
| trg_enrollments_before_insert | ENROLLMENTS | before each inserted row | R2, R3, R11 |
| trg_enrollments_score | ENROLLMENTS | before each row, when the score or grade is set | R5, R6 |
| trg_enrollments_audit | ENROLLMENTS | after each changed row | R7 |
| trg_enrollments_capacity | ENROLLMENTS | once after an insert or status update | R4 |
| trg_courses_protect | COURSES | before each deleted row or change to max_students | R9 |

A few choices hold the design together:

- **One way to raise errors.** Every trigger raises its errors through `trg_support_pkg.raise_error`, with a named constant for the code. All messages therefore look the same, and no trigger has an error number typed into it.
- **Rule values in one place.** Score limits, grade boundaries, 'Active' and the GPA rule all come from `reg_constants_pkg`. The only exception is `'Active'` in the WHEN clause of the cascade trigger, because a WHEN clause can't read package constants.
- **Same grade logic everywhere.** Grades are always calculated with `reg_util_pkg`, the same functions the Assignment 5 packages use.
- **No row trigger reads its own table.** That would cause a mutating-table error. The capacity rule needs to look at other enrollment rows, so it sits in a statement-level trigger instead.

When a row is inserted into ENROLLMENTS, the triggers run in this order:
1. The maintenance check runs first.
2. For each row, the two BEFORE row triggers run (defaults and eligibility, then score and grade).
3. The row is written and the constraints are checked.
4. The audit trigger writes its row.
5. After all rows are in, the capacity trigger checks every course at once. If any course is over capacity, the whole statement is undone.

## Question 1 – Why the capacity check failed in a row trigger

As a test, I put the capacity check inside `trg_enrollments_before_insert` and ran an `INSERT … SELECT`. Oracle stopped with:

```
ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
```

The table is "mutating" while a statement is still changing it, so only some of the rows have been written yet. A row trigger that counted enrollments at that moment would get an answer that depends on which rows happened to be processed first, so Oracle doesn't allow it.

A statement-level trigger fixes this. It runs once, after every row has been written, when the table is complete again. One query can then check all courses, even when a single statement inserts many rows.

## Question 2 – Why trigger management is a separate script

`ALTER TRIGGER` is DDL, and Oracle commits automatically before and after every DDL statement. If I disabled a trigger in the middle of the Go-Live test, every test change made up to that point would be committed for good, and the final ROLLBACK couldn't undo them. Keeping the DDL in its own script lets the Go-Live test stay one clean transaction.

## Question 3 – Checks in registrar_pkg that are now duplicated

The triggers now cover these checks in `registrar_pkg`:
- **In `can_enroll`:** student not active, course full and GPA too low.
- **In `record_score`:** the score range, the rounding and the grade calculation.

I would keep them anyway. The triggers are the safety net that nobody can get around. The package is the friendly front door: it returns a clear "Rejected: …" message, logs the rejection in REGISTRAR_LOG and counts it in the session summary. If the package left these checks to the triggers, a rejection would come back as a raw ORA-20xxx error that is neither logged nor counted.

Checking twice costs only a few extra queries, and both layers use the same constants and functions, so a rule still changes in one place.

## Go-Live test

The test uses plain SQL only, runs as one transaction and is rolled back at the end.

| Test | What it does | Expected |
|---|---|---|
| G1 | Re-saves every graded score | 71 rows updated, all 13 wrong grades fixed |
| G2 | Inserts ' jane ' / ' DOE' / 'Jane.Doe@Email.com' | Stored as Jane / Doe / jane.doe@email.com / Active |
| G3 | Inserts a student with e-mail 'jane.doe-at-email' | -20101 |
| G4 | Sets student 1001 to 'Expelled' | -20101 |
| G5 | Inserts 1010 into course 103 with no date or status | Today's date, Active |
| G6 | Inserts 1016 into CS501 | -20109 |
| G7 | Suspends student 1049 | 1 enrollment set to Dropped |
| G8 | Inserts 1049 into course 105 | -20102 |
| G9 | Sets course 115 to 3 seats | Allowed |
| G10 | Inserts 1020 into course 115 | -20103, insert undone |
| G11 | Sets course 115 to 2 seats | -20107 |
| G12 | Sets the G5 score to 87.3 | Stored as 87.5, grade B |
| G13 | Sets enrollment 5 to a score of 105 | -20104 |
| G14 | Sets enrollment 5 to grade 'A' directly | -20105 |
| G15 | Deletes course 101 | -20106 |
| G16 | Deletes enrollment 75 in maintenance mode | -20108 |
| G17 | Counts the audit rows | I = 1, U = 73, D = 0 |
| G18 | Checks the data after ROLLBACK | 75 enrollments, 50 students, 35 seats, no audit rows |

The 73 updates come from G1 (71), the G7 cascade (1) and G12 (1). Every rejected statement is undone together with its audit rows.

## What I learned

- Triggers protect the data whatever tool is used, while a package only helps when people choose to use it.
- A row trigger can't look at its own table, so rules about groups of rows belong in statement-level triggers.
- Keeping all error codes in one package made the triggers shorter and the messages consistent.
- DDL commits, so it should never sit inside a transaction you plan to roll back.

## Challenges

- **The mutating-table error.** It confused me at first, until I understood why the capacity rule had to move to a statement-level trigger.
- **Testing the default values (R2).** The column defaults filled in the date and status before my trigger ever ran, so I had to insert explicit NULLs to prove the trigger works.
- **Following the cascade.** Suspending one student updates ENROLLMENTS, and that update fires the audit and capacity triggers in turn.
