# Assignment 5 - Registrar Module 2.0 (Packages)

**Course:** INSY 8311 - Database Development with PL/SQL
**Student:** ITURINDE Ange | **ID:** 20251SEN077
**Branch:** `20251SEN077_ange_iturinde_assignment5`

---

## 1. What this project is

In Assignment 4 I built the Registrar Module as a dozen separate functions and procedures. It worked, but the fixed values (25, 150,000, 'Active'...) were typed in several places and the helper routines could be called by anybody. For this assignment I rebuilt the same module as four packages: one for constants, one for shared functions, one for enrollment, scores and GPA, and one for reports and tuition. The business rules (R1 to R10) are the same as before. What changed is how the code is organised.

## 2. What is in the folder

| File | Phase | What it does |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Keeps or creates `REGISTRAR_LOG` and its sequence, then runs the 3 baseline queries |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg`: every fixed value of the module |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg`: shared functions, with overloading |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg`: enrollment, scores, GPA and session state |
| `05_report_pkg.sql` | 4 | `report_pkg`: tuition, transcript and course report |
| `06_integration_test.sql` | 5.1 | The P1 to P15 test, ending with a ROLLBACK |
| `07_package_management.sql` | 5.2 | Dependencies, recompile, and removal of the old Assignment 4 objects |
| `20251SEN077_ange_iturinde_assignment5.pdf` | - | The report with all the code and screenshots |

The scripts have to run in the order of their numbers. Each package uses the ones before it (the constants package first, then the util package, then the other two), so a package would not compile if the one it needs did not exist yet.

## 3. How the four packages depend on each other

```
reg_constants_pkg   (depends on nothing, it only holds constants)
      ^
      |  used by
reg_util_pkg   <-----------------+
      ^                          |
      |  used by                 |  used by
registrar_pkg              report_pkg
```

| Package | Uses | Used by |
|---|---|---|
| `reg_constants_pkg` | nothing | `reg_util_pkg`, `registrar_pkg`, `report_pkg` |
| `reg_util_pkg` | `reg_constants_pkg` | `registrar_pkg`, `report_pkg` |
| `registrar_pkg` | `reg_constants_pkg`, `reg_util_pkg` | the integration test |
| `report_pkg` | `reg_constants_pkg`, `reg_util_pkg` | the integration test |

`registrar_pkg` and `report_pkg` do not use each other. This matches what I saw in the `USER_DEPENDENCIES` query of script 07.

## 4. Public and private elements

### Public (in the specification)

| Package | Public elements |
|---|---|
| `reg_constants_pkg` | all the `c_` constants (grade bounds, pass mark, score range and step, GPA divisor and maximum, minimum GPA for 500-level courses, tuition per credit, status values, the five log actions) |
| `reg_util_pkg` | `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf` |
| `registrar_pkg` | `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` |
| `report_pkg` | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` |

### Private (only in a package body) and why

| Element | In | Why I made it private |
|---|---|---|
| `can_enroll` | `registrar_pkg` | It is only the eligibility check inside enrollment. The public way to enroll is `enroll_student`, which also logs the result. If `can_enroll` were public, someone could use it and skip the logging, or depend on it and make it hard to change later. Test P14 shows it really is hidden (PLS-00302). |
| `log_action` | `registrar_pkg` | Only the module should write to `REGISTRAR_LOG`. If anybody could call it, they could add rows that are not real events and the log (R8) could not be trusted. |
| the five session counters | `registrar_pkg` | They must only change when a public procedure really enrolls, rejects, saves or updates something. If they were public, anyone could set a wrong number. `print_session_summary` and `reset_session` are the controlled way to read and clear them. |
| the start time and the semester | `registrar_pkg` | They are set once, in the initialization section. Nobody else needs to change them. |

`reg_util_pkg` and `report_pkg` have no private elements, and that was on purpose. Every function in `reg_util_pkg` is meant to be used by the other packages or inside SQL, and everything in `report_pkg` is something the Finance Office would call. The cursors in the reports are declared inside the procedures, so they are local anyway.

## 5. Design decisions

- **One place for fixed values.** All the numbers and the names of the statuses and log actions are in `reg_constants_pkg`. Nothing from the rules table is typed in the other packages, so a change like the tuition rate is made once.
- **No duplicated logic in the overloads.** `seats_left` by course code only finds the ID and calls the ID version. `enroll_student` by course code does the same with the ID version of `enroll_student`. An unknown code gives a NULL ID, and `can_enroll` answers COURSE NOT FOUND for it, so even that case is logged like any other rejection.
- **Counters live next to the work.** Each public procedure updates its own counter at the moment it does the job, so the summary can never disagree with what was done.
- **No COMMIT or ROLLBACK in any package (R9).** The caller decides. That is why the test script can run everything and finish with a ROLLBACK.
- **Functions that can be used in SQL.** The public functions only read data, so I could call them inside a SELECT, for example the tuition comparison for students 1001 to 1010.
- **Same behaviour as Assignment 4.** I kept the logic of the old routines (GPA = average / 25, capped at 4.00, rounding to 0.5, the order of the eligibility checks) and only changed where the pieces live.

