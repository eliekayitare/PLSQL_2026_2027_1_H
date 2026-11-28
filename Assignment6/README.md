# Assignment 6: The AUCA Registrar Module - Triggers and Audit
**Author:** Mugisha Adore Christian<br>
**Student ID:** 28859<br>
**Course Code & Name:** INSY 8311 - Database Development with PL/SQL

---

## Project Overview

This assignment adds database-level validation and auditing to the AUCA
registrar module. It uses the existing `students`, `courses`, and
`enrollments` tables, the shared `reg_constants_pkg` and `reg_util_pkg`
packages, and the existing `report_pkg`. The scripts add an enrollment audit
table and sequence, a trigger-support package, validation and audit triggers,
an audit report, a Go-Live test suite, and trigger-management checks.

The triggers enforce rules for every database caller, while the packages
centralize error handling, maintenance mode, shared values, and reporting.

## Phase 0: Setup and SQL Baseline

### Script: `01_setup_and_baseline.sql`

This script creates `ENROLLMENT_AUDIT` and `ENROLLMENT_AUDIT_SEQ` when they
are absent. The audit table stores the enrollment, student, and course IDs;
the action (`I`, `U`, or `D`); old and new status, score, and grade; and who
made the change and when.

The baseline queries report:

1. **Grade mismatches** between each non-`NULL` score and its stored grade.
2. **Capacity violations** where active enrollments exceed `max_students`.
3. **Student formatting issues** where email addresses are not lowercase or
   names are not in proper case.

These queries provide a view of existing data before the triggers are
installed.

The initial run returned 13 grade mismatches, 0 capacity violations, and
0 formatting violations. An empty baseline capacity result is therefore a
valid result, not a missing or failed query.

## Phase 1: Trigger Support Package

### Script: `02_trg_support_pkg.sql`

`trg_support_pkg` centralizes trigger error codes and maintenance-mode
handling.

### Public elements

- Error-code constants `c_err_invalid_student` through `c_err_gpa_too_low`
  use the application error range `-20101` to `-20109`.
- `raise_error(p_code, p_detail)` raises a consistently formatted application
  error.
- `set_maintenance_mode(p_on)` changes the maintenance flag for the current
  session.
- `is_maintenance_mode` lets triggers check that flag.

### Private implementation

The package body keeps `g_maintenance_mode` private and uses the private
`get_error_text` function to map each public error code to its message. This
keeps callers using the supported error and maintenance operations rather
than depending on internal state.

The verification block demonstrates two application errors and calls the
existing `reg_util_pkg.round_score` and `reg_util_pkg.letter_grade`
functions.

## Phase 2: Validation Triggers

### Script: `03_validation_triggers.sql`

The row-level `BEFORE` triggers normalize and validate values before rows are
saved:

- **`trg_students_validate`** trims and proper-cases student names,
  lowercases and validates email addresses, defaults a missing status to
  `Active`, and accepts only `Active`, `Inactive`, `Suspended`, or `Graduated`.
- **`trg_enrollments_before_insert`** defaults the enrollment date and status,
  requires the student to be active, and enforces the minimum GPA for
  500-level courses whose final three code characters start with `5`.
- **`trg_enrollments_score`** prevents changing a grade without changing its
  score, clears the grade when the score is `NULL`, checks the score range,
  rounds valid scores to the nearest `0.5`, and derives the grade with
  `reg_util_pkg`.
- **`trg_courses_protect`** prevents deleting a course with enrollments and
  prevents reducing course capacity below its active enrollment count.

Validation errors are raised through `trg_support_pkg.raise_error`, so
callers receive the same error codes and message format.

## Phase 3: Audit, Cascade, and Statement Triggers

### Script: `04_audit_cascade_triggers.sql`

- **`trg_enrollments_audit`** runs after each enrollment insert, update, or
  delete. It writes an audit row with the action and the old/new values.
- **`trg_students_status_cascade`** changes a student's status from `Active`
  to a non-active status and marks that student's active enrollments as
  `Dropped`. The enrollment changes are also recorded by the audit trigger.
