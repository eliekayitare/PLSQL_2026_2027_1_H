# Assignment 6: Guarding the Registrar Data (Triggers)

**Name:** [kibibi consolee]  **ID:** [20251SEN208]  
**Course:** INSY 8311 Database Development with PL/SQL  **Database:** XEPDB1, user `lecturer`

## What I built

In Assignments 4 and 5 my rules lived inside the registrar procedures and packages. That only protects the
data when people use those procedures. In this project I moved the important rules into the database
itself with triggers, so a plain `INSERT`, `UPDATE` or `DELETE` typed in SQL Developer is checked too.

| Script | What it does |
|---|---|
| 01_setup_and_baseline.sql | Creates `ENROLLMENT_AUDIT` and its sequence, then runs the three baseline queries |
| 02_trg_support_pkg.sql | `trg_support_pkg`: error constants, `raise_error`, maintenance mode |
| 03_validation_triggers.sql | Four BEFORE row triggers (students, enrollment insert, score and grade, courses) |
| 04_audit_cascade_triggers.sql | Maintenance, audit, cascade and capacity triggers |
| 05_report_pkg_audit.sql | `report_pkg.audit_report` |
| 06_go_live_test.sql | The Go-Live test, plain SQL only, rolled back at the end |
| 07_trigger_management.sql | Trigger management script for the DBA |

## Baseline (Phase 0) before any trigger

| Query | Rows returned |
|---|---|
| Grade mismatches | 13 |
| Courses over capacity | 0 (an empty result, which is a valid answer) |
| Formatting problems in STUDENTS | 0 |

The 13 mismatches were all graded enrollments where the stored grade was one step too high or too low, for
example enrollment 2 with a score of 88 stored as A instead of B, and enrollment 16 with 78.5 stored as B
instead of C. The capacity and formatting queries were clean, so the triggers for those rules mainly protect
future data.

At the end of the project I ran the same three queries again in script 07 and got 13, 0 and 0 again. The
grade mismatches are still there because my Go-Live test is rolled back on purpose (the G1 update that fixes
them is undone by the `ROLLBACK`). The triggers protect every future change, they do not clean old rows by
themselves. Only a committed `UPDATE enrollments SET score = score WHERE score IS NOT NULL` would repair the
old grades.

## How the triggers work together

I tried to give every trigger one clear job. `trg_support_pkg` is the single place that knows the error
numbers and the maintenance flag, so no trigger contains a number like -20103. Each one calls
`trg_support_pkg.raise_error` with a constant. The grade logic is not repeated either, the triggers call
`reg_util_pkg.letter_grade` and `reg_util_pkg.round_score` from Assignment 5.

Rules that only need the row being changed are BEFORE row triggers (R1, R2, R3, R5, R6, R9, R11). The audit
is an AFTER row trigger, because it should record what was really stored after the other triggers changed
the values. The two rules that need a wider view are statement-level: the capacity rule (R4) needs to count
other rows of ENROLLMENTS, and the maintenance rule (R10) is one global switch.

### Order in which the triggers fire for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` (BEFORE, statement). Stops the whole statement if maintenance mode is on.
2. `trg_enrollments_before_insert` (BEFORE, row). Fills the date and status, checks that the student is
   Active, and checks the GPA for 500-level courses.
3. `trg_enrollments_score` (BEFORE, row). Checks the score range, rounds it to 0.5 and sets the grade.
4. `trg_enrollments_audit` (AFTER, row). Writes the audit row.
5. `trg_enrollments_capacity` (AFTER, statement). Counts Active enrollments per course once all rows are in.

Oracle does not guarantee an order between two triggers of the same timing unless you ask for it, so I
declared `trg_enrollments_score` with `FOLLOWS trg_enrollments_before_insert`. That way the defaults and
the student checks always run before the score logic.

For `UPDATE students SET status = ...` the order is `trg_students_validate` first, then
`trg_students_status_cascade` if the student leaves Active. The cascade updates the enrollments, and that
update fires the enrollment triggers again (maintenance, audit and capacity). I saw this in the Go-Live test:
the dropped enrollment of student 1049 appears in the audit report as an extra update line.

## Design decisions

- **The grade always comes from the rounded score.** A score is rounded first and the letter grade is
  derived from the rounded value, so score and grade can never disagree.
- **R6 uses the predicates.** I used `UPDATING('GRADE') AND NOT UPDATING('SCORE')`. This means even
  `SET grade = grade` is refused. It is strict, but it matches the rule text and the G14 test.
- **A NULL e-mail is not rejected.** I only validate an e-mail when it is filled in, so old students without
  an e-mail can still be updated.
- **The capacity trigger scans all courses.** It is simple and the tables are small. On a large system I
  would limit the check to the courses touched by the statement.
- **Maintenance mode is per session.** The flag is a private package variable, so it only exists in the
  session that switched it on. A real system-wide lock would need to be stored in a table.
- **No COMMIT or ROLLBACK inside any trigger.** All errors go through `raise_error`, and nothing is
  hardcoded that I could derive (the Go-Live test takes a snapshot of the original counts and compares with
  it after the rollback).

## README question 1: capacity check in a row-level trigger

To see the problem myself I first put the capacity count (`SELECT COUNT(*) FROM enrollments WHERE course_id
= :NEW.course_id AND status = 'Active'`) inside `trg_enrollments_before_insert` and tested it with an
`INSERT ... SELECT` that inserts several rows. The screenshot of that error is in the PDF report.

The error is **ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it**. A
row-level trigger fires while the statement is still in the middle of changing the table. Some rows are
already inserted and some are not, so a query on the same table would give an answer that depends on the row
order. Oracle refuses to allow that. A one-row `INSERT ... VALUES` often does not show the error, which is why
the `INSERT ... SELECT` test is needed.

