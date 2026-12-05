# Registrar Module: Triggers (Assignment 6)

**Author:** Nkurunziza Umberto Andy | **ID:** 29815 | **Branch:** 29815\_andy\_nkurunziza\_assignment6 | **Database:** Oracle XEPDB1, user LECTURER

## What this project is about

In Assignment 4 I built the Registrar Module out of procedures and functions, and in Assignment 5 I moved it into packages. The problem is that both only protect the data when people actually use them. Someone can still open SQL Developer and change a table directly. This time I put the rules into triggers, so the database enforces them on every INSERT, UPDATE and DELETE, no matter how the change is made. I added one new package, `trg_support_pkg`, for the shared trigger logic and reused `reg_util_pkg` and `report_pkg` from Assignment 5.

## What is in the project

| File | What it does |
| --- | --- |
| 01\_setup\_and\_baseline.sql | Creates `ENROLLMENT_AUDIT` and its sequence if they are missing, then runs the three baseline queries |
| 02\_trg\_support\_pkg.sql | The support package: error-code constants, `raise_error`, and maintenance mode |
| 03\_validation\_triggers.sql | The BEFORE row triggers that clean and check data |
| 04\_audit\_cascade\_triggers.sql | The audit, cascade, capacity and maintenance triggers |
| 05\_report\_pkg\_audit.sql | `report_pkg` with the new `audit_report` procedure added |
| 06\_go\_live\_test.sql | The Go-Live test, written in plain SQL and ending with ROLLBACK |
| 07\_trigger\_management.sql | The DBA script for listing, disabling and checking triggers |

Run the scripts in numerical order. There are eight triggers in total:

| Trigger | Table | Timing and level | Events | Rules |
| --- | --- | --- | --- | --- |
| trg\_students\_validate | STUDENTS | BEFORE, row | INSERT OR UPDATE | R1 |
| trg\_enrollments\_before\_insert | ENROLLMENTS | BEFORE, row | INSERT | R2, R3, R11 |
| trg\_enrollments\_score | ENROLLMENTS | BEFORE, row | INSERT OR UPDATE OF score, grade | R5, R6 |
| trg\_courses\_protect | COURSES | BEFORE, row | DELETE OR UPDATE OF max\_students | R9 |
| trg\_enrollments\_audit | ENROLLMENTS | AFTER, row | INSERT OR UPDATE OR DELETE | R7 |
| trg\_students\_status\_cascade | STUDENTS | AFTER, row, with WHEN | UPDATE OF status | R8 |
| trg\_enrollments\_capacity | ENROLLMENTS | AFTER, statement | INSERT OR UPDATE OF status | R4 |
| trg\_enrollments\_maintenance | ENROLLMENTS | BEFORE, statement | INSERT OR UPDATE OR DELETE | R10 |

## How the triggers work together

I split the work by timing and level. The BEFORE row triggers tidy up and check one row at a time using `:NEW`. The AFTER row triggers record what happened or pass changes on to other tables. The statement-level triggers handle the rules that need to see the whole table, or that don't depend on any single row. Every error goes through `trg_support_pkg.raise_error` with a constant from the package, so the messages all look the same and I never type an error number inside a trigger.

### What fires, and in what order, for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` fires first, once for the whole statement. If maintenance mode is on, everything stops here with -20108.
2. `trg_enrollments_before_insert` fires for each row. It fills in a missing date and status, then rejects a student who isn't Active (-20102) or a 500-level course when the GPA is below 3.0 (-20109).
3. `trg_enrollments_score` fires next for each row. It is declared `FOLLOWS trg_enrollments_before_insert`, so the order is guaranteed. It rounds the score and sets the grade from it.
4. `trg_enrollments_audit` fires after the row is in and writes the audit record. Because it comes after the checks, a rejected row never ends up in the audit table.
5. `trg_enrollments_capacity` fires last, once after all the rows are in. If any course now has more Active enrollments than `max_students`, it raises -20103 and the whole statement is undone.

There is a second chain when a student's status changes. If a student goes from Active to anything else, `trg_students_status_cascade` sets their Active enrollments to Dropped. Those updates fire the ENROLLMENTS triggers too (maintenance, audit and capacity). The score trigger stays quiet because only the status changed.

## Why I built it this way

**One place for errors.** `raise_error` builds each message from a private function that holds the standard text for every code, then adds the detail, such as the course code and how many seats are taken.

**Maintenance mode is private.** The flag is a variable inside the package body, starts as FALSE, and can only be changed by calling `set_maintenance_mode`. Nothing else can flip it by accident.

**Statement level where a rule looks at other rows.** The capacity rule has to count all the Active enrollments of a course, and a row-level trigger can't do that on the table it is changing (see question 1). The maintenance rule doesn't depend on any row's values, so checking it once per statement is enough and cheaper than checking every row.

**FOLLOWS for the order.** Two BEFORE row triggers fire on an INSERT, and Oracle doesn't promise an order unless you say so. I made the score trigger follow the other one so the default date and status are already there when the score is processed.

**A WHEN clause on the cascade.** The body only runs when a student changes from Active to something else, so normal edits to a student don't run it at all.

**Nothing commits inside a trigger.** The caller decides whether to save or undo. That is what lets the Go-Live test run in one transaction and finish with ROLLBACK.

## Testing

### Baseline

| Baseline query | Rows returned |
| --- | --- |
| Grade mismatches (R5) | 13 |
| Capacity check (R4) | 0 |
| Formatting check (R1) | 0 |

So before any trigger existed, 13 enrollments already had a grade that didn't match the score. That is the kind of problem rule R5 is meant to stop. No course was over capacity and no student had badly formatted names or an e-mail in the wrong case, so those two empty results are valid answers.

