# Oracle PL/SQL Registrar Module

**Assignment:** Database PL/SQL – Assignment 4  
**Author:** ITURINDE Ange  
**Student ID:** 20251SEN077  
**Date:** 11 November 2026

## 1. Project overview

This project uses Oracle SQL and PL/SQL to support basic registrar activities. It checks course enrollment, records scores, assigns letter grades, updates student GPAs, keeps an activity log, and produces course reports.

The SQL file is arranged in phases. It starts with the setup and helper functions, then creates the main procedures, batch processing, reports, and integration tests.

## 2. How the module is organised

| Phase | What it contains |
|---|---|
| **Phase 0 – Setup** | Creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, and includes queries for course capacity, GPA differences, and students waiting for grades. |
| **Phase 1 – Helper functions** | Functions for letter grades, student names, available seats, student averages, and enrollment checks. |
| **Phase 2 – Main procedures** | Procedures for logging actions, rounding scores, enrolling students, recording scores, and updating one student's GPA. |
| **Phase 3 – Batch work and reports** | Updates GPAs for several students and prints course reports. |
| **Phase 4 – Integration test** | Tests enrollment and score requests, recalculates GPAs, checks logs, and rolls back the test changes. |

### Helper functions

- `fn_letter_grade` converts a score into a letter grade from A to F.
- `fn_student_name` returns a student's full name, or `Unknown student` if the student is not found.
- `fn_seats_left` calculates the number of seats still available in a course.
- `fn_student_average` calculates the average of a student's graded scores.
- `fn_can_enroll` checks the enrollment rules and returns `OK` or the first reason the student cannot enroll.

### Main procedures

- `pr_log_action` saves an action in the registrar log.
- `pr_round_score` rounds a score to the nearest 0.5.
- `pr_enroll_student` checks the enrollment request, adds the student if allowed, and logs the result.
- `pr_record_score` checks and rounds a score, assigns a letter grade, updates the enrollment, and logs the result.
- `pr_recalculate_gpa` calculates and updates one student's GPA.
- `pr_recalculate_all_gpas` updates GPAs for active students who have the required number of graded courses.
- `pr_course_report` displays course information, including available seats, graded enrollments, average scores, and grade distribution. It can report on one department or all departments.

The procedures reuse the helper functions so that the same rules and calculations do not have to be written more than once.

## 3. Design decisions

### Why `fn_can_enroll` returns `VARCHAR2` instead of `BOOLEAN`

I used `VARCHAR2` because the function needs to give a clear result, not just `TRUE` or `FALSE`. It returns `OK` when a student can enroll, or a message such as `COURSE FULL`, `ALREADY ENROLLED`, or `GPA TOO LOW` when enrollment is rejected. The procedure can display this message and save it in the log.

A text result can also be used directly in an Oracle SQL query. A PL/SQL `BOOLEAN` cannot be used as a normal SQL column value in the SQL interface used here.

### Other design choices

- **Helper functions:** I separated common tasks, such as checking seats and calculating averages, so they can be reused.
- **`%TYPE`:** I used table column types for related variables and parameters. This helps keep their data types consistent with the database columns.
- **Parameter modes:** `IN` passes values into a subprogram, `OUT` sends results back, and `IN OUT` allows a value to be read and changed. In `pr_record_score`, I copy the input score into a local variable before passing it to `pr_round_score`, because the input parameter itself cannot be used as an `IN OUT` argument.
- **Missing records:** I handle expected `NO_DATA_FOUND` cases where a student or course may not exist. For example, the name function returns `Unknown student`, while the seats function returns `NULL` for a missing course.
- **Logging:** `pr_log_action` keeps all log inserts in one place. The sequence creates log IDs, while `DEFAULT USER` and `DEFAULT SYSDATE` fill in the user and date automatically.
- **Transactions:** The main procedures do not commit or roll back changes. The calling program controls the transaction, so several actions can be tested and rolled back together.
- **Cursors:** The batch GPA procedure uses a cursor `FOR` loop to process students. The course report uses an explicit outer cursor and a parameterised inner cursor to process each course's enrollments.
- **SQL queries:** The capacity query uses a `LEFT JOIN` to keep courses with no active enrollments in the results. `NULLIF` prevents division by zero. The waiting-for-grades query uses `EXISTS` and a subquery, and `LEAST` keeps a calculated GPA within the 4.00 limit.

