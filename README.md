# Assignment 5 (Project): The AUCA Registrar Module \- Packages

Author: IRAKOZE PRINCE  
Student ID: 20252SEN131  
Course Code & Name: INSY 8311 \- Database Development with PL/SQL

---

## Project Overview

This project organizes registrar operations into four PL/SQL packages over the existing AUCA students, courses, and enrollments tables. It adds REGISTRAR\_LOG and REGISTRAR\_LOG\_SEQ for auditing, then provides shared constants, reusable functions, enrollment and score procedures, and reporting for:

* centralizing grading, rounding, GPA, tuition, status, and audit values;  
* checking names, grades, course capacity, and formatted currency;  
* enrolling students and recording scores and GPA changes; and  
* producing transcripts, course summaries, and audit reports.

The scripts are separated by dependency and execution order: setup first, then constants and utilities, then the registrar and report packages, followed by integration tests and package-management checks.

## Phase 0: Setup and SQL Baseline

### Script: 01\_setup\_and\_baseline.sql

Completed the setup and baseline script:

* Checks whether REGISTRAR\_LOG\_SEQ already exists before creating it.  
* Checks whether REGISTRAR\_LOG already exists before creating it.  
* Preserves the existing database objects when they are already present.  
* Creates a tuition baseline for students 1001 through 1010\.  
* Creates a Computer Science grade-distribution baseline.  
* Lists existing standalone functions and procedures that will later be replaced.

The live schema uses:

* Active for active student and enrollment statuses.  
* COURSES.DEPARTMENT for the department name.  
* 150000 RWF as the tuition rate per credit.

The Phase 0 script was validated against the auca\_database Oracle connection. The baseline queries executed successfully and produced the expected rows.

## Phase 1: reg\_constants\_pkg

### Script: 02\_reg\_constants\_pkg.sql

This package specification stores the fixed values used by the Registrar Module in one place: grade boundaries, score limits, rounding step, GPA formula values, advanced-course GPA requirement, tuition rate, active status, and log action names. It intentionally has no package body.

### Phase 1 questions and answers

* Question 1 — Why does reg\_constants\_pkg have no body? It declares only public constants. It has no subprogram implementations, private declarations, or initialization code that require a package body.  
* Question 2 — What must be recompiled if a constant changes? Recompile reg\_constants\_pkg and its dependent packages in dependency order: reg\_util\_pkg, then registrar\_pkg and report\_pkg. Oracle tracks dependencies on the package specification and can mark dependents invalid when that specification changes.

## Phase 2: reg\_util\_pkg

### Script: 03\_reg\_util\_pkg.sql

reg\_util\_pkg provides reusable read-only helper functions:

* letter\_grade(p\_score) converts a score into A, B, C, D, or F.  
* round\_score(p\_score) rounds a score to increments of 0.5.  
* student\_name(p\_student\_id) retrieves a student's full name.  
* student\_name(p\_first\_name, p\_last\_name) formats first and last names with INITCAP.  
* seats\_left(p\_course\_id) calculates available seats for a course ID.  
* seats\_left(p\_course\_code) calculates available seats for a course code.  
* format\_rwf(p\_amount) formats an amount as RWF currency.

The package also demonstrates Oracle procedure overloading. Name lookup and seat lookup have separate implementations for different parameter types or counts. Oracle overload resolution can fail for two methods that differ only by parameter name or have identical parameter types, so public signatures should remain distinguishable.

## Phase 3: registrar\_pkg

### Script: 04\_registrar\_pkg.sql

registrar\_pkg implements enrollment, score, GPA, audit, and session-state behavior.

### Public procedures

* enroll\_student(p\_student\_id, p\_course\_id, p\_message) enrolls a student using a course ID.  
* enroll\_student(p\_student\_id, p\_course\_code, p\_message) overloads enrollment using a course code.  
* record\_score(p\_enrollment\_id, p\_score, p\_message) validates and rounds a score.  
* recalculate\_gpa(p\_student\_id, p\_old\_gpa, p\_new\_gpa) recalculates and updates a student's GPA.  
* print\_session\_summary prints the session start time and operation counters.  
* reset\_session resets all session counters to zero.

### Enrollment rules

The private can\_enroll function rejects enrollment when:

* The student does not exist.  
* The student is not active.  
* The course does not exist.  
* The student is already enrolled in the course.  
* The course has no remaining seats.  
* A 500\-level course is selected by a student whose GPA is below 3.0.

