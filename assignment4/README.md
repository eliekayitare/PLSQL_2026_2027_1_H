# Assignment 4: The AUCA Registrar Module

**Course:** INSY 8311 – Database Development with PL/SQL
**Name:** Clauvine Chrissie Irakoze Kayitesi | **Student ID:** 20251SEN068
**Branch:** 20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment4

## 1. Overview

For this assignment I built the registrar part of AUCA inside the Oracle database, using PL/SQL functions and procedures. With it, you can check if a student is allowed to take a course, enroll the student, save a score, get the letter grade, recalculate GPAs and print a report of the courses. Everything important that happens (enrollments, rejections, scores and GPA changes) is saved in a log table called REGISTRAR_LOG, so we can see later what happened.

## 2. How the project is organised

| File | Phase | What it contains |
|---|---|---|
| 01_setup_and_baseline.sql | 0 | Creates the log table and its sequence, then runs some SQL queries to see the current data (course capacity, GPA check, students waiting for grades). |
| 02_functions.sql | 1 | The 5 functions, and after each one a SELECT that calls it to show that it works. |
| 03_procedures.sql | 2 | The 5 procedures: pr_log_action, pr_round_score, pr_enroll_student, pr_record_score and pr_recalculate_gpa. |
| 04_batch_and_reports.sql | 3 | 2 more procedures (pr_recalculate_all_gpas and pr_course_report) and their tests. |
| 05_registration_day_test.sql | 4 | A script with several blocks that simulates a busy registration day (T1 to T15). It ends with a ROLLBACK. |

**How to run it:** You need an Oracle database. I connected with the user lecturer on the XEPDB1 database. Run the files in the order of their numbers (01, 02, 03, 04, 05). File 01 creates the table, so run it only once. File 05 can be run again and again because it undoes everything at the end.

**How the objects depend on each other:** The functions are small and each one does only one thing. The procedures call them, so I did not have to write the same code twice.

```
pr_enroll_student ------> fn_can_enroll ------> fn_seats_left
        |-----------------> fn_student_name
        |-----------------> pr_log_action

pr_record_score --------> pr_round_score
        |-----------------> fn_letter_grade
        |-----------------> pr_log_action

pr_recalculate_gpa -----> fn_student_average
        |-----------------> pr_log_action

pr_recalculate_all_gpas -> pr_recalculate_gpa

pr_course_report -------> fn_letter_grade
        |-----------------> fn_seats_left
```

## 3. Design decisions

### 3.1 Why fn_can_enroll returns VARCHAR2 and not BOOLEAN

A BOOLEAN only gives true or false, but here I also need to know why the student cannot enroll. With text like 'COURSE FULL' or 'GPA TOO LOW', I get the reason, and pr_enroll_student can put it in the log and in the message.

### 3.2 Other decisions
- **Score range before rounding (pr_record_score):** I decided to check that the score is between 0 and 100 before I round it. I did this because rounding first would change the value: 100.2 would become 100 and be accepted. Because I check first, 100.2 is rejected and logged as SCORE_REJECTED.
- **No COMMIT or ROLLBACK inside the objects (R9):** I decided that my functions and procedures never save or undo anything. I did this so the program that calls them decides. In the Registration Day test, this let me run the whole day as one transaction and finish with a single ROLLBACK, which brought back the original data (75 enrollments and 0 log rows).
- **NULL status or NULL GPA (fn_can_enroll):** I decided that an empty status is always treated as not active, and an empty GPA is treated as too low for courses whose number starts with 5 (R4). I did this because a comparison with NULL is never true in SQL, so these students could slip through by accident.

## 4. Testing and results

**Phase 0:** I first ran the three queries to see the data: the capacity of each course, the students whose stored GPA is far from the calculated one, and the students who still have ungraded courses.

**Phase 1:** I called each function in a SELECT on real rows (courses, students and enrollments). I also tried some special cases: a NULL score in fn_letter_grade, a student with no graded course in fn_student_average, and an ID that does not exist in fn_student_name (it gives 'Unknown student') and in fn_seats_left (it gives NULL).

**Phase 2:** I tested pr_round_score with 87.3 and it gave 87.5. For pr_enroll_student, I tried one valid request and one request where the student was already enrolled. Then I looked at REGISTRAR_LOG and did a ROLLBACK so my data stayed the same.

**Phase 3 (pr_recalculate_all_gpas) and the Phase 0 GPA check:** I called pr_recalculate_all_gpas two times, first with the default value (p_min_graded = 1) and then with p_min_graded => 3. I put a ROLLBACK after each call so both start with the same data. The numbers are not the same as the rows of my Phase 0 GPA check. The main reason is explained below. A smaller difference is that the GPA check does not care about the status, but the procedure works only on Active students. Also, with p_min_graded => 3, the students with less than three graded courses are skipped and are not counted as changed or unchanged, so the total is smaller. My results: default call changed = 50, unchanged = 0; call with 3: changed = 6, unchanged = 0; rows in the Phase 0 GPA check = 1.

The Phase 0 GPA check gave only 1 row because it keeps only the students whose stored GPA is more than 0.5 away from the calculated GPA (the `ABS(...) > 0.5` in its WHERE). The procedure has no such limit: it counts a student as changed when the new GPA is different from the stored one by any amount, even 0.01, so every Active student the procedure processed was counted as changed (changed = 50, unchanged = 0).

**Registration Day:** All 15 tests (T1 to T15) gave the result I expected.
- **T1 to T7 (enrollments):** one worked and six were rejected.
- **T8 to T11 (scores):** 87.3 became 87.5 (B), 91.2 became 91 (A), 105 was rejected and enrollment 5 kept its score of 80 (B), and the enrollment that does not exist was rejected.
- **T12 and T13 (GPA):** the GPA of student 1001 went from 3.8 to 3.57, and the one of student 1010 from 2.8 to 3.05.
- **T14 (log):** it showed the rows in the log per action (ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2, GPA_UPDATE 2).
- **T15 (rollback):** it showed that after the ROLLBACK there were 75 enrollments and 0 log rows.

The only small differences were in the wording. For T10, the expected result just said "Rejected, score unchanged", and my message is "Rejected: score must be between 0 and 100". Also, the GPA shows 3.8 and not 3.80. The result is the same. The full table is in the report.

## 5. Lessons learned

- Splitting the work into small functions and procedures made the code easier to test and fix, because each part does one job and the others reuse it.
- Returning a text reason instead of a BOOLEAN made the log much more useful, because I can see why each enrollment was rejected.
- Using ROLLBACK at the end of my tests let me run them many times without changing the real data.
- Testing special cases (NULL values, IDs that do not exist, scores out of range) helped me find problems that normal data did not show.

## 6. Challenges faced

- I faced an error (PLS-00201) where my test block called pr_recalculate_all_gpas while I had only created pr_recalculate_gpa.I fixed it by creating the second procedure first
- I had doubled log counts in phase 4(step 6) where it showed score 4 and score_rejected 4 instead of 2 and 2. I did a rollback which gave me a clean full run matching the expected results.
- Making sure every test started with the same data, which I solved by adding a ROLLBACK after each call.

## 7. Submission

Branch pushed: 20251SEN068_clauvine_chrissie_irakoze_kayitesi_assignment4. Folder: Assignment4/.
