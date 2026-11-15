Name: Kibibi Consolee
Student ID: 20251SEN208

In this assignment I built the Registrar module of AUCA inside the database. Instead of
running UPDATE and INSERT statements by hand, the Registrar's Office now calls functions and
procedures. They apply the rules every time and write every action into REGISTRAR_LOG.
This folder has the five scripts, this README and my PDF report.


 1. Files and how to run them

| File | Phase | Content |
|------|-------|---------|
| 01_setup_and_baseline.sql | 0 | REGISTRAR_LOG table, REGISTRAR_LOG_SEQ, the 3 baseline queries |
| 02_functions.sql | 1 | fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll, and SELECTs that call them |
| 03_procedures.sql | 2 | pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa |
| 04_batch_and_reports.sql | 3 | pr_recalculate_all_gpas, pr_course_report and the demo calls |
| 05_registration_day_test.sql | 4 | the Registration Day test (one block, ends with ROLLBACK) |

Run them in the order of the numbers, connected as lecturer on XEPDB1. The starter script must
already be executed (STUDENTS, COURSES, ENROLLMENTS...). Every script starts with
SET SERVEROUTPUT ON so the DBMS_OUTPUT lines are visible.

Script 01 begins with two small DROP blocks for the log table and the sequence. On a fresh
database they do nothing. I added them only so I can run script 01 again without an error
(but running it again empties the log).

Which object uses which


fn_letter_grade   fn_student_name   fn_seats_left   fn_student_average  fn_can_enroll (uses fn_seats_left)

pr_log_action   pr_round_score
pr_enroll_student      -> fn_can_enroll, fn_student_name, pr_log_action
pr_record_score        -> pr_round_score, fn_letter_grade, pr_log_action
pr_recalculate_gpa     -> fn_student_average, pr_log_action
pr_recalculate_all_gpas-> pr_recalculate_gpa
pr_course_report       -> fn_seats_left, fn_letter_grade


Because of this, the order of creation inside the files matters. I also followed the rule about
not repeating logic: logging is only in pr_log_action, the enrollment rules are only in
fn_can_enroll and the grade scale is only in fn_letter_grade.

. Where each rule is applied

| Rule | Where |
|------|-------|
| R1 only Active students | fn_can_enroll (STUDENT NOT ACTIVE) |
| R2 no double enrollment | fn_can_enroll (ALREADY ENROLLED), and DUP_VAL_ON_INDEX in pr_enroll_student as a safety net |
| R3 capacity | fn_seats_left, used by fn_can_enroll (COURSE FULL) and by pr_course_report |
| R4 500-level needs GPA 3.0 | fn_can_enroll (GPA TOO LOW) |
| R5 score 0 to 100, rounded to 0.5 | pr_record_score (range) and pr_round_score (rounding) |
| R6 letter grades | fn_letter_grade |
| R7 GPA = average / 25 | fn_student_average and pr_recalculate_gpa |
| R8 log everything | pr_log_action, called by every procedure that changes data |
| R9 no COMMIT / ROLLBACK | none of my 12 objects has one. Only the test blocks in scripts 04 and 05 do ROLLBACK |



2. Design decisions

Why fn_can_enroll returns VARCHAR2 and not BOOLEAN.
First, true/false is not enough for the Registrar. When an enrollment is refused she needs to
know why, and the reason is what pr_enroll_student logs and shows ("Rejected: COURSE FULL").
One text value gives both the answer ('OK') and the reason. With a BOOLEAN I would need an extra
OUT parameter. Second, BOOLEAN is only a PL/SQL type in the Oracle versions before 23ai, it is
not a SQL type. If I write SELECT fn_with_boolean(1001, 101) FROM dual, Oracle refuses it with
ORA-06553 / PLS-382 "expression is of wrong type". The assignment wants the functions to work
inside SELECT statements, so the return type must be a SQL type.

Functions only read, procedures change data. My five functions contain only SELECT ... INTO,
so they can be used in any SQL statement. Anything that inserts or updates is a procedure.

Order of checks in fn_can_enroll. The order is given in the assignment. I used one early
RETURN per rule, so the first rule that fails is the answer. This is why student 1049
(suspended, and already enrolled in 104) gets STUDENT NOT ACTIVE in test T4.

"Already enrolled" checks every status, because ENROLLMENTS has UNIQUE(student_id, course_id)
and a dropped enrollment would still block a new insert. fn_seats_left counts only Active rows,
like R3 says.

One logging procedure. Only pr_log_action inserts into REGISTRAR_LOG. USER and SYSDATE come from
the column defaults, so no caller can forget them. Rejected actions are logged too, with the
reason in the details column.

pr_record_score and a missing enrollment. For the log I need the student, the course and the old
score of the enrollment. I read them with SELECT MAX(...) INTO ... before the update. An
aggregate query always returns one row, so a wrong ID gives NULLs and not NO_DATA_FOUND. The real
detection of a missing enrollment is SQL%ROWCOUNT = 0 after the UPDATE, as the task asks.

Rounding. pr_round_score does ROUND(score / 0.5) * 0.5, so 87.3 becomes 87.5, 91.2 becomes 91
and 87.25 becomes 87.5. For the message I print numbers without extra zeros (91 and not 91.00)
with TO_CHAR(x, 'FM9990.99') and RTRIM(..., '.').

GPA. fn_student_average already rounds to 2 decimals, then pr_recalculate_gpa divides by 25,
rounds again and uses LEAST(..., 4) so it never goes above 4.00. In the Phase 0 GPA query I used
the same two rounding steps so the baseline and the module can be compared. The GPA is only
updated and logged when the new value is really different.