- **`trg_enrollments_capacity`** runs after an enrollment insert or status
  update and checks that active enrollment counts do not exceed course
  capacity.
- **`trg_enrollments_maintenance`** runs before enrollment DML and rejects
  inserts, updates, or deletes while maintenance mode is on.

The capacity check is statement-level so it can query the completed
`ENROLLMENTS` changes rather than querying that table from a row-level trigger.

## Phase 4: Audit Reporting

### Script: `05_report_pkg_audit.sql`

This script replaces the `report_pkg` specification and body with the existing
tuition and reporting operations plus the new public procedure
`audit_report(p_since DEFAULT TRUNC(SYSTIMESTAMP))`.

`audit_report` finds enrollments with audit changes since the requested
timestamp, prints each enrollment and its changes, and summarizes insert,
update, and delete counts. The existing report operations continue to use
`reg_util_pkg` and `reg_constants_pkg`.

## Phase 5: Go-Live Test and Trigger Management

### Scripts: `06_go_live_test.sql` and `07_trigger_management.sql`

`06_go_live_test.sql` runs the G1–G17 data and trigger checks in one
transaction, prints `report_pkg.audit_report`, then runs G18's `ROLLBACK` and
queries the resulting row counts and course capacity. Compare those values
with the database state before the test; exact counts depend on the seed data.
The test covers student normalization and validation, enrollment defaults and
rules, capacity, score/grade handling, auditing, and maintenance mode.
G2 uses a student ID above the current maximum and selects a unique test email.
G5 chooses an active student/course pair that is not already enrolled and has
capacity available, then uses a new enrollment ID. G12 runs only if G5 inserted
successfully. G6 selects an active student below the GPA threshold and a
500-level course, then prints the selected IDs and GPA. G17 and the audit
report use the timestamp captured at the start of the test, excluding audit
entries from earlier runs.

The 500-level rule treats course codes whose final three characters start with
`5` (for example, `CS501`) as 500-level, using the pattern `LIKE '%5__'`.
If the database has no active student below the GPA threshold, G6 reports that
no eligible fixture exists; record that actual result rather than reporting a
successful trigger test.

`07_trigger_management.sql` is a separate DBA script. It lists triggers,
disables `trg_enrollments_audit` for a test update, rolls that update back,
re-enables the trigger, checks object status, and reruns the Phase 0
baselines. Run it after the Go-Live test: `ALTER TRIGGER` is DDL and commits
the current transaction implicitly.

### Enrollment Insert Trigger Order

1. `trg_enrollments_maintenance` checks maintenance mode before the statement.
2. `trg_enrollments_before_insert` supplies defaults and validates the
   student's status and 500-level course GPA for each row.
3. `trg_enrollments_score` validates and normalizes score and grade values.
4. `trg_enrollments_audit` records each inserted row.
5. `trg_enrollments_capacity` checks course capacity after the statement.

## Module Organization

1. **Baseline layer** - `01_setup_and_baseline.sql` creates the audit objects
   and checks existing data.
2. **Support layer** - `02_trg_support_pkg.sql` standardizes errors and
   session-level maintenance mode.
3. **Validation layer** - `03_validation_triggers.sql` enforces row rules
   before data is saved.
4. **Audit and cascade layer** - `04_audit_cascade_triggers.sql` records
   enrollment changes, cascades student status changes, and enforces capacity
   and maintenance rules.
5. **Reporting layer** - `05_report_pkg_audit.sql` adds audit history
   reporting to `report_pkg`.
6. **Test and DBA layer** - `06_go_live_test.sql` tests the rules and rolls
   back its changes; `07_trigger_management.sql` inspects trigger state and
   reruns the baselines.

## Package Dependencies and Execution Order

The existing AUCA schema tables and the Assignment 5 packages
`reg_constants_pkg`, `reg_util_pkg`, and `report_pkg` are prerequisites.
In particular, the verification block in `02_trg_support_pkg.sql` calls
`reg_util_pkg`.

