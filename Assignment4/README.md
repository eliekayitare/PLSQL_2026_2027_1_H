# Assignment 4 (Project): The AUCA Registrar Module - Procedures and Functions
**Author:** Mugisha Adore Christian  
**Student ID:** 28859  
**Course Code & Name:** INSY 8311 - Database Development with PL/SQL

---

## Project Overview

This project implements a PL/SQL registrar module for the AUCA database. It
adds reusable functions, state-changing procedures, batch GPA processing,
course reporting, and an audit trail around common registration-day
operations.

The module works with the existing `students`, `courses`, and `enrollments`
tables. It does not replace those tables; instead, it adds the
`REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ` sequence, then exposes a
controlled set of operations for:

* checking whether a student may enroll;
* creating an active enrollment;
* recording and rounding scores;
* deriving letter grades;
* recalculating and auditing GPAs;
* processing all students in a batch; and
* producing course and audit reports.

The scripts are intentionally separated by dependency and execution order.
The setup script must run before the functions, the functions before the core
procedures, and the core procedures before the batch and integration scripts.

---

## Phase 0: Setup and SQL Baseline

### Script: `01_setup_and_baseline.sql`

This script creates the audit infrastructure and captures the state of the
registrar data before the procedural module is used.

### Audit infrastructure

`REGISTRAR_LOG_SEQ` generates unique log identifiers. `REGISTRAR_LOG` stores:

* `LOG_ID` - the primary key generated from the sequence;
* `ACTION` - the operation being recorded;
* `STUDENT_ID` and `COURSE_ID` - the related records, where applicable;
* `DETAILS` - a human-readable description of the result;
* `LOGGED_BY` - the Oracle `USER` by default; and
* `LOGGED_AT` - the current `SYSDATE` by default.

A check constraint limits `ACTION` to `enroll`, `enroll_rejected`, `score`,
`score_rejected`, and `gpa_update`. This prevents unrelated or misspelled
action names from entering the audit trail.

### Baseline queries

1. **Capacity overview** uses a `LEFT JOIN` between `COURSES` and
   `ENROLLMENTS`. This is important because a course with no enrollments must
   still appear in the report. Conditional counting includes only enrollments
   whose status is `active`; the query also calculates seats remaining and the
   percentage fill rate.
2. **GPA consistency check** compares the stored GPA with
   `LEAST(ROUND(AVG(score) / 25, 2), 4)`. Only graded enrollments are included,
   and the `HAVING` clause identifies discrepancies greater than `0.5`.
3. **Waiting-for-grades report** uses a subquery and a correlated count to
   find students with ungraded enrollments. This reports the number of
   enrollments where `score IS NULL`.

These queries provide a reference point for checking the effect of later
procedures.

---

## Phase 1: Helper Functions

### Script: `02_functions.sql`

The functions centralize calculations and validation so that reports and
procedures use the same rules.

### Implemented functions

* **`FN_LETTER_GRADE(p_score)`** returns:
  * `a` for scores from 90 to 100;
  * `b` for scores from 80 to 89.99;
  * `c` for scores from 70 to 79.99;
  * `d` for scores from 60 to 69.99; and
  * `f` for lower scores.

  A `NULL` score returns `NULL` because an ungraded enrollment should not be
  presented as a failing grade.

* **`FN_STUDENT_NAME(p_student_id)`** returns the student's first and last
  name. When the ID does not exist, it returns `unknown student` rather than
  raising `NO_DATA_FOUND` to the calling report or procedure.

* **`FN_SEATS_LEFT(p_course_id)`** subtracts active enrollments from the
  course capacity. It returns `NULL` when the course does not exist.

* **`FN_STUDENT_AVERAGE(p_student_id)`** returns the student's average graded
  score rounded to two decimal places. Ungraded rows are excluded, so a
  student with no graded courses receives `NULL`.

* **`FN_CAN_ENROLL(p_student_id, p_course_id)`** validates enrollment in a
  deliberate order:
  1. the student must exist;
  2. the student must be active;
  3. the course must exist;
  4. the student must not already have an active enrollment;
  5. the course must have an available seat; and
  6. a 500-level course requires a GPA of at least `3.0`.

  It returns `ok` when all checks pass, or a specific reason such as
  `student not found`, `student not active`, `course not found`,
  `already enrolled`, `course full`, or `gpa too low`.