## 4. Lessons learned

From this assignment, I learned how to:

1. Organise a PL/SQL project into functions, procedures, reports, and tests.
2. Choose between functions and procedures depending on whether I need to return a value or perform an action.
3. Use `IN`, `OUT`, and `IN OUT` parameters.
4. Handle missing records and check whether an update affected a row using `SQL%ROWCOUNT`.
5. Use cursors to process records one at a time.
6. Use SQL features such as joins, subqueries, aggregate functions, and `NULLIF`.
7. Keep logging in one place and let the calling program control transactions.
8. Test separate parts first and then test the full module together.

## 5. Challenges faced

- **Giving a useful enrollment result:** A true/false answer would not explain why enrollment failed. Returning a text message from `fn_can_enroll` made the reason clear and easy to log.
- **Handling records that do not exist:** Some `SELECT ... INTO` statements can raise `NO_DATA_FOUND`. I handled expected missing-record cases and used `SQL%ROWCOUNT` to check whether the score update worked.
- **Avoiding repeated code:** I used helper functions and procedures so that shared rules and calculations are not repeated.
- **Using `IN OUT`:** Since `pr_round_score` needs an `IN OUT` value, I copied the score from the input parameter into a local variable before rounding it.
- **Keeping empty courses in the capacity report:** I placed the active-enrollment condition in the `LEFT JOIN` rather than the `WHERE` clause. This keeps courses with no active enrollments in the report.
- **Checking test results:** I saved the starting log ID so the test could count only its own log entries. I also used `ROLLBACK` to undo the test changes.

## 6. Testing and observations

The assignment tests the helper functions and main procedures, runs batch GPA updates, produces course reports, and finishes with an integration test. The integration test processes seven enrollment requests and four score requests, updates the GPAs of two students, checks the logs and object status, and then rolls back its changes.

The report(pdf) records two differences between expected and actual results:

- **T13 – Student 1010's GPA:** The expected change was `2.80` to `3.05`, but the actual result was `2.80` to `3.50`. This because the two earlier enrollments (IDs 70 and 71) had been deleted, leaving the new score of 87.5 as the only score used in the average.
- **T15 – Enrollment count after rollback:** The expected count was 75, but the actual count was 70. Five enrollments had been deleted and committed in an earlier assignment, so the rollback correctly restored the 70 rows that existed before this test.

The report also confirms that the test log entries were removed by the rollback, student 1049 returned to `Active`, and course 115 returned to a maximum capacity of 35. The object-status check is included to confirm that the PL/SQL objects are `VALID`.

## 7. How to run the SQL file

1. Open the project folder in Visual Studio Code and open the SQL file.
2. Connect to an Oracle database using an Oracle SQL tool or a VS Code extension that supports Oracle.
3. Make sure these existing database objects are available: `STUDENTS`, `COURSES`, `ENROLLMENTS`, and `ENROLLMENT_SEQ`. The assignment script uses them but does not create the full registrar database.
4. Run the SQL script from the beginning so that objects are created in the correct order.
5. Enable `DBMS_OUTPUT` to view messages from the test blocks and course report.
6. Check the query results, object status, and rollback results.

**Note:** The setup drops and recreates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` if they already exist. The integration test also changes data before rolling it back. Run the script in a suitable test schema, not on data you need to preserve.

## 8. Main database objects

The module creates the `REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ` sequence. It also creates the five helper functions and seven procedures listed in Section 2.

## 9. Conclusion

This project helped me practise using Oracle SQL and PL/SQL to build a small registrar module. I learned to separate reusable logic from database actions, handle errors, use cursors, keep activity logs, and test database changes. The integration test also showed me why it is important to check the data that exists before comparing actual results with expected results.
