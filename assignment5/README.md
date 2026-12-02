# Assignment 5: Registrar Module 2.0 – Packages

**Course:** INSY 8311 – Database Development with PL/SQL  
**Name:** Clauvine Chrissie Irakoze Kayitesi | **Student ID:** 20251SEN068  
**Branch:** 20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment5

## 1. Overview

I rebuilt the Registrar Module by organising its fixed values, reusable functions, registration operations and reports into four PL/SQL packages. The IT department needed this structure so that fixed values could be maintained in one place, internal routines could be hidden, and other programs could use a clear set of public procedures and functions. The new module also supports enrolling students using either a course ID or course code and provides a session summary showing the activities performed during the current database session.

## 2. How the project is organised

| File | Phase | What it contains |
|---|---|---|
| 01_setup_and_baseline.sql | 0 | Checks whether the registrar log table and sequence already exist and creates them if necessary. It also runs baseline queries for student tuition, Computer Science grade distributions, and existing standalone functions and procedures. |
| 02_reg_constants_pkg.sql | 1 | Creates `reg_constants_pkg`, which stores the fixed grade boundaries, score limits, GPA values, tuition rate, active status and log action names. |
| 03_reg_util_pkg.sql | 2 | Creates `reg_util_pkg`, containing reusable functions for letter grades, score rounding, student names, available seats and RWF currency formatting. It also demonstrates function overloading. |
| 04_registrar_pkg.sql | 3 | Creates `registrar_pkg`, which handles student enrollment, score recording, GPA recalculation, session counters and session summaries. |
| 05_report_pkg.sql | 4 | Creates `report_pkg`, which calculates tuition and prints student transcripts and course reports. |
| 06_integration_test.sql | 5 | Tests the packages together using enrollment requests, score operations, GPA recalculation, tuition calculations, session summaries and rollback. |
| 07_package_management.sql | 5 | Checks package objects and dependencies, recompiles the registrar package body, and checks for remaining references to the old standalone objects before their removal. |

**How to run it:**

I connected as the user `lecturer` on the `XEPDB1` database. I run the scripts using the schema that contains the `students`, `courses` and `enrollments` tables, together with the required sequences such as `ENROLLMENT_SEQ`. The scripts should be executed in this order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`
6. `06_integration_test.sql`
7. `07_package_management.sql`

The existing student, course and enrollment tables must be available before running the project. Phase 0 creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` only if they do not already exist.

The scripts should be run in the same schema and database session environment so that the created packages can access the required tables and objects. **`07_package_management.sql` should be run only after checking the dependencies and confirming that the package-based implementation works.** It drops the old standalone functions and procedures, so it should not be treated as a normal setup script to run repeatedly.

## 3. How the four packages depend on each other

The packages are organised so that shared values and functions are created before the packages that use them.

- `reg_constants_pkg` does not depend on the other packages. It stores the fixed values used throughout the module.
- `reg_util_pkg` uses `reg_constants_pkg` for values such as grade boundaries, score limits and the active status.
- `registrar_pkg` uses both `reg_constants_pkg` and `reg_util_pkg`. It needs the constants for its registration rules and the utility functions for operations such as checking available seats, finding student names, rounding scores and assigning grades.
- `report_pkg` uses `reg_constants_pkg` and `reg_util_pkg` for tuition calculations, student names, currency formatting, available seats and grade calculations.

The dependency structure is:

```text
reg_constants_pkg
        |
        v
   reg_util_pkg
        |
        +------------------+
        |                  |
        v                  v
 registrar_pkg         report_pkg
```

`registrar_pkg` and `report_pkg` also use `reg_constants_pkg` directly, as well as through `reg_util_pkg`.

The constants package must be created first because the other packages refer to its public constants. The utility package must come next because both `registrar_pkg` and `report_pkg` call its functions. The registrar and report packages can then be created after their dependencies exist.

The `USER_DEPENDENCIES` query in Phase 5 checks these relationships by showing the package in the `NAME` column and the package it references in the `REFERENCED_NAME` column.

## 4. Public and private elements

### 4.1 Public elements

**1. `reg_constants_pkg`**

The public elements are:

- `c_grade_a_min`
- `c_grade_b_min`
- `c_grade_c_min`
- `c_grade_d_min`
- `c_pass_mark`
- `c_score_min`
- `c_score_max`
- `c_score_step`
- `c_gpa_divisor`
- `c_gpa_max`
- `c_min_gpa_500`
- `c_tuition_per_credit`
- `c_status_active`
- `c_log_enroll`
- `c_log_enroll_rejected`
- `c_log_score`
- `c_log_score_rejected`
- `c_log_gpa_update`

These constants are public because the other packages need to use the same values when applying registration rules, calculating grades and tuition, validating scores and writing log records.

**2. `reg_util_pkg`**

The public elements are:

- `letter_grade(p_score)`
- `round_score(p_score)`
- `student_name(p_student_id)`
- `student_name(p_first_name, p_last_name)`
- `seats_left(p_course_id)`
- `seats_left(p_course_code)`
- `format_rwf(p_amount)`