The final query in the script demonstrates these functions together with
enrollment data for students 1001 through 1005.

---

## Phase 2: Core Procedures

### Script: `03_procedures.sql`

These procedures perform changes to registrar data and ensure that important
actions are auditable.

### Implemented procedures

* **`PR_LOG_ACTION`** inserts one row into `REGISTRAR_LOG` using
  `REGISTRAR_LOG_SEQ.NEXTVAL`. Course ID and details are optional because not
  every action relates to a course.

* **`PR_ROUND_SCORE`** changes a non-`NULL` score to the nearest half point
  using `ROUND(score * 2) / 2`. `NULL` remains `NULL`.

* **`PR_ENROLL_STUDENT`** calls `FN_CAN_ENROLL`. For a successful check it
  inserts an active enrollment using `ENROLLMENT_SEQ`, logs `enroll`, and
  returns a readable success message. For a failed check it does not insert
  an enrollment; it logs `enroll_rejected` with the validation reason and
  returns a rejection message.

* **`PR_RECORD_SCORE`** rejects values below `0` or above `100`, logs
  `score_rejected`, and leaves the enrollment unchanged. Valid scores are
  rounded, converted to a letter grade, and saved. The procedure also handles
  an unknown enrollment ID by logging a rejection instead of reporting a
  successful update. Successful changes are logged as `score`.

* **`PR_RECALCULATE_GPA`** returns both the old and new GPA. It calculates the
  new value from the average graded score using
  `ROUND(LEAST(average / 25, 4.00), 2)`. A student with no graded score keeps
  the current GPA. The `students` row and a `gpa_update` audit row are changed
  only when the calculated value differs from the stored value.

The anonymous test block in this script demonstrates score rounding,
enrollment, and GPA recalculation, then uses `ROLLBACK` so those demonstration
changes are not retained.

---

## Phase 3: Batch Processing and Reports

### Script: `04_batch_and_reports.sql`

This script extends the individual procedures with reporting and batch
processing.

* **`PR_COURSE_REPORT(p_course_name)`** prints the matching course code,
  capacity, active enrollment count, graded enrollment count, and average
  score through `DBMS_OUTPUT`. A `LEFT JOIN` allows a course with no
  enrollments to be represented.
* **`PR_BATCH_RECALCULATE_GPAS`** uses an explicit cursor over all students.
  Each student is passed through `PR_RECALCULATE_GPA`, and the output
  parameter reports how many GPA values changed.
* The execution block prints the batch status and number of modified GPAs.
* The final SQL query displays `gpa_update` actions from the previous 24
  hours, including the user and timestamp.

Using the existing single-student procedure inside the batch procedure keeps
the GPA formula and audit behavior consistent instead of implementing a
second, potentially different formula.

---

## Phase 4: Integration Testing

### Script: `05_registration_day_test.sql`

This script exercises the complete module as one registration-day workflow.
It enables `DBMS_OUTPUT` and runs the following checks:

1. Temporarily suspends student `1049` and reduces course `115` capacity to
   create predictable validation scenarios.
2. Submits seven enrollment requests covering successful enrollment,
   duplicate enrollment, a high-level GPA restriction, an inactive student,
   a full course, an unknown student, and an unknown course.
3. Records valid, rounded, out-of-range, and unknown-enrollment scores.
4. Recalculates GPAs for students `1001` and `1010`.
5. Prints a course report for `computer science`.
6. Summarizes the audit rows created during this run by action.
7. Lists valid function and procedure objects from `USER_OBJECTS`.
8. Executes `ROLLBACK`, then verifies that the enrollment count and test
   audit rows return to their pre-test state.

The rollback is part of the test design. It allows destructive-looking
scenarios to be tested against the existing data without permanently changing
the registrar database.

---

## Module Organization

The module is organized into layers:

1. **Data and baseline layer** - `01_setup_and_baseline.sql` creates the
   audit table and sequence and provides reference queries.
2. **Reusable logic layer** - `02_functions.sql` contains calculations,
   lookups, and enrollment validation.
