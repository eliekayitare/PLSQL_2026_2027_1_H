# Assignment 6 – Guarding the Registrar Data (Triggers)

Course: INSY 8311 – Database Development with PL/SQL
Student: NYIRIHIRWE Mike Oneal
ID: 20251SEN107

## 1. How to run

Run the scripts in order as the `lecturer` user in `XEPDB1`:
`01_setup_and_baseline.sql` → `02_trg_support_pkg.sql` → `03_validation_triggers.sql` →
`04_audit_cascade_triggers.sql` → `05_report_pkg_audit.sql` → `06_go_live_test.sql` → `07_trigger_management.sql`.

## 2. Phase 0 baseline (rows returned before any trigger existed)

| Query | Rows returned |
|---|---|
| Grade mismatches | [fill in] |
| Capacity check (courses over `max_students`) | [fill in; 0 is a valid answer] |
| Formatting check (e-mail / names) | [fill in] |

## 3. How the triggers work together

| Layer | Object | Rules |
|---|---|---|
| Shared logic | `trg_support_pkg` (error codes, `raise_error`, maintenance mode); `reg_util_pkg` (`letter_grade`, `round_score`) | all |
| BEFORE row (clean / validate) | `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect` | R1, R2, R3, R5, R6, R9, R11 |
| AFTER row (record / cascade) | `trg_enrollments_audit`, `trg_students_status_cascade` | R7, R8 |
| Statement level (whole-table rules) | `trg_enrollments_maintenance` (BEFORE), `trg_enrollments_capacity` (AFTER) | R10, R4 |

Row-level triggers fix or reject one row using `:NEW` / `:OLD`. Rules that must look at other rows of
the same table (R4) are statement-level, because a row-level trigger may not query its own table
(ORA-04091). All errors go through `trg_support_pkg.raise_error` with the package constants, so the
format is always `ORA-201xx: <standard text>: <detail>`. No trigger contains COMMIT or ROLLBACK.

### Firing order for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` – BEFORE STATEMENT (R10): rejects everything if maintenance mode is on.
2. `trg_enrollments_before_insert` – BEFORE ROW (R2, R3, R11): defaults, student active, GPA for 500-level.
3. `trg_enrollments_score` – BEFORE ROW (R5, R6): range check, rounding, derived grade. It is declared
   `FOLLOWS trg_enrollments_before_insert` so the order between the two BEFORE ROW triggers is fixed.
4. The row is inserted (foreign keys are checked).
5. `trg_enrollments_audit` – AFTER ROW (R7): writes the `'I'` audit row.
6. `trg_enrollments_capacity` – AFTER STATEMENT (R4): checks all courses; on failure the whole statement
   (including the audit rows) is undone.

A student status change from Active to anything else fires `trg_students_validate` (BEFORE ROW) and then
`trg_students_status_cascade` (AFTER ROW, WHEN clause). Its UPDATE on ENROLLMENTS fires steps 1, 5 and 6
above for the update (the capacity trigger fires because `status` is updated).

## 4. Design decisions

- `enrollment_audit` has **no foreign keys**, so audit rows survive when an enrollment is deleted, and
  `audit_report` takes the student and course ids from the audit row itself.
- The grade is always overwritten from the score (R5); changing `grade` without `score` is rejected (R6),
  including when `grade` is listed in the SET clause but the score value does not change.
- The 500-level test uses `REGEXP_LIKE(course_code, '^[A-Za-z]+5[0-9]{2}$')` rather than a hard-coded list
  of courses.
- The audit trigger logs every UPDATE, even `SET score = score`, because the trigger cannot know whether a
  value "really" changed; G1 therefore produces 71 audit rows (as G17 expects).
- The maintenance flag is a private package variable (session-specific): it can only change through
  `set_maintenance_mode`.
- [Add your own decisions here.]

## 5. README questions

**Q1 – Capacity check in a row-level trigger (Phase 3.3).**
I put the capacity query into a row-level BEFORE INSERT trigger (`trg_enr_capacity_row_try` in script 04)
and ran `INSERT ... SELECT`. Result: *[paste screenshot]* – `ORA-04091: table LECTURER.ENROLLMENTS is
mutating, trigger/function may not see it`. A row-level trigger fires while the statement is still
changing the table, so the table is in an inconsistent, half-modified state and Oracle forbids reading it.
A statement-level AFTER trigger fires once, when the statement has finished and the table is stable, so it
can run one GROUP BY / HAVING query over all rows and raise `c_err_course_full`; the error undoes the
whole statement.

**Q2 – ALTER TRIGGER is DDL.**
DDL statements issue an implicit COMMIT before and after they run. If `ALTER TRIGGER` were inside the
Go-Live script, all the test changes made so far would be committed permanently and the final ROLLBACK
could no longer restore the original data (G18 would fail, and the test would have changed the real
data). That is why the Go-Live test runs as one transaction without DDL, and trigger management is in a
separate script (07) that commits nothing important: it disables the trigger, does its test update and
rolls it back.

**Q3 – Redundant checks in `registrar_pkg`.**
[Answer based on your own Assignment 5 code.] The student-must-be-Active check (R3), the course-capacity
check (R4) and the GPA check for 500-level courses (R11) in the enrollment procedure now duplicate the
triggers. My position: [e.g. keep them as a cheap early check that gives a friendly message and avoids a
pointless insert/rollback, but make them call the same constants/messages, or remove them so each rule
lives in one place and cannot drift apart]. Explain the trade-off (duplicated logic and maintenance vs.
defence in depth and early, clearer feedback) and state your choice.

## 6. Lessons learned

[Write in your own words, e.g. mutating-table error, firing order, WHEN clause, why audit must not have FKs.]

## 7. Challenges faced

[Write in your own words, e.g. getting the 71/73 counts, ordering of BEFORE ROW triggers, bind variables
in the test script, differences between expected and actual results.]