These functions are public because other packages and SQL statements need to reuse them. The overloaded `student_name` and `seats_left` functions allow callers to use either IDs or text values, depending on the information they have.

**3. `registrar_pkg`**

The public elements are:

- `enroll_student(p_student_id, p_course_id, p_message)`
- `enroll_student(p_student_id, p_course_code, p_message)`
- `record_score(p_enrollment_id, p_score, p_message)`
- `recalculate_gpa(p_student_id, p_old_gpa, p_new_gpa)`
- `print_session_summary`
- `reset_session`

These procedures are public because other programs and users need to perform registration operations, save scores, update GPAs and view or reset the session counters. The two enrollment versions allow enrollment by either course ID or course code.

**4. `report_pkg`**

The public elements are:

- `tuition_for_student(p_student_id)`
- `tuition_for_credits(p_credits)`
- `student_transcript(p_student_id)`
- `course_report(p_department)`

These are public because other programs need to calculate tuition and generate student and course reports without accessing the internal implementation.

### 4.2 Private elements and why

| Private element | Package | Why it is private |
|---|---|---|
| `log_action` | `registrar_pkg` | It is an internal helper for inserting records into `REGISTRAR_LOG`. Other programs should use the public registration procedures instead of inserting log records directly through this helper. |
| `can_enroll` | `registrar_pkg` | It checks the enrollment rules and returns the first rejection reason. It is an internal validation routine used by the enrollment procedures, not a service that other programs need to call directly. |
| `g_enrolled` | `registrar_pkg` | It stores the number of successful enrollments in the current package session. |
| `g_enroll_rejected` | `registrar_pkg` | It stores the number of rejected enrollment requests in the current package session. |
| `g_scores_saved` | `registrar_pkg` | It stores the number of successfully saved scores in the current package session. |
| `g_scores_rejected` | `registrar_pkg` | It stores the number of rejected score operations in the current package session. |
| `g_gpa_updates` | `registrar_pkg` | It stores the number of GPA updates in the current package session. |
| `g_session_start` | `registrar_pkg` | It stores the package session's start timestamp for the session summary. |
| `g_semester` | `registrar_pkg` | It stores the semester selected during package initialization and is used internally when displaying successful enrollment messages. |

**report_pkg has no private package-level elements because:** A private package element is declared at the top of the package body, outside any routine, and stays alive for the whole session. That is what registrar_pkg's counters and log_action are.

These elements are private because they support the internal implementation of the packages. Keeping them out of the specifications prevents outside programs from depending on internal details that may change later.

## 5. README questions

### Question 1 (Phase 1)

`reg_constants_pkg` has no package body because it only declares constants. The constants are assigned values directly in the package specification, and there are no procedures or functions that require implementation in a body.

If the tuition rate changes next year, I would update `c_tuition_per_credit` in the specification of `reg_constants_pkg`. Because the specification is the public interface, dependent packages may need to be revalidated or recompiled. In particular, `reg_util_pkg`, `registrar_pkg` and `report_pkg` depend on the constants package, either directly or through their use of the utility package. I would check their statuses in `USER_OBJECTS` after the change.

### Question 2 (Phase 3)

**In the same session**, the registrar_pkg loaded for Fall 2024 line did not print again, the session start time stayed the same (10:41:17) and the counters kept their values.

**In a new session**, the line printed again, the counters were 0, and the start time was new (10:49:15). This tells us that the initialization section runs once per session the first time the package is used.

The package initialization section runs automatically the first time the package is referenced in a database session. In my `registrar_pkg`, the initialization section sets `g_session_start` using `SYSTIMESTAMP`, retrieves the maximum semester from the `courses` table into `g_semester`, and prints a message showing the semester.

It does not run every time I call a procedure in the package during the same session. The package variables keep their values between calls in that session. When I connect using a new database session and reference the package for the first time, the package is initialized again and the initialization section runs again.

### Question 3 (Phase 5)

The session counters are PL/SQL package variables stored in the current database session. A SQL `ROLLBACK` reverses uncommitted database changes, such as enrollment, score and log-table changes, but it does not reverse changes made to PL/SQL package variables.

After the rollback, the summary showed that only a reset_session sets the counter back to zero.

Therefore, after the `ROLLBACK`, the counters do not automatically return to zero. They retain their values until `reset_session` is called or the database session ends. Calling `print_session_summary` before `reset_session` should therefore display the existing counter values. Calling `reset_session` sets the five counters back to zero.

### Question 4 (Phase 5)

A package specification defines its public interface: the procedures, functions, constants and other declarations that outside programs are allowed to use. Other objects depend on this interface, so changing it can affect how those objects call the package and may require them to be recompiled.

A package body contains the implementation of the public elements and private routines. When only the body changes and the public specification remains the same, the interface used by dependent objects has not changed. This is why recompiling only the body normally does not force the objects that call the package to be recompiled.

## 6. Design decisions

