# Assignment 6: Guarding the Registrar Data – Triggers

**Course:** INSY 8311 – Database Development with PL/SQL
**Student Name:** Kwihangana Enock
**Student ID:** 20252SEN187
**Branch Name:** `20252SEN187_enock_kwihangana_assignment6`

## 1. Files and run order

Run the scripts in this order as the `lecturer` user on XEPDB1. The Assignment 5 packages (`reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg`, `report_pkg`) must already be installed.

| Script | Phase | Content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `ENROLLMENT_AUDIT` + `ENROLLMENT_AUDIT_SEQ` (created only if missing), 3 baseline queries |
| `02_trg_support_pkg.sql` | 1 | `trg_support_pkg` (error codes, `raise_error`, maintenance mode) + test block |
| `03_validation_triggers.sql` | 2 | 4 BEFORE row triggers + quick test (rolled back) |
| `04_audit_cascade_triggers.sql` | 3 | README Q1 demo, audit / cascade / capacity / maintenance triggers + quick test (rolled back) |
| `05_report_pkg_audit.sql` | 4 | `report_pkg` re-created with `audit_report` |
| `06_go_live_test.sql` | 5 | Go-Live test G1–G18 with plain SQL, ends with `ROLLBACK` |
| `07_trigger_management.sql` | 5 | Trigger list, disable/enable test, status check, baselines again |
| `20252SEN187_enock_kwihangana_assignment6.pdf` | – | Report: code, screenshots, Go-Live test table |

## 2. The triggers

| Trigger | Table | Timing / level | Events | Rules |
|---|---|---|---|---|
| `trg_students_validate` | STUDENTS | BEFORE / row | INSERT OR UPDATE | R1 |
| `trg_students_status_cascade` | STUDENTS | AFTER / row, WHEN | UPDATE OF status | R8 |
| `trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |
| `trg_enrollments_before_insert` | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| `trg_enrollments_score` | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| `trg_enrollments_audit` | ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| `trg_enrollments_capacity` | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| `trg_courses_protect` | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |

Every error goes through `trg_support_pkg.raise_error` with a `c_err_` constant (-20101 to -20109).

## 3. How the triggers work together

<!-- TODO (your words): how the triggers and packages cooperate, e.g. what
     happens when a student is suspended (cascade -> ENROLLMENTS triggers). -->

## 4. Firing order for an INSERT on ENROLLMENTS

<!-- TODO (your words): the order in which the ENROLLMENTS triggers fire for
     one INSERT statement (statement-level BEFORE, then per row BEFORE /
     AFTER, then statement-level AFTER), and what each one does at that
     moment. -->

## 5. Design decisions

<!-- TODO (your words): e.g. why the capacity check is a statement-level AFTER
     trigger, why the maintenance trigger is statement-level, why 'Active'
     is written in the WHEN clause, why trg_enrollments_before_insert never
     queries ENROLLMENTS. -->

## 6. Baseline results

| Query | Rows at the start (Phase 0) | Rows at the end (`07`) |
|---|---|---|
| Grade mismatches | <!-- TODO --> | <!-- TODO --> |
| Capacity check | <!-- TODO --> | <!-- TODO --> |
| Formatting check | <!-- TODO --> | <!-- TODO --> |

<!-- TODO (your words): explain the numbers, including why the grade
     mismatches are still there after the Go-Live test was rolled back. -->

## 7. Go-Live test summary

<!-- TODO (your words): which tests passed, and any difference between your
     actual and expected results. The full table is in the PDF. -->

## 8. README questions

### Question 1 – The capacity check in a row-level trigger
<!-- TODO (your words): the error you got (screenshot in the PDF), what it
     means, and why the statement-level trigger solves it. -->

### Question 2 – ALTER TRIGGER is DDL
<!-- TODO (your words) -->

### Question 3 – Redundant checks in registrar_pkg
<!-- TODO (your words): which can_enroll checks now duplicate R3, R4, R11,
     and whether you would keep or remove them, and why. -->

## 9. Challenges

<!-- TODO (your words) -->

## 10. Lessons learned

<!-- TODO (your words) -->