The statement-level AFTER trigger fixes it because it runs once, after the whole statement has finished. The
table is stable at that point, so one `GROUP BY ... HAVING` query can count the Active enrollments of every
course. If a course is over its limit, `raise_error` stops the statement and Oracle undoes all of it. In G10
this is exactly what happened: ENG101 had 4 of 3 seats, the error -20103 was raised, and the new row was
gone afterwards.

## README question 2: ALTER TRIGGER and the transaction

`ALTER TRIGGER` is a DDL statement, and in Oracle every DDL statement performs an implicit COMMIT before and
after it. If I had put `ALTER TRIGGER ... DISABLE` in the middle of the Go-Live script, everything I had
inserted or updated until then would have been committed. The final `ROLLBACK` could not bring the data back,
and the G18 check (original counts restored, no audit rows) would have failed. For this reason trigger
management is in its own script, 07, which I ran after the test.

Even inside script 07 the order matters: `DISABLE` (commits, nothing is pending yet), then the `UPDATE`, the
check, the `ROLLBACK`, and only then `ENABLE`. In my run the audit count for enrollment 1 was 0 before and 0
after the update, so the disabled trigger wrote nothing, and after the rollback and the enable all eight
triggers were ENABLED and VALID.

## README question 3: which checks in registrar_pkg are now redundant?

Rules R3 (the student must be Active), R4 (the course must not be full) and R11 (GPA of at least 3.0 for
500-level courses) are now enforced by triggers. The same three checks in my Assignment 5 `registrar_pkg`
enrollment code are therefore duplicates of what the database does.

I would keep them. The triggers are the real protection because nobody can bypass them, but the checks in
the package fail earlier, before the insert is even tried, and they can give a friendlier message to the
person using the module. The price is that the same rule is written in two places, so if a rule changes (for
example the GPA limit) I have to change both. To limit that risk I would make the package checks use the same
constants and `trg_support_pkg.raise_error`, so the messages stay identical. If I wanted only one copy of each
rule, the package checks are the ones I would remove, never the triggers.

## Go-Live test results

I ran G1 to G18 in one transaction using only plain SQL, and every test printed PASS:

| Test | Result |
|---|---|
| G1 | 71 rows updated, grade mismatches 0 afterwards |
| G2 | Jane / Doe / jane.doe@email.com / Active |
| G3, G4 | -20101 for the bad e-mail and the status 'Expelled' |
| G5 | Enrollment 76 with today's date and status Active |
| G6 | -20109, CS501 needs GPA 3 and student 1016 has 2.7 |
| G7 | 1 enrollment set to Dropped |
| G8 | -20102, student 1049 is Suspended |
| G9 | max_students set to 3 and allowed |
| G10 | -20103, ENG101 has 4 of 3 seats, the insert was undone |
| G11 | -20107, new max 2 is below 3 Active enrollments |
| G12 | 87.3 stored as 87.5, grade B |
| G13, G14 | -20104 for score 105, -20105 for changing the grade directly |
| G15 | -20106, CS101 still has 10 enrollments |
| G16 | -20108, maintenance mode is ON |
| G17 | I = 1, U = 73, D = 0 |
| G18 | After the ROLLBACK: 75 enrollments, 50 students, course 115 back to 35 seats, 0 audit rows |

There was no difference between expected and actual results. One thing that looked strange at first is that
enrollment 59 appears twice in the audit report with identical lines. The first line is the G1 score update
and the second is the G7 cascade that changed its status to Dropped. The report prints score and grade, not
status, so both lines look the same. It also explains the 73 updates in G17: 71 from G1, 1 from the cascade
in G7 and 1 from G12.

## Lessons I learned

- The mutating-table error is not something to get around with tricks. Moving the rule to a statement-level
  trigger was the clean solution, and it made me think about which level each rule belongs to.
- A statement that fails is undone completely, but the rest of the transaction stays. This is why I could run
  many error tests in one transaction and still roll everything back at the end.
- Comparing `SQLCODE` with a package constant is much easier to read and maintain than comparing numbers.
- Triggers can fire other triggers. The cascade from STUDENTS to ENROLLMENTS also fired the audit and
  capacity triggers, so I had to think about the whole chain and not only about one trigger.
- The audit trail turned out to be a useful testing tool, because the audit report showed me exactly what
  each of my test statements had changed.

## Challenges I faced

- **Writing the maintenance flag.** The flag had to be private and only changeable through a procedure, so
  it lives in the package body. I also had to remember that it is per session, which is why G16 switches it
  on and off inside the same block.
- **Making the Go-Live test repeatable.** I did not want to type ids or expected counts that could change, so
  the test finds ids with SQL, takes a snapshot of the starting counts and compares with it after the
  `ROLLBACK`.
- **Understanding the audit report.** The duplicated line for enrollment 59 confused me until I realised that
  the cascade from G7 is audited as well.
- **A script bug in 07.** My first version of the baseline part failed with many "Unknown Command" errors.
  The reason was a `PROMPT` line ending in a dash, which SQL*Plus and SQL Developer treat as a line
  continuation, so the prompt swallowed the following `SELECT`. I changed the prompt texts and the script
  then ran cleanly.
- **Keeping Assignment 5 intact.** Script 05 re-creates `report_pkg`, so I had to copy my old procedures into
  it first, otherwise they would have been lost.

## How to run

Run the scripts in number order as the `lecturer` user in `XEPDB1`. Script 06 should be run before script 07,
and 07 in its own session, because `ALTER TRIGGER` commits.