- **Pass mark:** I set `c_pass_mark` to 60 because the lowest passing grade, D, begins at 60 under the grade boundaries in my implementation.
- **Score boundaries and rounding:** I set the minimum score to 0, maximum score to 100 and rounding step to 0.5. The score is checked against the allowed range before it is rounded.
- **NULL student status:** A student whose status is `NULL` is rejected because the enrollment procedure requires the status to be `Active`. A missing or unknown status should not be treated as permission to enroll.
- **NULL GPA:** For a course whose number starts with 5 (a 500-level course), a student with a `NULL` GPA is rejected because the minimum GPA requirement cannot be confirmed.
- **Enrollment counting:** The `seats_left` function counts only enrollments whose status is `Active`. However, the duplicate-enrollment check counts any existing enrollment for the same student and course, regardless of its status. This prevents a student from creating another enrollment for a course they already have an enrollment record for.
- **Current semester:** In the initialization section, I use `MAX(semester)` from the `courses` table as the semester value for the package session. This provides one semester value when the package is first loaded.
- **GPA recalculation:** The procedure calculates the average of the student's non-NULL scores and divides it by `c_gpa_divisor`, with the result rounded to two decimal places and capped at `c_gpa_max`. If there are no graded enrollments, the old GPA is retained. If the student does not exist, the initial `SELECT INTO` raises `NO_DATA_FOUND`; my procedure does not handle that exception internally.
- **Logging:** Successful and rejected enrollment and score operations are recorded using the appropriate constants from `reg_constants_pkg`. GPA changes are also logged.
- **Old standalone objects:** I check the package dependencies before dropping the old standalone functions and procedures. This helps confirm that the new packages no longer depend on those old objects and avoids removing objects while they are still needed.

## 7. Testing and results

I tested the project phase by phase.

- **Phase 0:** I checked whether `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` existed before creating them. I also ran the baseline tuition, grade-distribution and object-listing queries.
- **Phase 1:** I created `reg_constants_pkg` and tested its public constants using `DBMS_OUTPUT`.
- **Phase 2:** I created `reg_util_pkg` and tested its public functions in a `SELECT` statement. I tested both versions of `student_name` and `seats_left` to demonstrate overloading.
- **Phase 3:** I created `registrar_pkg` and tested enrollment by course ID and course code, score recording, GPA recalculation and the session summary.
- **Phase 4:** I created `report_pkg` and tested tuition calculations, student transcripts and course reports for Computer Science and all departments.
- **Phase 5:** I ran the integration test to check how the packages work together and used `ROLLBACK` to reverse the test data changes.

**Registration Day tests (P1–P15):**

All tests matched the expected results except small differences in wording:

- P1 to P11 matched the expected results (for example P8: 87.3 became 87.5 (B), and P7 gave 14 with both versions of seats_left).

- P12 gave Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1, and P13 gave all zeros after the reset.
- Small wording differences: P9's message states the range rule, while the table describes the outcome. P10 prints 2.8 and not 2.80, the same number.
- P14: calling registrar_pkg.can_enroll from outside gave PLS-00302, which proves it's private. I commented the call out afterwards.

At the end of the integration test, the script runs `ROLLBACK` and checks the enrollment and log counts again. This reverses the test's uncommitted database changes. It does not reset the PL/SQL package counters, because those counters are session variables rather than database table rows.

## 8. Lessons learned

Through this assignment, I understood how PL/SQL packages help organise a database application into reusable and manageable parts. I learned the difference between a package specification and a package body, and why the specification is important as the public interface.

I also learned how to use package constants to avoid repeating fixed values, how function and procedure overloading works, and how private routines can hide implementation details. Building `registrar_pkg` helped me understand how several registration rules can be handled in one place and how package variables can maintain session information between procedure calls.

Finally, I understood package dependencies better. A package must be created after the packages it depends on, and checking `USER_DEPENDENCIES` helps identify those relationships before changing or removing database objects.

## 9. Challenges faced

The error was ORA-06553 / PLS-221: using reg_constants_pkg.c_tuition_per_credit directly in a plain SELECT failed. A top-level SQL statement can't read a package constant, so I typed the number there (inside the packages, the constant works).

The error was ORA-00923: a duplicated AS rwf in the proof query (a copy-and-paste slip). I fixed it by deleting the extra line.

One important challenge was organising the packages in the correct creation order. Since the utility, registrar and report packages use constants or functions from other packages, creating them before their dependencies would cause compilation problems. I addressed this by following the dependency order: constants first, utilities second, and the registrar and report packages afterwards.

Another challenge was understanding function overloading. The two versions of `student_name` and `seats_left` have the same function names but different parameter types. I addressed this by using distinct parameter signatures and testing both versions.

I also had to distinguish between database transactions and PL/SQL package state. A `ROLLBACK` reverses uncommitted database changes, but it does not reset the session counters. The separate `reset_session` procedure is needed to set those counters back to zero.

A further design consideration was keeping the enrollment rules in one private function, `can_enroll`, rather than repeating the same checks in both public enrollment procedures. The course-code version finds the course ID and then calls the ID version, so the enrollment logic is maintained in one place.

## 10. Submission

Branch pushed: `20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment5`.

Folder: `Assignment5/`.