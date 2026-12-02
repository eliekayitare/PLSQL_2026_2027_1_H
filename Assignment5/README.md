# Registrar Module 2.0 - Packages

**Student:** Christian KARURANGA
**Student ID:** 27839
**Branch:** `27839_christian_karuranga_assignment5`
**Database:** XEPDB1

> **Before you submit:** replace every `[...]` placeholder, and write the five
> sections marked **YOUR ANSWER** yourself, from what you actually saw when you
> ran the scripts. Those sections are graded on your own testing - do not copy
> them from anyone (or from an AI).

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

**YOUR ANSWER** - write this yourself. Things to cover, and to check in your own
database before you write:

* What a package **body** is actually for (executable code: the statements of
  procedures, functions, cursors, the initialization section). Then say what
  `reg_constants_pkg` declares, and why that means there is nothing a body could
  hold.
* Run `SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'REG_CONSTANTS_PKG';` and say what you see (and what you do *not* see).
* Then the tuition question: change `c_tuition_per_credit` to another value,
  recompile, and run script 07. Look at `USER_OBJECTS.STATUS` for
  `REG_UTIL_PKG`, `REGISTRAR_PKG` and `REPORT_PKG` **before** you recompile
  anything else. Which went `INVALID`? Which stayed `VALID`? Explain the result
  in terms of the dependency diagram above: who reads that constant, and who
  does not. (Remember this is a *specification* change, which is the case
  question 4 is also about.) Say in one line what the DBA would actually have
  to run.

## 5. README question 2 (Phase 3) - when the initialization section runs

**YOUR ANSWER** - write this yourself, from what you observed. How to get the
observation:

1. New session (fresh SQL*Plus / SQL Developer connection, `SET SERVEROUTPUT ON`).
   Call `registrar_pkg.print_session_summary;`. Note exactly what is printed.
2. In the **same** session, call it again. Note what is printed now, and what is
   missing compared with step 1.
3. Enroll somebody, then call the summary again. Note the counters.
4. Disconnect, reconnect, and call the summary once more. Note the counters and
   the "Session started" time.

Then explain: at which moment Oracle runs the initialization block, how many
times per session, and why the counters behaved the way they did in steps 2, 3
and 4. The last two lines of script 04 are there to make steps 1 and 2 easy to
screenshot.

## 6. README question 3 (Phase 5) - the counters after the `ROLLBACK`

**YOUR ANSWER** - write this yourself. Script 06 runs
`print_session_summary` **after** the `ROLLBACK` and **before**
`reset_session`, so you have the evidence on screen. In your answer, compare
three things you saw in that one run: the counter values before the rollback
(P12), the counter values after it, and the row counts from P15. Then explain
*why* they behaved differently - what kind of memory the counters live in, and
what `ROLLBACK` is actually able to undo. Finish with what that means for anyone
who wants to trust the summary.

## 7. README question 4 (Phase 5) - body change vs specification change

**YOUR ANSWER** - write this yourself. Suggested experiment, so the answer is
yours and not a quotation:

1. Note the `STATUS` of all four packages (script 07, section 1).
2. Change only the **body** of `reg_util_pkg` - for example add a comment or a
   line to `format_rwf` - and recompile the body. Check the statuses again.
3. Now change the **specification** of `reg_util_pkg` - for example add one new
   function to it - recompile the spec, and check the statuses again.
4. Report which objects went `INVALID` in step 2 and in step 3, and explain the
   difference in terms of what a caller is compiled *against* (the signatures it
   needs) and what it only *calls at run time*. Mention what Oracle does the
   next time an `INVALID` object is called.

---

## 8. Lessons learned

**YOUR ANSWER** - write this yourself, 4-8 honest sentences about what actually
changed in your understanding while rebuilding Assignment 4 as packages. Useful
things to look back on: what moving all the literals into one package did to the
rest of the code, what making `can_enroll` private forced you to change, what
session state turned out to be good and bad at, and what overloading saved you.

## 9. Challenges faced

**YOUR ANSWER** - write this yourself. Be specific: the errors you really hit
(`PLS-00302`, `PLS-00305`, `ORA-04068`, `ORA-00001`, a wrong column name, a
cursor left open, a count that did not match the baseline), what the message
was, and how you worked out the cause. A list of real error numbers with real
causes reads far better than a general paragraph.

---

## 10. Test results

The "Actual result" column of the Phase 5 table goes in the PDF report, with a
screenshot of every output. Script 06 prints each test as

```
P1   enroll_student(1010, 103, ...)
     expected : Enrolled
     ACTUAL   : <what your packages returned>
```

so the "ACTUAL" lines are what you copy into the table.

**P14** is commented out at the end of script 06 on purpose: uncomment it, run
it, screenshot the `PLS-00302` error, then comment it out again so the script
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