3. **Transaction layer** - `03_procedures.sql` performs enrollment, score,
   audit, and GPA updates.
4. **Batch/reporting layer** - `04_batch_and_reports.sql` reuses the
   transaction layer for all-student processing and human-readable reports.
5. **Verification layer** - `05_registration_day_test.sql` validates the
   complete workflow and transaction cleanup.

Run the scripts in numeric order. The module assumes that the base AUCA
tables and their sequences already exist, including `ENROLLMENT_SEQ`.

---

## Design Decisions

* **`FN_CAN_ENROLL` returns `VARCHAR2` instead of `BOOLEAN`.** The caller
  needs more than a yes/no answer: it needs to explain why an enrollment was
  rejected. Returning text makes results such as `course full` and
  `gpa too low` available directly to `PR_ENROLL_STUDENT` and to SQL
  reporting queries. Oracle PL/SQL `BOOLEAN` values also cannot be selected
  directly in ordinary SQL, while `VARCHAR2` can be displayed and filtered.

* **Functions and procedures have separate responsibilities.** Functions
  return calculations or validation results without being the primary
  transaction boundary. Procedures are used for operations that change
  enrollments, scores, students, or audit rows.

* **Validation is centralized.** `PR_ENROLL_STUDENT` delegates all enrollment
  rules to `FN_CAN_ENROLL`, preventing reports and procedures from
  duplicating the same checks in different orders.

* **Audit logging is centralized in `PR_LOG_ACTION`.** This guarantees that
  sequence usage and the audit row structure remain consistent for accepted
  and rejected actions.

* **The GPA is capped at `4.00`.** The score average is divided by `25` to
  map the 0-100 score scale to the 0-4 GPA scale, and `LEAST` prevents values
  above the academic maximum.

* **Only graded enrollments contribute to averages.** Filtering out
  `NULL` scores prevents incomplete coursework from lowering a student's
  current average.

* **Conditional counts and `LEFT JOIN`s are used in reports.** This preserves
  zero-enrollment courses while still counting only active or graded rows as
  appropriate.

* **The module returns messages through `OUT` parameters and
  `DBMS_OUTPUT`.** Procedures need to communicate accepted, rejected, and
  recalculated results to the caller without requiring a separate UI layer.

* **Integration tests use transaction rollback.** Test data is changed only
  long enough to exercise the rules. Rolling back also verifies that the
  procedures participate in the caller's transaction rather than committing
  unexpectedly.

---

## Lessons Learned

* **Parameter modes:**
  * `IN` parameters pass values into a procedure or function.
  * `OUT` parameters return values to the caller, such as messages or old and
    new GPAs.
  * `IN OUT` parameters can be received, modified, and returned, as
    demonstrated by `PR_ROUND_SCORE`.
* **Default parameter values** allow optional arguments, such as the default
  `NULL` values in `PR_LOG_ACTION`.
* **Parameter notation:** positional notation passes arguments by order, while
  named notation uses parameter names with `=>`.
* I became familiar with using `COMMIT` and `ROLLBACK` to control database
  changes and restore test data.
* **SQL integration:** functions can be called from SQL statements, allowing
  functions such as `FN_STUDENT_NAME`, `FN_LETTER_GRADE`, `FN_SEATS_LEFT`, and
  `FN_CAN_ENROLL` to be used inside reporting queries.
* **`USER_OBJECTS`:** I learned that this Oracle data dictionary view can be
  used to check whether functions and procedures were created and whether
  their compilation status is `VALID`.

---

## Challenges

* **Business rule ordering:** The most time-consuming part was applying all
  business rules in the correct order: verifying student and course
  existence, student status, duplicate enrollment, available seats, GPA
  requirements, score limits, GPA calculations, and audit logging.
* **Dependency management:** Executing scripts in the correct dependency
  order was crucial because procedures depended on functions, tables,
  sequences, and other procedures. If doing the assignment again, I would
  create smaller test cases for each individual rule before running the
  complete integration test.
* **Understanding the requirements:** I had difficulty understanding some
  questions and instructions, especially the test-result table and the
  conditions that needed to be set for each business rule.