## 6. Answers to the README questions

### Question 1 (Phase 1)
*Why does `reg_constants_pkg` have no body, and what would have to be recompiled if the tuition rate changed next year?*

A package body is only needed when the package contains code, meaning functions or procedures. `reg_constants_pkg` only holds constants, and a constant is completely defined in the specification, so a body would have nothing in it. My Phase 1 screenshot shows only a PACKAGE and no PACKAGE BODY for it.

If the rate changed next year, I would change the one line in the specification and recompile it. The packages that use the constants would then become invalid and need recompiling: the bodies of `reg_util_pkg`, `registrar_pkg` and `report_pkg`. Only `report_pkg` actually uses the tuition rate, but all three depend on the specification, so I would recompile all of them to be safe. Nothing else in the module needs editing.

### Question 2 (Phase 3)
*When does the initialization section run, and what did I observe when I called the package a second time in the same session and then in a new session?*

The initialization section of `registrar_pkg` does not run when the package is compiled. It runs once per session, the first time something in the package is used. At that moment it recorded the start time, read the semester from `COURSES` and printed `registrar_pkg loaded for Fall 2024`. When I called the package again in the same session, the message did not appear again, because the package was already loaded in my session's memory and the section is not repeated. When I connected again in a new session, the message appeared again, since the new session loads its own copy of the package.

### Question 3 (Phase 5)
*After the ROLLBACK, why did the counters not go back to their earlier values?*

After the ROLLBACK I ran `print_session_summary` before `reset_session`. It still showed the same numbers as at P12 (1 enrolled, 5 rejected, 1 score saved, 1 score rejected, 1 GPA update). ROLLBACK only undoes changes made to the data in the database. The counters are package variables that live in the session's memory, and they are not part of any transaction. The enrollment and the GPA were undone, because they are rows in tables, but the counters still said they had happened. That is why `reset_session` exists: the counters must be cleared by calling it.

### Question 4 (Phase 5)
*Why does changing a package body not force the callers to be recompiled, while changing the specification can?*

The objects that call a package depend on its specification, which is its public interface (the names, parameters and types). They never see what is inside the body. So if I change only the body, the interface stays the same and the callers still work, which is why recompiling `registrar_pkg` with `ALTER PACKAGE ... COMPILE BODY` left the other packages VALID in script 07. If I change the specification, I may have changed something the callers rely on, so Oracle marks them invalid and they have to be recompiled.

## 7. How I tested

First I checked the data. The original `ENROLLMENTS` table has 75 rows, but my database had 70 because I had deleted 5 rows in an earlier assignment. I restored those 5 rows before running anything, because the expected values in the test table (14 seats, GPA 3.05, RWF 1,500,000) depend on the original data. Then I ran the scripts one by one in order with Run Script (F5) in SQL Developer. After each package I checked that the package and its body were VALID, and I read the output of every test. I took one screenshot for every output and compared each result with the expected column of the test table.

Results from my own run:

| Test | Result |
|---|---|
| P1 to P6 | all six enrollment results matched the expected ones |
| P7 | both `seats_left` calls returned 14 |
| P8, P9 | score 87.3 saved as 87.5 (B); score 105 rejected, and enrollment 5 stayed at 80 |
| P10, P11 | GPA of student 1010 went from 2.80 to 3.05; tuition RWF 2,100,000 and RWF 1,500,000 |
| P12, P13 | counters 1 / 5 / 1 / 1 / 1, then all 0 after `reset_session` |
| P14 | calling `registrar_pkg.can_enroll` from outside failed with PLS-00302 |
| P15 | after the ROLLBACK: 75 enrollments and no test rows left in `REGISTRAR_LOG` |

Every actual result matched the expected result, so nothing needed explaining. I also compared the Computer Science course report with the grade distribution query from Phase 0, and the tuition from `report_pkg` with the Phase 0 baseline. Both agreed.

## 8. Challenges

I did not get any compile or runtime errors while running the scripts. The hard part for me was understanding the ideas, not fixing errors:

- seeing the difference between the specification (what others can use) and the body (how it works), and deciding which routines had to stay hidden;
- understanding overloading, and why two versions of `enroll_student` with different second parameters can exist, but two with a single NUMBER could not;
- accepting that the session counters are not undone by a ROLLBACK, which at first looked strange to me;
- handling an unknown course code in the code version of `enroll_student` without copying the enrollment logic.

## 9. What I learned

Packages helped me organise the module the way a real project would be. I learned to keep all the fixed values in one place, to hide the routines that are only meant for internal use, and to reuse one version of a routine from another instead of copying it. I also learned that package variables keep their values for the whole session, outside the transaction, and that the initialization section runs once per session. Finally, I learned how to manage packages: checking their status and dependencies, recompiling a body, and dropping the old standalone objects safely at the end.
