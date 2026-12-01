Bisage Annah Melissa
29800
Assignment 6


All the phases should be run in order from 01 to 07 namely: 

01_setup_and_baseline.sql
02_trg_support_pkg.sql              
03_validation_triggers.sql        
04_audit_cascade_triggers.sql     
05_report_pkg_audit.sql             
06_go_live_test.sql                   
07_trigger_management.sql  

Baseline commands to run before any trigger

1. Grade mismatches , returned 13 rows ,enrollments 2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69, 73: stored grade is one level too high (A instead of B) or too low (B instead of C) for the score.

2. Capacity check , returned 0 rows, empty result because no course has more Active enrollments than max_students.

3. Formatting check , returned 0 rows, because every e-mail is lower case and every name is in proper case already.

Trigger management results (07)

8 triggers listed, all ENABLED (TRG_COURSES_PROTECT, TRG_ENROLLMENTS_AUDIT, TRG_ENROLLMENTS_BEFORE_INSERT, TRG_ENROLLMENTS_CAPACITY, TRG_ENROLLMENTS_MAINTENANCE, TRG_ENROLLMENTS_SCORE, TRG_STUDENTS_STATUS_CASCADE, TRG_STUDENTS_VALIDATE).

With TRG_ENROLLMENTS_AUDIT disabled, UPDATE enrollments SET score = score WHERE enrollment_id = 1 updated 1 row and wrote 0 audit rows. After ROLLBACK the trigger was enabled again.

All 3 packages and 3 package bodies (REG_UTIL_PKG, REPORT_PKG, TRG_SUPPORT_PKG) and all 8 triggers are VALID; the query for triggers that are not ENABLED returned no rows.    



Question 1: Why can't the capacity check (R4) go in a row-level trigger?

A row-level BEFORE INSERT trigger that counts Active enrollments in ENROLLMENTS raises ORA-04091: table is mutating. The error shows up when you test with INSERT ... SELECT.

Question 2: What does ALTER TRIGGER mean for uncommitted changes?

ALTER TRIGGER is DDL, and Oracle commits implicitly before and after any DDL statement.


Question 3: Which registrar_pkg checks are now redundant?

The checks for an inactive student (R3), a full course (R4) and the GPA for 500-level courses (R11) are now duplicated by the triggers.


Lessons 

1. Database rules can't be bypassed.

2. Applying each rule at the right level.

3. Thinking about the triggers effects before testing.

4. Testing negative cases to see a different angles.


Challenges

1.DDL and transactions.

2. Going through results and proper interpretation.

3. Proper testing without adding more errors.

4. Triggers firing other triggers.
