# Registrar Module 2.0 - Packages

**Student:** Christian KARURANGA
**Student ID:** 27839
**Branch:** `27839_christian_karuranga_assignment5`
**Database:** XEPDB1

---

## 1. How to run

Run the scripts in the order of their numbers, as the lecturer user, on a fresh
lab database:

```
@01_setup_and_baseline.sql
@02_reg_constants_pkg.sql
@03_reg_util_pkg.sql
@04_registrar_pkg.sql
@05_report_pkg.sql
@06_integration_test.sql
@07_package_management.sql
```

`SET SERVEROUTPUT ON` is already inside every script.

### Schema the code expects

| Table | Columns used |
|---|---|
| `STUDENTS` | `student_id, first_name, last_name, status, gpa` |
| `COURSES` | `course_id, course_code, course_name, credits, max_students, semester, department` |
| `ENROLLMENTS` | `enrollment_id, student_id, course_id, enrollment_date, score, grade, status` |
| `REGISTRAR_LOG` | `log_id, action, student_id, course_id, details, logged_by, logged_at` |

Sequences used: `REGISTRAR_LOG_SEQ`, `ENROLLMENTS_SEQ` (script 01 creates either
one only if it is missing).

---

## 2. How the four packages depend on each other

```
                 reg_constants_pkg          (specification only - no body)
                   |            |
                   |            |
            reg_util_pkg        |
             |        |         |
             |        +---------+-------------+
             |                  |             |
      registrar_pkg        report_pkg         |
      (writes data)        (reads only) ------+
```

* `reg_constants_pkg` depends on nothing. It is the bottom of the stack.
* `reg_util_pkg` depends on `reg_constants_pkg` only (grade boundaries, the
  rounding step, `'Active'`, the currency).
* `registrar_pkg` depends on `reg_constants_pkg` (statuses, GPA rules, log
  action names) and on `reg_util_pkg` (`student_name`, `round_score`,
  `letter_grade`, `seats_left`).
* `report_pkg` depends on `reg_constants_pkg` (tuition rate, `'Active'`) and on
  `reg_util_pkg` (`letter_grade`, `seats_left`, `format_rwf`,
  `student_name`).
* Nothing depends on `registrar_pkg` or `report_pkg`: they are the top of the
  stack, the two packages the outside world calls. `report_pkg` does **not**
  call `registrar_pkg`, so reporting can never change data.

Script `07_package_management.sql` prints this same picture straight out of
`USER_DEPENDENCIES`.

---

## 3. Public and private elements, and why

### `reg_constants_pkg` - everything public, nothing private

Every element is a `CONSTANT`. The whole purpose of the package is to be read
by the other three, so there is nothing to hide and no code to hide it in.

### `reg_util_pkg`

| Element | Visibility | Why |
|---|---|---|
| `letter_grade`, `round_score`, `student_name` x2, `seats_left` x2, `format_rwf` | public | they are the shared vocabulary of the module, and the test query in script 03 calls all of them from SQL |
| *(nothing)* | private | every routine here is used by `registrar_pkg` or `report_pkg`, so hiding any of them would only force duplication |

### `registrar_pkg`

| Element | Visibility | Why |
|---|---|---|
| `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` | public | the six services the Registrar and the Finance Office actually use |
| `can_enroll` | **private** | it is the gate-keeper. If it were public, a caller could read the verdict and then insert the enrollment row itself - skipping the log row (R8) and the session counters. The rules would still exist but nothing would make a caller obey them. |
| `log_action` | **private** | the audit trail must only be written as a side effect of a real action. A public logging routine would let anyone write, or forge, `REGISTRAR_LOG` rows. |
| `course_id_for_code` | **private** | a lookup detail. `seats_left('CS202')` already gives the outside world a code-based entry point; exposing a second one would mean two places to fix when codes change. |
| `course_level` | **private** | derives `500` from `'CS501'`. It exists only to serve R4 and has no meaning outside the enrollment check. |
| `g_session_start`, `g_semester`, the five counters | **private** | package state. If they were public, any caller could assign to them and the summary would stop being evidence of what happened. They are read through `print_session_summary` and changed only through `reset_session`. |

### `report_pkg`

| Element | Visibility | Why |
|---|---|---|
| `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` | public | the Finance Office's interface; both functions are side-effect free so they work inside `SELECT` |
| `print_line`, `dashes` | **private** | pure layout helpers. They carry no business rule, and keeping them private means the report format can change without touching any specification - so nothing that calls `report_pkg` has to be recompiled. |

---

## 4. README question 1 (Phase 1) - why `reg_constants_pkg` has no body, and what a new tuition rate would cost

