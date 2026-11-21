# Assignment 5 - Registrar Module

#attachment:Pasted text #1

## Phase 0: Setup and SQL Baseline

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

#attachment:Pasted text #2

## Phase 1: `reg_constants_pkg`

This package specification stores the fixed values used by the Registrar
Module in one place: grade boundaries, score limits, rounding step, GPA
formula values, advanced-course GPA requirement, tuition rate, active status,
and log action names. It intentionally has no package body.

### README Question 1 Answer:

- **Why this package has no body:** A package body is only required if the package contains private/public executable routines, cursors, or type definitions that need implementation code. `reg_constants_pkg` contains purely static compile-time constants (`CONSTANT NUMBER/VARCHAR2`), so no procedural body is necessary.
- **What needs to be recompiled if the tuition rate changes:** Only `reg_constants_pkg` and `report_pkg` (which directly references `c_tuition_per_credit` through `tuition_for_credits`) would need to be recompiled. Because PL/SQL constants are inlined during compilation depending on how they are referenced, any dependent packages utilizing the constant directly should be recompiled to pick up the updated value.

### README Question 2: Package Initialization Section

- **When it runs:** The initialization section of `registrar_pkg` runs automatically **once** the first time the package is referenced in a session (for example, when calling one of its procedures or reading a public item). It sets `g_started_at`, reads `g_semester` from `COURSES`, and prints `registrar_pkg loaded for [semester]`.
- **Second call in the same session:** Calling `registrar_pkg` a second time in the same session does **not** run the initialization section again, and it keeps the current session state (such as `g_started_at` and the session counters) in memory.
- **Call in a new session:** Opening a new database session and calling `registrar_pkg` runs the initialization section again for that new session, setting a fresh start time and resetting the session counters to their initial values (`0`).

## Phase 2: `reg_util_pkg`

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

## Phase 4: `report_pkg`

`report_pkg` provides tuition and reporting services:

- `tuition_for_credits(p_credits)` calculates tuition from credits and the centralized tuition constant.
- `tuition_for_student(p_student_id)` sums active enrollment credits and calculates tuition.
- `student_transcript(p_student_id)` prints student details, all courses, scores and grades, GPA, total credits, and tuition.
- `course_report(p_department DEFAULT NULL)` prints courses, available seats, and grade distribution counts. Supplying no department includes every course.

The course report counts `A`, `B`, `C`, `D`, `F`, and ungraded enrollments. The final SQL query in `05_report_pkg.sql` samples tuition for students `1001` through `1010`, including raw and RWF-formatted values.

## Package dependency order

Create and compile the packages in this order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`

The packages depend on the shared objects as follows:

- `reg_util_pkg` uses constants from `reg_constants_pkg`.
- `registrar_pkg` uses `reg_constants_pkg` and `reg_util_pkg`.
- `report_pkg` uses `reg_constants_pkg` and `reg_util_pkg`.
- `registrar_pkg` writes audit records through `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`.