Successful enrollments and rejected enrollment attempts are written to REGISTRAR\_LOG.

### Scores and GPA

* Scores must be between 0 and 100.  
* Valid scores are rounded to the nearest 0.5.  
* Valid score letters are calculated with reg\_util\_pkg.letter\_grade.  
* GPA is calculated as the average recorded score divided by 25, rounded to two decimals and capped at 4.00.  
* GPA updates and score outcomes are audited in REGISTRAR\_LOG.

### Private session state

The package body maintains session variables for:

* Start timestamp and semester.  
* Successful and rejected enrollments.  
* Saved and rejected scores.  
* GPA updates.

The package initialization sets the start timestamp and semester once per Oracle session. reset\_session clears the operation counters without changing g\_started\_at or g\_semester.

### Phase 3 questions and answers

* When does the package initialization section run? Once per database session, on the first reference to registrar\_pkg. It initializes g\_started\_at and g\_semester. Later calls in that session reuse the same package state; a new session gets a new initialization.  
* Why is can\_enroll private? It is an internal eligibility check used by enroll\_student. Keeping it out of the specification keeps callers on the supported enrollment API, where validation, audit logging, and session counters are handled together. log\_action is private because audit logging is an implementation detail of those public operations.  
* What does reset\_session reset? It sets the operation counters to zero, but leaves the package start time and semester unchanged. The P13 summary therefore has zero counters and the same session start time as P12.  
* Why does calling registrar\_pkg.can\_enroll externally fail? can\_enroll is declared only in the package body, not the package specification. Oracle consequently reports PLS-00302; P14 in the integration test is commented out during a normal run and can be uncommented alone to demonstrate the visibility error.

## Phase 4: report\_pkg

### Script: 05\_report\_pkg.sql

report\_pkg provides tuition and reporting services:

* tuition\_for\_credits(p\_credits) calculates tuition from credits and the centralized tuition constant.  
* tuition\_for\_student(p\_student\_id) sums active enrollment credits and calculates tuition.  
* student\_transcript(p\_student\_id) prints student details, all courses, scores and grades, GPA, total credits, and tuition.  
* course\_report(p\_department DEFAULT NULL) prints courses, available seats, and grade distribution counts. Supplying no department includes every course.

The course report counts A, B, C, D, F, and ungraded enrollments. The final SQL query in 05\_report\_pkg.sql samples tuition for students 1001 through 1010, including raw and RWF-formatted values.

## Phase 5: Integration test and package management

### Script: 06\_integration\_test.sql

This script exercises the public APIs in a registration-session workflow:

* Enrollment by course ID and course code.  
* Seat lookup, score recording, GPA recalculation, tuition reporting, and session summaries.  
* P13 resets the session counters after P12.  
* P14 is intentionally commented out because an external call to private can\_enroll must fail at compile time.  
* P15 rolls back the test's database changes.

### Script: 07\_package\_management.sql

This script checks package status and source line counts through USER\_OBJECTS and USER\_SOURCE, inspects dependencies through USER\_DEPENDENCIES, recompiles the registrar\_pkg body, checks that no objects depend on the old standalone routines, and drops those routines if they exist.

### Phase 5 questions and answers

* How is the integration test kept from leaving test data behind? The test operations run in one transaction and P15 issues ROLLBACK, undoing its table changes, including enrollments, GPA updates, audit rows, and setup updates. Oracle sequence values are not rolled back. Package variables are session state rather than transactional table data, so P13 explicitly resets the operation counters.  
* What does the dependency check establish? It reports the package dependencies on shared packages and verifies that no remaining object depends on the replaced standalone functions or procedures before cleanup.  
* Why recompile the registrar package body? It verifies that the body still compiles against the current package specifications and dependencies; the subsequent USER\_OBJECTS query checks its status.  
* Why is P14 not enabled in the normal test run? It is a deliberate compile-time visibility demonstration, not a valid call in the integration block. Uncomment it alone to show that a package-body-only function cannot be called by external code, then comment it again before running the full test.

## Module Organization

1. Setup layer \- 01\_setup\_and\_baseline.sql creates the audit table and sequence and provides baseline queries.  
2. Shared configuration layer \- 02\_reg\_constants\_pkg.sql centralizes rules and fixed values.  
3. Reusable logic layer \- 03\_reg\_util\_pkg.sql implements shared calculations and lookups.  
4. Transaction and session layer \- 04\_registrar\_pkg.sql handles enrollment, scores, GPA, audit logging, and session counters.  
5. Reporting layer \- 05\_report\_pkg.sql provides tuition calculations, transcripts, and course reports.  
6. Verification and maintenance layer \- 06\_integration\_test.sql tests the workflow, while 07\_package\_management.sql checks dependencies, compilation, and cleanup.