`reg_constants_pkg` does not need a body because it only contains constant declarations. A package body is normally used to implement procedures, functions, cursors, and other executable code. Since this package only provides values that other packages use, there is no implementation code that needs a body.

If the tuition rate changes, I would need to recompile the package specification. `report_pkg` directly uses the tuition constant. However, because the other packages also depend on `reg_constants_pkg`, I would check their validity status as well and recompile any packages Oracle marks as invalid.

## 5. README question 2 (Phase 3) - when the initialization section runs

The message appears when Oracle first loads and initializes `registrar_pkg` in a database session. It does not appear every time I call a procedure from the package because the package is already loaded in that session.

When I start a new database session, Oracle initializes the package again, so the message appears again. This happens because each session has its own package state.

## 6. README question 3 (Phase 5) - the counters after the `ROLLBACK`

The enrollment disappeared because `ROLLBACK` undoes uncommitted database transactions, including the insertion of the enrollment record.

However, the counter remained at 1 because it is a PL/SQL package variable stored in session memory, not a database table. A rollback affects database changes but does not automatically reset variables stored in memory.

This helped me understand that package variables and database records behave differently during transactions.

## 7. README question 4 (Phase 5) - body change vs specification change

If I only fix a bug inside a package body without changing its public specification, the programs that call the package normally do not need to change. The package interface remains the same, so the callers can continue using it.

However, if I rename a procedure in the package specification, the programs that call the old procedure name must also be updated. Otherwise, they will fail because the old procedure name is no longer available. This shows why changing a package specification can affect other dependent programs.

---

## 8. Lessons learned

This helped me understand that package variables and database records behave differently during transactions. After working through the tests, I gained a better understanding of how Oracle packages organize code and manage data.

## 9. Challenges faced

One of the most challenging parts for me was understanding the difference between package specifications and package bodies, especially how changes to one can affect other packages. I also found session variables confusing because their values remained unchanged after a rollback, even though the enrollment record disappeared. Understanding package dependencies and knowing which packages needed recompiling also required attention. However, after working through the tests, I gained a better understanding of how Oracle packages organize code and manage data.

---

## 10. Test results

The "Actual result" column of the Phase 5 table goes in the PDF report, with a
screenshot of every output. Script 06 prints each test as

```
P1   enroll_student(1010, 103, ...)
     expected : Enrolled
     ACTUAL   : <what your packages returned>
```

and the "ACTUAL" lines are the values in the "Actual result" column of the PDF.

**P14** is commented out at the end of script 06 on purpose: it was run once,
the `PLS-00302` error was captured in the PDF, and it was commented out again so the script
still runs from top to bottom without an error.

---

### Baseline verification

The end of script 05 compares the packages against the Phase 0 baseline
mechanically instead of by eye:

* **V1** - the Computer Science grade distribution worked out twice, once with
  the Phase 0 `CASE` boundaries and once with `reg_util_pkg.letter_grade`, side
  by side with a `SAME` / `DIFF` verdict per course (this is what Phase 4.3
  asks for).
* **V2** - Phase 0 tuition arithmetic against `report_pkg.tuition_for_student`,
  over every student in the table, not only 1001-1010.
* **V3** - raw seat arithmetic against both `seats_left` overloads, over every
  course.

V1 must read `SAME` on every row; V2 and V3 must read `ALL AGREE`.

---

## 11. Rule coverage

| Rule | Where it is enforced |
|---|---|
| R1 Active students only | `registrar_pkg.can_enroll` -> `'STUDENT NOT ACTIVE'` |
| R2 no duplicate enrollment | `registrar_pkg.can_enroll` -> `'ALREADY ENROLLED'` |
| R3 capacity | `reg_util_pkg.seats_left`, checked in `can_enroll` -> `'COURSE FULL'` |
| R4 GPA 3.0 for 500-level | `can_enroll` + `course_level` + `c_min_gpa_500` -> `'GPA TOO LOW'` |
| R5 score range and 0.5 rounding | `reg_util_pkg.round_score`, range check in `record_score` |
| R6 letter grades | `reg_util_pkg.letter_grade` (used by `record_score` and `course_report`) |
| R7 GPA formula | `registrar_pkg.recalculate_gpa` with `c_gpa_divisor`, `c_gpa_max` |
| R8 audit trail | private `registrar_pkg.log_action`, called by all three public writers |
| R9 no COMMIT / ROLLBACK | nowhere in any package; the only `ROLLBACK` is in script 06, the caller |
| R10 tuition | `report_pkg.tuition_for_credits` / `tuition_for_student` with `c_tuition_per_credit` |

No literal from the rules table appears in `reg_util_pkg`, `registrar_pkg` or
`report_pkg`: every one of them is read from `reg_constants_pkg`.
