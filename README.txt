UMUHOZA KAYITARE KETTIA 
28754
ASSIGNMENT 6 README FILE

PHASE 0: 01_setup_and_baseline.sql
It creates the table that will record every change to ENROLLMENTS (the audit trail), then measures how messy the data is before any trigger exists. At the end you run the same three queries again to prove the triggers cleaned things up.
And on the runs we had that no course was over capacity since we had no rows
Phase 1: 02_trg_support_pkg.sql

What it does: It builds the helper package every trigger will use:
Error codes as named constants, so no trigger ever types -20103, raise_error: one procedure that raises every error in the same format. The standard text per code lives in a private function, Maintenance mode: an on/off switch for rule R10. The flag is a private variable, so it can only be changed through set_maintenance_mode.
Phase 2: 03_validation_triggers.sql (25 pts)
What it does: It creates four BEFORE row-level triggers. They run before each row is saved, so they can clean the data (by changing :NEW) or stop it (by raising an error).
trg_students_validate: Cleans names and email, defaults the status, rejects a bad email or status (R1), trg_enrollments_before_insert: Fills date and status, rejects an inactive student or a low GPA for a 500-level course (R2, R3, R11), trg_enrollments_score: Rejects score outside 0-100, rounds the score, always derives the grade, blocks direct grade changes (R5, R6), trg_enrollments_score: Blocks deleting a course that has enrollments, and lowering capacity below current seats (R9), trg_courses_protect: Blocks deleting a course that has enrollments, and lowering capacity below current seats (R9), Blocks deleting a course that has enrollments, and lowering capacity below current seats (R9).

Phase 3: 04_audit_cascade_triggers.sql (25 pts)
What it does: It adds four triggers. Three of them only react to a change. The fourth, the capacity check, is the one that fixes the mutating-table problem.trg_enrollments_audit (AFTER, row): Records every insert, update and delete in ENROLLMENT_AUDIT (R7), trg_enrollments_audit (AFTER, row): When a student stops being Active, their Active enrollments become Dropped (R8), trg_enrollments_capacity (AFTER, statement): After the statement finishes, rejects any course that went over max_students (R4), trg_enrollments_maintenance (BEFORE, statement): Blocks all changes while maintenance mode is on (R10), 
Readme Question 1 answer: What it means: the INSERT is still changing ENROLLMENTS, so while it runs, the table is in an in-between state. Oracle refuses to let a row-level trigger read it. Why the statement-level trigger fixes it: an AFTER statement trigger runs once the whole INSERT has finished and the table is consistent again. It can then run one safe GROUP BY / HAVING query over all courses.
Phase 4: 05_report_pkg_audit.sql 
What it does: It adds audit_report to report_pkg. It reads ENROLLMENT_AUDIT and prints, for each enrollment that changed, the student and course, then one line per change. At the end it prints how many inserts, updates and deletes it reported. An explicit outer cursor (OPEN, FETCH, CLOSE) over the distinct enrollments that have audit rows since p_since. An inner cursor with a parameter (p_enrollment_id), run with a cursor FOR loop, over that enrollment's audit rows in the order they happened
Phase 5.1: 06_go_live_test.sql 
What it does: It attacks the tables with plain SQL (not your packages) and checks that the triggers stop or fix every change. Everything runs in one transaction and ends with a ROLLBACK, so your data returns to its original state. The helper expect_error runs a statement, expects a specific error, and prints PASS or FAIL. It compares SQLCODE with the constant from trg_support_pkg, as the assignment asks.
Order of firing for an INSERT on ENROLLMENTS
1. trg_enrollments_maintenance (BEFORE statement)
2. trg_enrollments_before_insert and trg_enrollments_score (BEFORE row; Oracle does not guarantee the order between them)
3. trg_enrollments_audit (AFTER row)
4. trg_enrollments_capacity (AFTER statement)
The two differences that I have from what was expected and why
G1: 72 rows updated instead of 71.
Enrollment 3 (Alice Johnson, CS202) was ungraded in the original lab data, but my own Assignment 4 test committed a score of 91 on it. So 72 enrollments have a score now, not 71. The grade-mismatch count is still 0 afterwards, so the rule works.
G7: 0 enrollments dropped instead of 1.
The trigger fired correctly, as its message shows. Student 1049 simply has no Active enrollment in my database, so there was nothing to drop. 



