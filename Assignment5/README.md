# Assignment 5 – Registrar Module 2.0 (Packages)

**Name:** [kibibi consolee]  **ID:** [20251SEN208]  **Branch:** [20251SEN208_consolee_kibibi_assignment5]
**Course:** INSY 8311 – Database Development with PL/SQL

## 1. What I built and how to run it
I rebuilt the Registrar Module from Assignment 4 as four packages. Everything is run as the `lecturer` user in XEPDB1 with `SET SERVEROUTPUT ON`, in this order:

| Script | Phase | Content |
|---|---|---|
| 01_setup_and_baseline.sql | 0 | creates REGISTRAR_LOG and its sequence only if missing, three baseline SQL queries |
| 02_reg_constants_pkg.sql | 1 | constants (specification only) |
| 03_reg_util_pkg.sql | 2 | shared functions, overloading, SELECT proof |
| 04_registrar_pkg.sql | 3 | enrollment, scores, GPA, session state |
| 05_report_pkg.sql | 4 | tuition, transcript, course report |
| 06_integration_test.sql | 5.1 | tests P1–P15 in one transaction, then ROLLBACK |
| 07_package_management.sql | 5.2 | DBA script: status, dependencies, recompile, drop old objects |

## 2. How the four packages depend on each other
- `reg_constants_pkg` depends on nothing. All three other packages use it.
- `reg_util_pkg` uses `reg_constants_pkg` and the tables STUDENTS, COURSES and ENROLLMENTS.
- `registrar_pkg` uses `reg_constants_pkg` and `reg_util_pkg` (it writes to ENROLLMENTS, STUDENTS and REGISTRAR_LOG).
- `report_pkg` uses `reg_constants_pkg` and `reg_util_pkg`.

So the compile order is constants → util → registrar and report. I confirmed this with the USER_DEPENDENCIES output of script 07.

## 3. Public and private elements, and why
**reg_constants_pkg:** everything is public (all `c_` constants), because the other packages must read them. It has no private part.

**reg_util_pkg:** all seven functions are public (letter_grade, round_score, student_name x2, seats_left x2, format_rwf), because other packages and plain SQL queries use them. It has no private elements.

**registrar_pkg**
- Public: enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session, exactly as the assignment lists.
- Private, with the reason for each:
  - `can_enroll`: it is an internal check used only by enroll_student. If it were public, someone could call it directly and treat "OK" as a real enrollment, which is wrong, because nothing is stored.
  - `log_action`: it writes to REGISTRAR_LOG. If it were public, anyone could add fake log rows and the audit trail (R8) could not be trusted.
  - `g_enrolled`, `g_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`: the session counters. They are private so that only the module's own procedures can change them. The outside world can only read them through print_session_summary and clear them through reset_session.
  - `g_start_time`: set once in the initialization section, only shown by the summary.
  - `g_semester`: read once from COURSES in the initialization section, only used in the enrollment message.

**report_pkg:** all four routines are public (tuition_for_credits, tuition_for_student, student_transcript, course_report). It has no private elements, because every routine is meant to be called by the Finance Office or from SQL.

No fixed value from the rules table is typed inside reg_util_pkg, registrar_pkg or report_pkg. They all use `reg_constants_pkg`. No package contains COMMIT or ROLLBACK (R9), and the public functions only read data, so they work inside SELECT.

## 4. Answers to the README questions

**Question 1: why does reg_constants_pkg have no body, and what must be recompiled if the tuition rate changes?**
A body only holds executable code, such as procedure and function logic, private elements and an initialization section. This package only declares constants, and a constant is fully defined in the specification (`c_tuition_per_credit CONSTANT NUMBER := 150000;`). There is nothing left to implement, so a body would be empty and useless. If the rate changes next year, I change that one line in the specification and recompile the specification. The objects that depend on it must then be recompiled too. The one that really uses the tuition constant is `report_pkg` (the body of tuition_for_credits). Oracle marks dependents of the changed specification as INVALID, and they are recompiled automatically the next time they are used, or I can recompile them myself with ALTER PACKAGE ... COMPILE. I only edit one place, which is the point of the constants package.

**Question 2: when does the initialization section run, and what did I observe?**
The initialization section (the BEGIN block at the end of the package body) runs once per session, the first time anything in the package is referenced in that session, for example the first call to enroll_student. When I called a registrar_pkg procedure for the first time, the message "registrar_pkg loaded for [semester]" was printed. When I called the package again in the same session, the message was not printed again and the counters kept their values, because the package was already loaded in my session's memory. When I connected in a new session and called it, the message appeared again, the start time was new, and all counters started at 0, because every session gets its own copy of the package state.

**Question 3: after the ROLLBACK, why did the counters not go back?**
ROLLBACK only undoes changes to the database (the INSERTs and UPDATEs on tables). The counters are package variables, which are kept in the session's memory, not in a table, so the transaction does not control them. After the ROLLBACK the tables were back to normal (75 enrollments, no test rows in REGISTRAR_LOG), but print_session_summary still showed Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1 and GPA updates 1. This shows that the summary describes what the session did and tried, not what is currently stored. Only reset_session sets the counters back to zero.

**Question 4: why does changing a package body not force the callers to be recompiled, while changing the specification can?**
Other objects are compiled against the specification, which is the public contract (names, parameters, types). They never depend on the code inside the body. If I change only the body, the contract stays the same, so the callers stay VALID and nothing else has to be recompiled, only the body itself. If I change the specification (a parameter, a new or removed routine, a changed constant), the contract changes, so the objects that use it may no longer be correct and Oracle marks them INVALID until they are recompiled. That is why I put only what other programs need in the specification and kept the rest private in the body, so that most changes stay inside the body.

## 5. Lessons I learned
- A package gives structure: one place for constants, one public interface, and hidden helpers. Changing a rate or grade boundary now needs one edit instead of many.
- Overloading is decided by the number and the data types of the parameters, so two versions with a single NUMBER parameter cannot exist together. The course-code version should call the ID version, so the logic exists only once.
- Package variables are session state. They survive a ROLLBACK and a second call, but not a new session, so a counter is not a replacement for a table or for the log.
- The package specification is the contract between the package and everyone who calls it, and that is why body changes are safe and specification changes are not.
- Public functions must not change data if they are to be used inside SELECT, and keeping COMMIT and ROLLBACK out of packages lets the caller decide, which also made my integration test with a single ROLLBACK possible.

## 6. Challenges I faced
- **Finding the 500-level courses without hardcoding.** The rule is about the course level, not a list of courses, so I took the digits from the course code (CS501 → 500) and compared them with a constant, `c_advanced_level`, which I added to the constants package.
- **Order of the checks in can_enroll.** The assignment wants the first failing rule in a fixed order, so every check returns immediately and the order in the code follows the order in the assignment.
- **Making the P12 summary exact.** Counters live for the whole session, so I call reset_session at the start of the test script to make sure the numbers only count the test calls.
- **Keeping the enrollment logic in one place.** The course-code version only looks up the course_id and then calls the ID version. It handles COURSE NOT FOUND by itself, since there is no ID to pass on.
- **Tracking what the old objects were used for before dropping them.** In script 07 I check USER_DEPENDENCIES first, and the drop loop skips any object that a package still depends on.