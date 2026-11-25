# Assignment 5 (Project): The AUCA Registrar Module - Packages
**Author:** Mugisha Adore Christian<br>
**Student ID:** 28859<br>
**Course Code & Name:** INSY 8311 - Database Development with PL/SQL

---

## Project Overview

This project organizes registrar operations into four PL/SQL packages over
the existing AUCA `students`, `courses`, and `enrollments` tables. It adds
`REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` for auditing, then provides shared
constants, reusable functions, enrollment and score procedures, and reporting
for:

* centralizing grading, rounding, GPA, tuition, status, and audit values;
* checking names, grades, course capacity, and formatted currency;
* enrolling students and recording scores and GPA changes; and
* producing transcripts, course summaries, and audit reports.

The scripts are separated by dependency and execution order: setup first,
then constants and utilities, then the registrar and report packages, followed
by integration tests and package-management checks.

## Phase 0: Setup and SQL Baseline

### Script: `01_setup_and_baseline.sql`

Completed the setup and baseline script:

- Checks whether `REGISTRAR_LOG_SEQ` already exists before creating it.
- Checks whether `REGISTRAR_LOG` already exists before creating it.
- Preserves the existing database objects when they are already present.
- Creates a tuition baseline for students 1001 through 1010.
- Creates a Computer Science grade-distribution baseline.
- Lists existing standalone functions and procedures that will later be replaced.

The live schema uses:

- `Active` for active student and enrollment statuses.
- `COURSES.DEPARTMENT` for the department name.
- `150000` RWF as the tuition rate per credit.

The Phase 0 script was validated against the `auca_database` Oracle connection.
The baseline queries executed successfully and produced the expected rows.

## Phase 1: `reg_constants_pkg`

### Script: `02_reg_constants_pkg.sql`

This package specification stores the fixed values used by the Registrar
Module in one place: grade boundaries, score limits, rounding step, GPA
formula values, advanced-course GPA requirement, tuition rate, active status,
and log action names. It intentionally has no package body.

### Phase 1 questions and answers

- **Question 1 — Why does `reg_constants_pkg` have no body?** It declares only public constants. It has no subprogram implementations, private declarations, or initialization code that require a package body.
- **Question 2 — What must be recompiled if a constant changes?** Recompile `reg_constants_pkg` and its dependent packages in dependency order: `reg_util_pkg`, then `registrar_pkg` and `report_pkg`. Oracle tracks dependencies on the package specification and can mark dependents invalid when that specification changes.

## Phase 2: `reg_util_pkg`

### Script: `03_reg_util_pkg.sql`

`reg_util_pkg` provides reusable read-only helper functions:

- `letter_grade(p_score)` converts a score into `A`, `B`, `C`, `D`, or `F`.
- `round_score(p_score)` rounds a score to increments of `0.5`.
- `student_name(p_student_id)` retrieves a student's full name.
- `student_name(p_first_name, p_last_name)` formats first and last names with `INITCAP`.
- `seats_left(p_course_id)` calculates available seats for a course ID.
- `seats_left(p_course_code)` calculates available seats for a course code.
- `format_rwf(p_amount)` formats an amount as RWF currency.

The package also demonstrates Oracle procedure overloading. Name lookup and seat lookup have separate implementations for different parameter types or counts. Oracle overload resolution can fail for two methods that differ only by parameter name or have identical parameter types, so public signatures should remain distinguishable.

## Phase 3: `registrar_pkg`

### Script: `04_registrar_pkg.sql`

`registrar_pkg` implements enrollment, score, GPA, audit, and session-state behavior.

### Public procedures

- `enroll_student(p_student_id, p_course_id, p_message)` enrolls a student using a course ID.
- `enroll_student(p_student_id, p_course_code, p_message)` overloads enrollment using a course code.
- `record_score(p_enrollment_id, p_score, p_message)` validates and rounds a score.
- `recalculate_gpa(p_student_id, p_old_gpa, p_new_gpa)` recalculates and updates a student's GPA.
- `print_session_summary` prints the session start time and operation counters.
- `reset_session` resets all session counters to zero.

### Enrollment rules

The private `can_enroll` function rejects enrollment when:

- The student does not exist.
- The student is not active.
- The course does not exist.
- The student is already enrolled in the course.
- The course has no remaining seats.
- A `500`-level course is selected by a student whose GPA is below `3.0`.

