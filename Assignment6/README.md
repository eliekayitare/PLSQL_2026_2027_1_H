# Assignment 6 - Guarding the Registrar Data (Triggers)

**Course:** INSY 8311 - Database Development with PL/SQL
**Student:** ITURINDE Ange | **ID:** 20251SEN077
**Branch:** `20251SEN077_ange_iturinde_assignment6`

---

## 1. What this project is

In Assignment 5 the Registrar Module (the packages) checked the business rules, but only when somebody used the packages. A person writing a plain `INSERT` or `UPDATE` could still break the rules. In this assignment I moved the rules into the database itself with triggers, so they apply to every statement, whoever writes it. I built one support package, eight triggers, an audit table and an audit report, and I tested everything with a Go-Live test that ends with a ROLLBACK.

## 2. What is in the folder

| File | Phase | What it does |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Creates `ENROLLMENT_AUDIT` and its sequence, then runs the 3 baseline queries |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg`: error codes, `raise_error` and the maintenance-mode flag |
| `03_validation_triggers.sql` | 2 | 4 row-level BEFORE triggers |
| `04_audit_cascade_triggers.sql` | 3 | The audit, cascade, capacity and maintenance triggers, plus the mutating-table experiment |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` re-created with the new `audit_report` |
| `06_go_live_test.sql` | 5.1 | The Go-Live test G1 to G18 |
| `07_trigger_management.sql` | 5.2 | Listing, disabling and enabling a trigger, and status checks |
| `20251SEN077_ange_iturinde_assignment6.pdf` | - | The report with all the code, screenshots and the Go-Live table |

The scripts must be run in the order of their numbers, because the triggers use the support package and the audit table, and the report package reads the audit table.

## 3. How the triggers work together

| Trigger | Table | Timing and level | Events | What it does | Error it raises |
|---|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE, row | INSERT, UPDATE | Cleans names and e-mail, gives a default status, rejects a bad e-mail or status | -20101 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE, row | INSERT | Fills the date and status, rejects an inactive student or a GPA that is too low for a 500-level course | -20102, -20109 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE, row | INSERT, UPDATE OF score, grade | Rejects a bad score, rounds it and always derives the grade; refuses a grade change alone | -20104, -20105 |
| `trg_courses_protect` | COURSES | BEFORE, row | DELETE, UPDATE OF max_students | Protects a course that has enrollments and refuses a capacity below the Active enrollments | -20106, -20107 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER, row | INSERT, UPDATE, DELETE | Writes one row to `ENROLLMENT_AUDIT` per changed row | - |
| `trg_students_status_cascade` | STUDENTS | AFTER, row (WHEN) | UPDATE OF status | When a student stops being Active, sets the Active enrollments to Dropped | - |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER, statement | INSERT, UPDATE OF status | Cancels the statement if a course ends up over its capacity | -20103 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE, statement | INSERT, UPDATE, DELETE | Blocks the whole statement while maintenance mode is on | -20108 |

All the errors go through `trg_support_pkg.raise_error`, which builds the message in one standard format. The triggers also reuse the Assignment 5 packages: `round_score` and `letter_grade` from `reg_util_pkg`, and the status values, the minimum GPA and the score range from `reg_constants_pkg`.

The triggers also work as a chain. For example, when I suspend a student (test G7):
1. `trg_students_validate` checks the new row of `STUDENTS`.
2. `trg_students_status_cascade` runs after the row is updated, because the status went from Active to Suspended.
3. It updates the student's enrollments to Dropped, and that update fires the `ENROLLMENTS` triggers: the maintenance check, the audit row for each dropped enrollment, and the capacity check.

## 4. The order in which the triggers fire for an INSERT on ENROLLMENTS

For one `INSERT` the order is:

1. **`trg_enrollments_maintenance`** - BEFORE STATEMENT, once, before anything is touched.
2. **`trg_enrollments_before_insert`** - BEFORE ROW, for each row.
3. **`trg_enrollments_score`** - BEFORE ROW, for each row. I wrote `FOLLOWS trg_enrollments_before_insert`, so this order is guaranteed and not left to chance.
4. *The row is inserted.*
5. **`trg_enrollments_audit`** - AFTER ROW, for each row.
6. **`trg_enrollments_capacity`** - AFTER STATEMENT, once, after all the rows are in.

If any step raises an error, the statement is undone and the later steps do not run. For example, in G10 the audit row of step 5 is written, but the capacity trigger in step 6 raises -20103 and the whole statement, including that audit row, is rolled back.

## 5. Phase 0 baseline

I ran the three baseline queries before any trigger existed. They returned:

| Query | Rows returned |
|---|---|
| Grade mismatches | 13 |
| Capacity check | 0 (an empty result, which means no course is over its limit) |
| Formatting check | 0 |

I ran the same queries again at the end (script 07), after the Go-Live test had been rolled back, and I got the same numbers (13, 0 and 0). That is what I expected, because test G1 repairs the 13 grades and the ROLLBACK undoes it.

## 6. Design decisions

- **One place for the errors.** All the error numbers and the text of the messages are in `trg_support_pkg`. The triggers never type a number: they pass a constant to `raise_error`. If a message changes, I change it once.
- **Row-level or statement-level.** A rule about one row (a score, a status) is a row-level trigger. A rule about a group of rows (a course over its capacity) or about the whole statement (maintenance mode) is a statement-level trigger.
- **BEFORE or AFTER.** The validation triggers are BEFORE, because only a BEFORE trigger can change `:NEW` before the row is stored. The audit and cascade triggers are AFTER, so they only record or react to a row that has really passed all the checks.
- **The grade always comes from the score.** `trg_enrollments_score` recalculates the grade on every insert or score update. That is why `UPDATE enrollments SET score = score` (test G1) repaired all the old wrong grades.
- **No foreign key on the audit table.** An audit row must survive when its enrollment is deleted.
- **The maintenance flag is private.** It is a variable in the body of `trg_support_pkg`, so it can only be changed with `set_maintenance_mode`.
- **No COMMIT or ROLLBACK in any trigger.** The caller decides, and this lets the Go-Live test undo everything at the end.
- **`FOLLOWS`.** I used it so the two BEFORE ROW insert triggers always run in the same order.
- **The `WHEN` clause uses the text 'Active'.** A `WHEN` clause only accepts plain SQL expressions, so the package constant cannot be used there. I explained it in a comment.

## 7. Answers to the README questions

### Question 1 (Phase 3)
*Put the capacity check of R4 inside `trg_enrollments_before_insert` and test it with an `INSERT ... SELECT`. What is the error, what does it mean, and why does the statement-level trigger solve it?*

In script 04 I created a temporary row-level BEFORE INSERT trigger that counts the Active enrollments of the course in `ENROLLMENTS`, and I ran an `INSERT ... SELECT` that inserts two rows. Oracle answered with **ORA-04091: table ENROLLMENTS is mutating, trigger/function may not see it** (the screenshot is in the report, and the temporary trigger was dropped right after).

The error means that a row-level trigger is not allowed to read or change the table that the statement is modifying. While the statement is running, the table is in the middle of the change: some rows are already inserted and others are not, so a query on it would give an unreliable answer. Oracle blocks it.

A statement-level AFTER trigger solves it, because it runs only once, after the statement has finished and the table is in a consistent state. It is allowed to query `ENROLLMENTS`, so it can count the Active enrollments of every course in a single query. When I ran the same two-row `INSERT ... SELECT` with `trg_enrollments_capacity`, I got ORA-20103 (course full) and the whole statement was undone, so no row was left behind.

### Question 2 (Phase 5)
*`ALTER TRIGGER` is a DDL statement. What does that mean for uncommitted changes, and why is trigger management kept out of the Go-Live test?*

In Oracle, a DDL statement commits the current transaction automatically, before and after it runs. So if I run `ALTER TRIGGER` while I have uncommitted changes, all of them are saved at once and I can no longer roll them back.