Run the Assignment 6 scripts in this order:

1. `01_setup_and_baseline.sql`
2. `02_trg_support_pkg.sql`
3. `03_validation_triggers.sql`
4. `04_audit_cascade_triggers.sql`
5. `05_report_pkg_audit.sql`
6. `06_go_live_test.sql`
7. `07_trigger_management.sql`

The dependency relationships are:

- `reg_util_pkg` uses `reg_constants_pkg` for shared values.
- `trg_support_pkg` is self-contained; the separate verification block uses
  `reg_util_pkg`.
- The validation triggers use `trg_support_pkg`, `reg_constants_pkg`,
  `reg_util_pkg`, and the registrar tables.
- The audit and cascade triggers use `trg_support_pkg`,
  `reg_constants_pkg`, the registrar tables, `ENROLLMENT_AUDIT`, and
  `ENROLLMENT_AUDIT_SEQ`.
- The extended `report_pkg` uses `reg_constants_pkg`, `reg_util_pkg`, the
  registrar tables, and `ENROLLMENT_AUDIT`. It does not depend on
  `trg_support_pkg`.

## README Questions

### Why is the capacity check statement-level?

A row-level trigger that queries `ENROLLMENTS` while that table is being
modified can raise `ORA-04091`. An `INSERT ... SELECT` can affect many rows,
so a row-level trigger cannot reliably check the final totals. The
statement-level `trg_enrollments_capacity` runs after the statement and uses
`GROUP BY` and `HAVING` to check all courses. This avoids the mutating-table
error and handles multi-row inserts correctly.

### Why is trigger management separate from the Go-Live transaction?

`ALTER TRIGGER` is DDL, and Oracle may implicitly commit the current
transaction. The disable/enable test is therefore kept in
`07_trigger_management.sql`, outside the Go-Live rollback transaction.

### Why retain package-level enrollment checks?

The R3, R4, and R11 checks in `registrar_pkg` are partly redundant because
triggers enforce the same rules for direct SQL. I would keep the package checks
for application-level feedback and defense in depth. Package procedures can
then reject bad requests early, while triggers protect all other database
callers.

## Design Decisions

- **Use database triggers for data invariants.** Validation runs regardless
  of which application or script changes the tables.
- **Keep error construction in one package.** Trigger code passes a
  standardized error code and detail to `trg_support_pkg.raise_error`.
- **Separate row-level and statement-level work.** Row triggers inspect and
  normalize `:OLD` and `:NEW`; the capacity check runs after the statement so
  it can query the resulting enrollment counts.
- **Record old and new values.** The audit trigger stores before/after values
  for changes, making score, status, and grade history reviewable.
- **Keep maintenance state private.** Triggers can check the public
  maintenance functions without exposing the package's internal flag.

## Lessons Learned

- I learned that `BEFORE` row triggers are useful for normalizing and rejecting
  individual values before they are stored.
- I learned to choose trigger timing based on the work: row-level triggers
  need `:OLD` and `:NEW`, while statement-level checks can inspect the final
  state of a multi-row operation.
- I learned how to preserve audit history by recording old and new values and
  using a sequence for audit identifiers.
- I learned that package variables such as the maintenance flag are
  session-specific; enabling or disabling maintenance must happen in the same
  database session that performs the enrollment DML.
- I also learned of `INITCAP`, it's existence and use cases.

## Challenges

- **Coordinating trigger behavior:** A student status change updates
  enrollments, which in turn invokes enrollment audit and capacity triggers.
  The trigger timing and event conditions must avoid unintended secondary
  effects.
- **Keeping validation consistent:** The triggers reuse shared constants and
  utility functions so score, status, grade, and GPA rules do not diverge from
  the rest of the registrar module.
- **Testing maintenance mode:** Because the flag is package state for one
  session, the test must set the flag and attempt the enrollment DML in that
  same session, then turn the flag off.