### Go-Live test

The test uses plain INSERT, UPDATE and DELETE statements, one inner block per test, and checks SQLCODE against the constants in `trg_support_pkg`. It runs as one transaction, calls `report_pkg.audit_report` near the end, and finishes with ROLLBACK. Every test that expects an error printed PASS with the right code, and the tests for cleaning, defaults, rounding and the cascade gave the values I expected.

| Test | What it checks | Result |
| --- | --- | --- |
| G1 | Re-saving every score fixes wrong grades | 66 rows updated, mismatches now 0 |
| G2 | Names and e-mail are cleaned, status defaults | Jane / Doe / jane.doe@email.com / Active |
| G3, G4 | Invalid e-mail and invalid status are rejected | -20101 |
| G5 | Date and status default on a new enrollment | Enrollment 141, today's date, Active |
| G6 | A 500-level course needs a GPA of 3.0 | -20109 (CS501, student has 2.7) |
| G7 | Suspending a student drops the enrollment | 1 enrollment set to Dropped |
| G8 | A student who isn't Active can't enroll | -20102 |
| G9 | Capacity can equal the current number of Active enrollments | Allowed |
| G10 | A full course rejects a new enrollment and the insert is undone | -20103 (4 of 3 seats), 0 rows left |
| G11 | Capacity can't go below the current number | -20107 |
| G12 | Score is rounded and the grade is derived | 87.5 / B |
| G13, G14 | Invalid score and direct grade change are rejected | -20104, -20105 |
| G15 | A course with enrollments can't be deleted | -20106 (CS101 has 9 enrollments) |
| G16 | Maintenance mode blocks changes | -20108 |
| G17 | Audit rows by action | I = 1, U = 68, D = 0 |
| G18 | State after ROLLBACK | 70 enrollments, 50 students, course 115 back to 35 seats, 0 audit rows |

### Where my results differ from the brief

Three results don't match the expected table, and they all have the same cause: my database has 70 enrollments, not 75.

- **G1** updated 66 rows instead of 71. The brief's numbers leave 4 enrollments without a score, and with 70 enrollments and the same 4 ungraded, 66 are graded.
- **G17** shows 68 updates instead of 73. That is the 66 from G1, plus 1 from the cascade in G7, plus 1 from G12. The brief's 73 is the same sum starting from 71.
- **G18** shows 70 enrollments instead of 75. The same count appeared at the end of my Assignment 4 test, so it is the size of my data and not a rollback problem. Everything else after the ROLLBACK matches: 50 students, 35 seats for course 115, and 0 audit rows.

The baseline in script 07 shows 13 grade mismatches again, even though G1 brought them to 0. That is because the Go-Live test ends with ROLLBACK, which undoes the score updates along with everything else.

## Question 1: the mutating-table problem

My first attempt put the capacity check inside a BEFORE row trigger on ENROLLMENTS. It counted the Active enrollments of the course with a SELECT on ENROLLMENTS, and I tested it with a multi-row INSERT ... SELECT. \[Insert the screenshot of the ORA-04091 error here.\]

ORA-04091 means the table is mutating. A row-level trigger fires while the statement is still changing the table, so Oracle won't let the trigger read it. The answer would depend on which rows had already been processed. A statement-level trigger fires after the whole INSERT or UPDATE has finished, when the table is stable. At that point one GROUP BY and HAVING query can check every course, and raising the error undoes the whole statement.

## Question 2: ALTER TRIGGER and DDL

ALTER TRIGGER is DDL, and Oracle commits the current transaction before and after any DDL statement. So running ALTER TRIGGER in the middle of a session would quietly commit every change I hadn't saved yet. The Go-Live test needs one long transaction that ends with ROLLBACK so the data goes back to how it was. If the trigger management were inside that script, the DDL would commit the test data and the final ROLLBACK would undo nothing. That is why trigger management has its own script, 07\_trigger\_management.sql, which runs after the test is finished and rolled back.

## Question 3: checks that are now redundant in registrar\_pkg

Now that triggers enforce R3 (only Active students), R4 (capacity) and R11 (GPA of 3.0 for 500-level courses), the matching checks in the private `can_enroll` function of `registrar_pkg` are redundant, because the database would reject a bad enrollment anyway.

I would keep them. The triggers are the safety net: they raise an error and undo the statement. The package check is the friendly front door: it returns a clear message like Rejected: COURSE FULL, logs an ENROLL\_REJECTED entry, and doesn't raise an error. If I removed it, a rejected enrollment would come back as an exception and the module would stop logging the rejection. The downside is that the same rule lives in two places. I reduce that risk because both read their numbers from the same constants and use the same helper functions.

## What I learned

- Triggers enforce a rule even when someone bypasses the procedures, which is the gap that packages alone couldn't close.
- Row level or statement level depends on the rule. Anything that has to look at other rows of the same table belongs in a statement-level trigger.
- When several triggers fire on the same event, the order matters, and FOLLOWS makes it explicit.
- One trigger can set off others. The cascade that drops a student's enrollments also fires the audit and capacity triggers, so one UPDATE can leave many audit rows.
- Expected numbers depend on the data. Checking my own counts with SQL showed me why three results differed from the brief.

## Challenges

- **The mutating-table error.** My first capacity check failed with ORA-04091. Moving it to an AFTER statement-level trigger fixed it.
- **Numbers that didn't match the brief.** G1, G17 and G18 were each off by 5 until I realised my database holds 70 enrollments, and that all three differences come from the same 5.
- **The baseline still showed 13 mismatches.** I expected 0 after G1, until I remembered that the ROLLBACK undoes the fix.