Default parameter before OUT parameters. In pr_recalculate_all_gpas the first parameter
p_min_graded has a default but p_changed and p_unchanged come after it. To use the default I
have to skip it, and that is only possible with named notation (p_changed => v1,
p_unchanged => v2). That is why my "default" demo call is written with names too.

pr_course_report. The outer cursor is explicit (OPEN, FETCH, CLOSE) and the inner cursor has a
parameter (p_course_id). I take the grade of each score from fn_letter_grade(score) and not from
the stored grade column, so the distribution always follows R6. The A to F counting is a CASE
statement inside the inner loop.

Exception handlers. I used only the basic ones: NO_DATA_FOUND where a missing row has a clear
meaning, and DUP_VAL_ON_INDEX around the enrollment insert. I did not put WHEN OTHERS in the
procedures that change data, because it could hide an error and leave half of the work done while
the caller thinks it is fine. R9 says the caller decides about the transaction.

The test scripts are the calling program. The procedures never commit, so the scripts that call
them must clean up. Script 04 does ROLLBACK after each batch demo. Script 05 ends with ROLLBACK
and has a WHEN OTHERS ... ROLLBACK; RAISE handler, so even a failed test leaves no data.



 3. How I tested

1. Compilation: after each object I use SHOW ERRORS. Script 03 ends with a USER_OBJECTS query
   and script 05 repeats it. Everything must be VALID.
2. Functions in SQL: one SELECT calls all five functions on real rows. More SELECTs test the
   edge cases: unknown student, unknown course, NULL score and the grade limits 59.99, 60, 70, 80,
   90 and 100.
3. Procedures: pr_round_score has its own test block (87.3, 91.2, 87.25, 87.2, 0, 99.8, 100 and
   NULL). The other procedures are tested by the Registration Day script.
4. Checking the expected numbers: before trusting the test table I recalculated the expected
   results outside Oracle, using a copy of the starter data. For example student 1001 has the
   scores 92.5, 88, 91 and 85, so the average is 89.13 and the GPA is 3.57. Student 1010 has
   70, 71 and 87.5, so the average is 76.17 and the GPA is 3.05. Course 115 has exactly 3 Active
   enrollments, so with max_students = 3 it is full. Student 1016 has GPA 2.7 and CS501 is a
   500-level course. This also showed me that the demos in script 04 must be rolled back. If the
   batch GPA update stayed in the database, student 1001 would begin Phase 4 with 3.54 and not
   3.80, and test T12 would fail.
5. Running it again: script 05 ends with ROLLBACK and then shows 75 enrollments and no test rows
   in the log. Only the sequence numbers keep growing, because sequences are not rolled back.

Baseline compared with the batch (Phase 0 and Phase 3.1):

| What | Result |
|------|--------|
| Phase 0 GPA check (difference more than 0.5) | 1 student: 1050, stored 3.00, rule R7 gives 3.62 |
| pr_recalculate_all_gpas with the default (min 1) | 50 students processed, 50 changed, 0 unchanged |
| pr_recalculate_all_gpas(p_min_graded => 3, ...) | 6 students processed (the ones with 3 or more graded courses), 6 changed |

At first these numbers look different, but they measure different things. The Phase 0 query shows
only big differences (more than 0.5). The batch changes every GPA that is not exactly the R7
value, and none of the 50 stored GPAs is exactly equal to it (they are fixed numbers in the
starter script, not calculated from the scores). With min 3 only 6 students are processed, the
other 44 are skipped and not counted as "unchanged".



 4. What I learned

- A function that is called from SQL must not change data and must return a SQL type. That is why
  the reason in fn_can_enroll is a string.
- Parameter modes are like a contract. OUT gives a procedure several results (p_old_gpa and
  p_new_gpa). IN OUT (pr_round_score) changes the caller's variable, and the caller must give a
  variable, not a literal.
- Positional and named notation is not only style. With a default parameter followed by OUT
  parameters, named notation is the only way to use the default.
- Not committing inside procedures (R9) makes them reusable: the same procedure can be tested and
  rolled back, or used in a real program and committed. The price is that the calling script has
  to manage the transaction.
- An aggregate SELECT ... INTO never raises NO_DATA_FOUND, and SQL%ROWCOUNT tells me if an UPDATE
  touched any row.
- Writing each piece of logic once (one logger, one rule checker, one grade scale) made the next
  tasks shorter and the results consistent.

5. Challenges

- Getting the GPA values 3.57 and 3.05. They only matched after I applied R7 exactly (average of
  the graded scores, rounded, divided by 25, rounded) and after I understood that the Phase 3
  demo must be rolled back.
- The unknown enrollment in T11. I still wanted the log row to have as much information as
  possible, and the aggregate SELECT before the UPDATE solved it without a handler.
- The message format. The expected text is "Score saved: 91 (A)", but a normal TO_CHAR can give
  "91." or ".5". The FM mask with RTRIM gives 91, 87.5 and 0.5.
- The order of the checks. Test T4 only gives STUDENT NOT ACTIVE because the status is checked
  before the enrollment.
- The starter file. Some phone numbers are broken over two lines inside the string
  ('111-' and then '0002'). It does not affect my module, but it shows how copied scripts can
  behave differently than expected.

 6. Assumptions and limits

- "Graded" means score IS NOT NULL. A student with no graded course keeps the current GPA.
- fn_can_enroll treats a NULL GPA as 0 for the 500-level rule.
- A NULL score is rejected in pr_record_score as invalid.
- pr_course_report counts all enrollments of a course for "Enrollments" and "Graded", but "Seats
  left" counts only Active ones (R3).
- Two sessions at the same time could both see the last seat as free. I only added the
  DUP_VAL_ON_INDEX safety net, locking is outside this assignment.
- No packages used.