## Package Dependencies and Visibility

### Package dependency order

Create and compile the packages in this order:

1. 01\_setup\_and\_baseline.sql  
2. 02\_reg\_constants\_pkg.sql  
3. 03\_reg\_util\_pkg.sql  
4. 04\_registrar\_pkg.sql  
5. 05\_report\_pkg.sql

Run the integration and package-management scripts after the packages compile. The package dependency graph is:

* reg\_constants\_pkg has no package dependencies.  
* reg\_util\_pkg depends on reg\_constants\_pkg for grade boundaries, score-rounding increments, and the active-status value. It also reads students, courses, and enrollments.  
* registrar\_pkg depends on reg\_constants\_pkg for validation thresholds and audit action values, and on reg\_util\_pkg for names, grades, rounding, and available-seat checks. It also uses students, courses, enrollments, REGISTRAR\_LOG, and REGISTRAR\_LOG\_SEQ.  
* report\_pkg depends on reg\_constants\_pkg for tuition and active-status values, and on reg\_util\_pkg for names, grades, available seats, and currency formatting. It reads students, courses, and enrollments, and does not depend on registrar\_pkg.  
* registrar\_pkg and report\_pkg do not depend on each other; both depend on the shared constants and utility packages.

Recompile dependent packages after changing a package specification.

### Public and private elements

* reg\_constants\_pkg: Its grade, score, rounding, GPA, tuition, status, and audit-action constants are public in the specification. It has no private elements or package body because it needs no executable implementation.  
* reg\_util\_pkg: Its public functions are letter\_grade, round\_score, both student\_name overloads, both seats\_left overloads, and format\_rwf. Function-local variables and implementation details remain private.  
* registrar\_pkg: Its public procedures are both enroll\_student overloads, record\_score, recalculate\_gpa, print\_session\_summary, and reset\_session. The body-only can\_enroll and log\_action routines and the session variables are private. This keeps validation and audit behavior behind the supported public operations.  
* report\_pkg: Its public operations are tuition\_for\_credits, tuition\_for\_student, student\_transcript, and course\_report. Procedure-local variables and cursors remain private implementation details.

## Design Decisions

* Keep shared values in reg\_constants\_pkg. This avoids duplicating grading, rounding, GPA, tuition, status, and audit-action values across packages.  
* Keep can\_enroll and log\_action private. Enrollment eligibility and logging are internal steps of the public registrar operations, not separate entry points callers should depend on.  
* Reuse reg\_util\_pkg from the registrar and report packages. This keeps grade, rounding, name, seat, and formatting behavior consistent.  
* Use session state only for session summaries. registrar\_pkg counters track operations in the current Oracle session; reset\_session clears those counters without changing the session start time or semester.  
* Use rollback for integration data changes. The integration test exercises state-changing operations but rolls back table changes in P15.

## Lessons learned

* I learned that package specifications define the public contract; declarations that appear only in a package body are private. Keeping helpers such as can\_enroll and log\_action private makes the public interface smaller and keeps validation and auditing under package control.  
* I learned to compile packages in dependency order. A change to a package specification can invalidate dependent packages, which must then be recompiled in order.  
* I learned that Oracle package variables persist for the lifetime of a database session. Initialization runs once per session, while reset\_session resets only the counters, not the start time or semester.  
* I learned that overloads must be distinguishable by parameter count or data type; parameter names alone do not distinguish them. The seats\_left overloads use NUMBER and VARCHAR2, and the student\_name overloads use different parameter counts.

## Challenges faced

* I initially tested can\_enroll from outside registrar\_pkg; because it is private, Oracle raises PLS-00302 at compile time. P14 stays commented in the normal integration test and is used only to demonstrate the visibility error.  
* I encountered PLS-221 when a SQL query referenced reg\_constants\_pkg.c\_tuition\_per\_credit directly. The demonstration query in 03\_reg\_util\_pkg.sql uses the current rate (150000) as a SQL literal instead; that example must be updated if the configured rate changes.  
* I had to account for the difference between transaction data and package state: P15 rolls back table changes, P13 resets the package counters, and sequence values consumed during the test are not rolled back.