The Go-Live test changes a lot of data and relies on one final ROLLBACK to put everything back, so it can be run again and give the same results. If it contained an `ALTER TRIGGER`, that statement would commit the test data and the ROLLBACK would undo nothing. That is why trigger management is a separate script (07). It also begins with a `ROLLBACK`, so nothing is pending, and it rolls back each test update before it enables the trigger again.

### Question 3 (Phase 5)
*Which checks in my Assignment 5 `registrar_pkg` have become redundant now that the triggers enforce R3, R4 and R11? Would I remove them or keep them?*

Three checks in `can_enroll` are now enforced by the triggers as well: STUDENT NOT ACTIVE (the student must be Active), COURSE FULL (the capacity) and GPA TOO LOW (the 500-level rule). The other checks, STUDENT NOT FOUND, COURSE NOT FOUND and ALREADY ENROLLED, are not done by my triggers (the foreign keys and the unique key handle them), so they are not redundant.

I would **keep** the three checks. The package check and the trigger do different jobs. `enroll_student` returns a friendly message such as `Rejected: COURSE FULL` and logs it as ENROLL_REJECTED, and it does this without raising an error. If I removed the check, the procedure would have to catch the trigger errors and translate them into messages. The triggers are the safety net for every other way of writing to the table. The price is that the same rule is written in two places, so if a rule changes I must change both (the shared constants help with that). I think the safety is worth more than the duplication.

## 8. How I tested

I ran the scripts one by one, in order, with Run Script (F5) in SQL Developer, and after each one I checked that every object was VALID and read the output. The Go-Live test (script 06) runs 18 scenarios in one transaction. Each one prints PASS or FAIL, and each test that expects an error compares SQLCODE with the matching constant. At the end the script rolls back, and I proved with SQL that the database was back to its original state.

| Tests | Result |
|---|---|
| G1 | 71 rows updated; the grade mismatches went from 13 to 0 |
| G2, G3, G4 | the messy student was stored clean; the bad e-mail and the bad status were rejected with -20101 |
| G5, G6 | the enrollment got today's date and status Active; the GPA rule gave -20109 |
| G7, G8 | suspending student 1049 dropped the enrollment; the next enrollment gave -20102 |
| G9, G10, G11 | capacity set to 3 was allowed; a fourth student gave -20103 and was undone; a capacity of 2 gave -20107 |
| G12, G13, G14 | score 87.3 became 87.5 (B); score 105 gave -20104; a grade change alone gave -20105 |
| G15, G16 | deleting a course in use gave -20106; maintenance mode gave -20108 |
| G17 | the audit table had I = 1, U = 73, D = 0 |
| G18 | after the ROLLBACK: 75 enrollments, 50 students, no audit rows, 35 seats in course 115, student 1049 Active |

All 18 results matched the expected results, so nothing needed explaining. In script 07 I disabled `trg_enrollments_audit` and an update wrote no audit row (0 rows); after I enabled it again, the same update wrote one row. At the end every trigger was ENABLED and VALID.

## 9. Challenges

The hardest parts for me were about understanding, not typing:

- understanding why a row-level trigger cannot read its own table, and why moving the capacity rule to a statement-level trigger fixes it;
- seeing the whole chain when one statement fires several triggers, as in the student cascade, and working out the order they fire in;
- remembering that `UPDATING('SCORE')` is true even when the new value equals the old one, which is what makes `SET score = score` work;
- writing the Go-Live test so that every test is independent, and so that maintenance mode is always switched off again, because a package variable is not undone by a ROLLBACK.

## 10. What I learned

Triggers move the rules from the application into the database, so nobody can skip them. I learned how to choose between row-level and statement-level, BEFORE and AFTER, and why that choice matters (for example for the mutating-table error). I learned how to use `:OLD`, `:NEW`, the `WHEN` clause and the `INSERTING` and `UPDATING` predicates, how to keep a history of changes with an audit table, and how to control the firing order with `FOLLOWS`. I also learned how to enable and disable triggers safely, and that DDL commits the transaction, so test code and management code must be kept apart.