Successful enrollments and rejected enrollment attempts are written to `REGISTRAR_LOG`.

### Scores and GPA

- Scores must be between `0` and `100`.
- Valid scores are rounded to the nearest `0.5`.
- Valid score letters are calculated with `reg_util_pkg.letter_grade`.
- GPA is calculated as the average recorded score divided by `25`, rounded to two decimals and capped at `4.00`.
- GPA updates and score outcomes are audited in `REGISTRAR_LOG`.

### Private session state

The package body maintains session variables for:

- Start timestamp and semester.
- Successful and rejected enrollments.
- Saved and rejected scores.
- GPA updates.

The package initialization sets the start timestamp and semester once per Oracle session. `reset_session` clears the operation counters without changing `g_started_at` or `g_semester`.

### Phase 3 questions and answers

- **When does the package initialization section run?** Once per database session, on the first reference to `registrar_pkg`. It initializes `g_started_at` and `g_semester`. Later calls in that session reuse the same package state; a new session gets a new initialization.
- **Why is `can_enroll` private?** It is an internal eligibility check used by `enroll_student`. Keeping it out of the specification keeps callers on the supported enrollment API, where validation, audit logging, and session counters are handled together. `log_action` is private because audit logging is an implementation detail of those public operations.
- **What does `reset_session` reset?** It sets the operation counters to zero, but leaves the package start time and semester unchanged. The P13 summary therefore has zero counters and the same session start time as P12.
- **Why does calling `registrar_pkg.can_enroll` externally fail?** `can_enroll` is declared only in the package body, not the package specification. Oracle consequently reports `PLS-00302`; P14 in the integration test is commented out during a normal run and can be uncommented alone to demonstrate the visibility error.

## Phase 4: `report_pkg`

### Script: `05_report_pkg.sql`

`report_pkg` provides tuition and reporting services:

- `tuition_for_credits(p_credits)` calculates tuition from credits and the centralized tuition constant.
- `tuition_for_student(p_student_id)` sums active enrollment credits and calculates tuition.
- `student_transcript(p_student_id)` prints student details, all courses, scores and grades, GPA, total credits, and tuition.
- `course_report(p_department DEFAULT NULL)` prints courses, available seats, and grade distribution counts. Supplying no department includes every course.

The course report counts `A`, `B`, `C`, `D`, `F`, and ungraded enrollments. The final SQL query in `05_report_pkg.sql` samples tuition for students `1001` through `1010`, including raw and RWF-formatted values.

## Phase 5: Integration test and package management

### Script: `06_integration_test.sql`

This script exercises the public APIs in a registration-session workflow:

- Enrollment by course ID and course code.
- Seat lookup, score recording, GPA recalculation, tuition reporting, and session summaries.
- P13 resets the session counters after P12.
- P14 is intentionally commented out because an external call to private `can_enroll` must fail at compile time.
- P15 rolls back the test's database changes.

### Script: `07_package_management.sql`

This script checks package status and source line counts through
`USER_OBJECTS` and `USER_SOURCE`, inspects dependencies through
`USER_DEPENDENCIES`, recompiles the `registrar_pkg` body, checks that no
objects depend on the old standalone routines, and drops those routines if
they exist.

### Phase 5 questions and answers

- **How is the integration test kept from leaving test data behind?** The test operations run in one transaction and P15 issues `ROLLBACK`, undoing its table changes, including enrollments, GPA updates, audit rows, and setup updates. Oracle sequence values are not rolled back. Package variables are session state rather than transactional table data, so P13 explicitly resets the operation counters.
- **What does the dependency check establish?** It reports the package dependencies on shared packages and verifies that no remaining object depends on the replaced standalone functions or procedures before cleanup.
- **Why recompile the registrar package body?** It verifies that the body still compiles against the current package specifications and dependencies; the subsequent `USER_OBJECTS` query checks its status.
- **Why is P14 not enabled in the normal test run?** It is a deliberate compile-time visibility demonstration, not a valid call in the integration block. Uncomment it alone to show that a package-body-only function cannot be called by external code, then comment it again before running the full test.

## Module Organization

