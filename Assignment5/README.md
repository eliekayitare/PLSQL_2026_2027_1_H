# Assignment 5 – Registrar Module 2.0 (Packages)

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Ange Monia Ikirezi (20251SEN323)

In Assignment 4 the Registrar Module was a loose set of standalone functions and procedures, with the same fixed values typed in several places. In this assignment I rebuilt it as four packages. Every rule value now lives in one place, the internal routines are hidden, and staff can enroll a student by course ID or by course code.

## How to run

Connected as `lecturer` on `XEPDB1`, I run the scripts in order with Run Script (F5):

1. `01_setup_and_baseline.sql` – creates the log table and calculates tuition and grade figures with plain SQL
2. `02_reg_constants_pkg.sql` – all the fixed values
3. `03_reg_util_pkg.sql` – the shared helper functions
4. `04_registrar_pkg.sql` – enrollment, scores, GPA and the session counters
5. `05_report_pkg.sql` – tuition, transcript and course report
6. `06_integration_test.sql` – the integration test, rolled back at the end
7. `07_package_management.sql` – checks the packages, recompiles one and removes the old standalone routines

Script 06 uses `VARIABLE` and `PROMPT`, so it has to be run with F5 and not as a single statement.

## How the packages fit together

```
reg_constants_pkg        (values only, no body)
        ▲
reg_util_pkg             (shared functions)
        ▲
 ┌──────┴──────┐
registrar_pkg   report_pkg
```

- **`reg_constants_pkg`** holds every fixed value: grade boundaries, score limits, the GPA formula, the tuition rate and the log action names.
- **`reg_util_pkg`** has the shared functions: letter grades, score rounding, student names, seats left and money formatting. Every function can be used inside a SELECT.
- **`registrar_pkg`** handles enrollment, scores and GPA. **`report_pkg`** handles tuition and the reports. Both use the two packages above, but they don't depend on each other.

All the references between packages are in the bodies, not the specifications. Recompiling one body therefore never breaks the others.

## What is public and what is hidden

The public parts of each package are only what staff need to call. Everything else stays inside the body:

- **`can_enroll` and `log_action` (in `registrar_pkg`).** If staff could call the eligibility check directly, they could skip the logging and the counters. If anyone could call the logging routine, they could write fake rows into REGISTRAR_LOG.
- **The session counters, start time and semester.** These are private variables. If they were public, anyone could set them to any value, and the session summary would be meaningless.
- **Small helpers:**
  - `reject_enrollment` holds the shared rejection handling, so it isn't written twice.
  - `course_level` turns CS501 into 500.
  - `active_credits` adds up a student's credits.
  - The result codes are only used inside the package.

## Question 1 – Why reg_constants_pkg has no body

A package body is only needed when there is something to implement, such as code, cursors or private items. This package only declares constants, and each constant gets its value right in the specification, so there's nothing for a body to do.

If the tuition rate changed next year, I would change `c_tuition_per_credit` in the specification and recompile it. That makes the bodies of the other three packages invalid, because they depend on it. Oracle recompiles them automatically the next time they're used, and none of their code has to change.

## Question 2 – When the initialization section runs

It runs once per session, the first time anything in `registrar_pkg` is used.

- **First call in a session:** it prints "registrar_pkg loaded for Fall 2024" and sets the start time.
- **Second call in the same session:** nothing is printed, the start time stays the same and the counters keep their values.
- **After reconnecting:** the message appears again, with a new start time and the counters back at zero. Each session gets its own copy of the package.

## Question 3 – The session summary after ROLLBACK

After the ROLLBACK, the summary still showed Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1. ROLLBACK only undoes changes to table data, and the counters aren't table data: they're package variables held in the session's memory. So the data went back to 75 enrollments, but the counters still recorded what was attempted. Only `reset_session` clears them.

## Question 4 – Changing the body versus the specification

Other programs only depend on a package's specification, meaning its names, parameters and types.

- **Changing only the body**, such as fixing logic inside `enroll_student`, doesn't change anything callers can see, so they all stay valid. That's why recompiling the `registrar_pkg` body in script 07 leaves everything valid.
- **Changing the specification**, such as adding a routine, changing a parameter or changing a constant, makes everything that depends on it invalid until it's recompiled.

That's the main benefit of packages: the specification is a stable contract, and the body can change freely behind it.

## Integration test

The test runs as one transaction and is rolled back at the end.

| Test | Call | Expected |
|---|---|---|
| P1 | enroll_student(1010, 103) | Enrolled: Jack Anderson in CS202 (Fall 2024) |
| P2 | enroll_student(1001, 'CS101') | Rejected: ALREADY ENROLLED |
| P3 | enroll_student(1016, 'CS501') | Rejected: GPA TOO LOW |
| P4 | enroll_student(1049, 104) | Rejected: STUDENT NOT ACTIVE |
| P5 | enroll_student(1020, 'ENG101') | Rejected: COURSE FULL |
| P6 | enroll_student(1030, 'XX999') | Rejected: COURSE NOT FOUND |
| P7 | seats_left(103) and seats_left('CS202') | Both 14 |
| P8 | record_score on the P1 enrollment, 87.3 | Score saved: 87.5 (B) |
| P9 | record_score(5, 105) | Rejected, score unchanged |
| P10 | recalculate_gpa(1010) | 2.80 → 3.05 |
| P11 | tuition_for_student(1001) and (1010) | RWF 2,100,000 and RWF 1,500,000 |
| P12 | print_session_summary | Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1 |
| P13 | reset_session, then print_session_summary | All counters 0 |
| P14 | Calling the private can_enroll | PLS-00302 compile error |
| P15 | After ROLLBACK | 75 enrollments, no test rows in the log |

P13 runs after the ROLLBACK, so that Question 3 can be checked first.

## What I learned

- Keeping every fixed value in one package means a rule changes in one place only.
- Overloading only works when the versions differ in the number, order or type of their parameters.
- Package variables last for the whole session, but they aren't part of a transaction.
- Hiding the internal routines forces every enrollment through the path that logs it and counts it.

## Challenges

- **Reusing the logic:** I made the course-code version of `enroll_student` call the ID version instead of copying its logic.
- **Finding the current semester without typing it:** I used the semester most courses are offered in.
- **Ordering the test:** I had to order the integration test so the ROLLBACK proof and the counter question both worked.