1. **Setup layer** - `01_setup_and_baseline.sql` creates the audit table and sequence and provides baseline queries.
2. **Shared configuration layer** - `02_reg_constants_pkg.sql` centralizes rules and fixed values.
3. **Reusable logic layer** - `03_reg_util_pkg.sql` implements shared calculations and lookups.
4. **Transaction and session layer** - `04_registrar_pkg.sql` handles enrollment, scores, GPA, audit logging, and session counters.
5. **Reporting layer** - `05_report_pkg.sql` provides tuition calculations, transcripts, and course reports.
6. **Verification and maintenance layer** - `06_integration_test.sql` tests the workflow, while `07_package_management.sql` checks dependencies, compilation, and cleanup.

## Package Dependencies and Visibility

### Package dependency order

Create and compile the packages in this order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`

Run the integration and package-management scripts after the packages compile.
The package dependency graph is:

- `reg_constants_pkg` has no package dependencies.
- `reg_util_pkg` depends on `reg_constants_pkg` for grade boundaries, score-rounding increments, and the active-status value. It also reads `students`, `courses`, and `enrollments`.
- `registrar_pkg` depends on `reg_constants_pkg` for validation thresholds and audit action values, and on `reg_util_pkg` for names, grades, rounding, and available-seat checks. It also uses `students`, `courses`, `enrollments`, `REGISTRAR_LOG`, and `REGISTRAR_LOG_SEQ`.
- `report_pkg` depends on `reg_constants_pkg` for tuition and active-status values, and on `reg_util_pkg` for names, grades, available seats, and currency formatting. It reads `students`, `courses`, and `enrollments`, and does not depend on `registrar_pkg`.
- `registrar_pkg` and `report_pkg` do not depend on each other; both depend on the shared constants and utility packages.

Recompile dependent packages after changing a package specification.

### Public and private elements

- **`reg_constants_pkg`:** Its grade, score, rounding, GPA, tuition, status, and audit-action constants are public in the specification. It has no private elements or package body because it needs no executable implementation.
- **`reg_util_pkg`:** Its public functions are `letter_grade`, `round_score`, both `student_name` overloads, both `seats_left` overloads, and `format_rwf`. Function-local variables and implementation details remain private.
- **`registrar_pkg`:** Its public procedures are both `enroll_student` overloads, `record_score`, `recalculate_gpa`, `print_session_summary`, and `reset_session`. The body-only `can_enroll` and `log_action` routines and the session variables are private. This keeps validation and audit behavior behind the supported public operations.
- **`report_pkg`:** Its public operations are `tuition_for_credits`, `tuition_for_student`, `student_transcript`, and `course_report`. Procedure-local variables and cursors remain private implementation details.

## Design Decisions

- **Keep shared values in `reg_constants_pkg`.** This avoids duplicating grading, rounding, GPA, tuition, status, and audit-action values across packages.
- **Keep `can_enroll` and `log_action` private.** Enrollment eligibility and logging are internal steps of the public registrar operations, not separate entry points callers should depend on.
- **Reuse `reg_util_pkg` from the registrar and report packages.** This keeps grade, rounding, name, seat, and formatting behavior consistent.
- **Use session state only for session summaries.** `registrar_pkg` counters track operations in the current Oracle session; `reset_session` clears those counters without changing the session start time or semester.
- **Use rollback for integration data changes.** The integration test exercises state-changing operations but rolls back table changes in P15.

## Lessons learned

- I learned that package specifications define the public contract; declarations that appear only in a package body are private. Keeping helpers such as `can_enroll` and `log_action` private makes the public interface smaller and keeps validation and auditing under package control.
- I learned to compile packages in dependency order. A change to a package specification can invalidate dependent packages, which must then be recompiled in order.
- I learned that Oracle package variables persist for the lifetime of a database session. Initialization runs once per session, while `reset_session` resets only the counters, not the start time or semester.
- I learned that overloads must be distinguishable by parameter count or data type; parameter names alone do not distinguish them. The `seats_left` overloads use `NUMBER` and `VARCHAR2`, and the `student_name` overloads use different parameter counts.

## Challenges faced

- I initially tested `can_enroll` from outside `registrar_pkg`; because it is private, Oracle raises `PLS-00302` at compile time. P14 stays commented in the normal integration test and is used only to demonstrate the visibility error.
- I encountered `PLS-221` when a SQL query referenced `reg_constants_pkg.c_tuition_per_credit` directly. The demonstration query in `03_reg_util_pkg.sql` uses the current rate (`150000`) as a SQL literal instead; that example must be updated if the configured rate changes.
- I had to account for the difference between transaction data and package state: P15 rolls back table changes, P13 resets the package counters, and sequence values consumed during the test are not rolled back.

