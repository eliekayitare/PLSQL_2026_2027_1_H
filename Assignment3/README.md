# Database SQL & PL/SQL Tasks

**Students:** Kibibi Consolee (ID: 20251SEN178) and Mugisha Fiacre (ID: 26854)
**Script:** `database_tasks.sql`
**Database:** Oracle (SQL*Plus or SQL Developer)

This README explains how I wrote `database_tasks.sql`, how to run it, how I tested every block, and the problems you can face while running it, with the fix for each.

---

## 1. What the script does

The script has eleven blocks, from A1 to G1, and each one starts with a header containing the task title and our names and IDs.

A1 is a plain SQL query that joins students and enrollments and uses GROUP BY, HAVING and RANK(). A2 is a FOR loop over courses 101 to 115 that uses CASE and IF/ELSIF. B1 and B2 use implicit cursor attributes (SQL%FOUND, SQL%ROWCOUNT, SQL%NOTFOUND, SQL%ISOPEN) with UPDATE and DELETE. C1 and C2 use an explicit cursor with OPEN, FETCH and CLOSE and the cursor attributes. D1 and D2 use parameterized cursors, one with a single parameter and one with two. E1 uses a REF cursor (SYS_REFCURSOR) that is opened with a different query depending on the report type. F1 and G1 are the large reports that use two explicit cursors for the Computer Science courses.

---

## 2. Tables and rules the script depends on

The script reads five tables. From `students` it uses student_id, first_name, last_name, email, gpa and enrollment_date. From `courses` it uses course_id, course_code, course_name, credits, max_students, instructor and department. From `enrollments` it uses student_id, course_id, score, grade and status. From `employees` it uses employee_id, first_name, last_name, salary, department and manager_id. From `departments` it uses department_name.

Four rules from the assignment shaped the code. A student can be enrolled in a course only once, so (student_id, course_id) is unique. `employees.department` stores the department name, so it is matched with `departments.department_name`. A score or grade can be NULL when a course is still in progress, so every block checks for NULL. Salaries are annual amounts.

---

## 3. How I wrote the script

I worked in small steps so that every part could be checked before the next one was added.

First I read each task and underlined its keywords, such as HAVING, %NOTFOUND, two parameters or SYS_REFCURSOR, so that nothing the task asked for was missed. Then I wrote the plain SQL before any PL/SQL. For A1 I wrote the JOIN first, added GROUP BY, then HAVING, and finally the RANK() function, checking the logic at each step.

For each PL/SQL block I wrote the DECLARE section first, using `%TYPE` and `%ROWTYPE` so that the variable types always match the table columns. Then I wrote the BEGIN section with the logic, and added an EXCEPTION section only where an error was realistic, for example `NO_DATA_FOUND` in A2. I then went back and handled the special cases: NULL scores with `IS NULL`, ungraded students last with `NULLS LAST`, division by zero with CASE guards, and friendly messages when a query returns nothing. When a block was finished I added the header and the comments that explain the code, and I ended it with a `/` on its own line so SQL*Plus executes it.

---

## 4. How to run the script

1. Connect to the Oracle schema that contains the five tables.
2. Check the table structures with `DESCRIBE students;`, `DESCRIBE courses;`, `DESCRIBE enrollments;`, `DESCRIBE employees;` and `DESCRIBE departments;`. The column names must match section 2.
3. Check that the tables contain data, for example with `SELECT COUNT(*) FROM students;` and `SELECT COUNT(*) FROM enrollments;`.
4. Run `SET SERVEROUTPUT ON SIZE UNLIMITED` once, so that long reports such as F1 are not cut off.
5. Run the file with `@database_tasks.sql` in SQL*Plus, or with Run Script (F5) in SQL Developer and the Script Output tab open.
6. While testing, run one block at a time so that an error in one task does not hide the results of the others.

---

## 5. Sample data I used for testing

Because I wanted to know the correct answer before running anything, I used a small data set where every result can be worked out by hand. If your tables already contain data, compare with your own manual queries instead.

For A1, I used three students. Student 1 has scores 90 and 88 (average 89). Student 2 has scores 80 and 86 (average 83). Student 3 has the scores 92 and NULL (average 92 from one graded course). For A2, I used course 101 with max_students 10 and one enrolled student, course 102 with max 10 and three enrolled, and course 103 with max 4 and three enrolled. For B1, I used two graded and one ungraded Mathematics enrollment. For B2, I used student 1050 enrolled in course 105. For C1, I used two students enrolled on 2024-09-01 with GPAs 3.8 and 3.2. For C2, I used seven employees. For D2, I used one department with salaries 1000, 2000 and 3000, one department where everyone earns the same salary, and one department with no employees. For F1, I used one Computer Science course with scores 90 and 70, one with scores 95 and 90, and one with no scores.

---

## 6. How I tested each task

For each block I wrote down the expected output from the sample data first, then ran it (or traced it line by line) and compared. Whenever a block passed its normal test, I tried an edge case, because most mistakes in cursor code appear with empty results or NULL values.

**A1.** With the sample data, the expected result is two rows. Student 3 is ranked first with an average of 92 and one graded course, and student 1 is ranked second with an average of 89. Student 2 does not appear because the average of 83 is below the HAVING limit of 85. This single test confirms three things together: HAVING filters groups, NULL scores are ignored by the WHERE clause, and RANK() orders by the average. I also cross-checked the averages with `SELECT student_id, AVG(score) FROM enrollments GROUP BY student_id;`.

**A2.** The expected output is one line per course from 101 to 115. Course 101 should show a fill rate of 10.0% and the label Low Demand, course 102 should show 30.0% and Moderate Demand, and course 103 should show 75.0% and High Demand. Every course ID that does not exist should print "Course N not found" and the loop must continue instead of stopping. The three totals at the end must add up to the number of courses that were found. The edge case is a course whose max_students is 0 or NULL, which must show a fill rate of 0 and not cause a division error.

**B1.** The expected message is "2 enrollment(s) marked as Completed" followed by "Changes rolled back". The ungraded enrollment must not be touched, because the WHERE clause requires a score. To prove the ROLLBACK works, I counted `SELECT COUNT(*) FROM enrollments WHERE status = 'Completed';` before and after the block, and the number must be identical. The edge case is a database with no graded Mathematics enrollments, where the message must be "No enrollments updated".

**B2.** I ran this block twice. With course ID 999, which does not exist, the expected output is "No enrollment found for student 1050 in course 999". After changing the course ID to 105, where student 1050 is enrolled, the expected output is "Enrollment removed". After each run, the row count of `enrollments` must be unchanged because of the ROLLBACK. The comment at the end of the block also explains that SQL%ISOPEN is always FALSE for an implicit cursor.

**C1.** The expected output is two numbered lines, the student with GPA 3.8 first and the student with GPA 3.2 second, followed by "Total students: 2" and "Cohort average GPA: 3.50". The edge case is changing the date to one that has no students: the output must then be "No students in this cohort" and the average line must be skipped, otherwise the block would divide by zero.

**C2.** The expected output is "Before OPEN: cursor is CLOSED", "After OPEN: cursor is OPEN", then exactly five employees with the highest salary first, then "%ROWCOUNT after loop: 5", and finally "After CLOSE: cursor is CLOSED". The value 5 is correct even though the data has seven employees, because %ROWCOUNT counts the rows fetched so far and the loop exits at the fifth row.

**D1.** The block prints a roster for courses 101, 103 and 110. For each course, the expected number of students must match `SELECT COUNT(*) FROM enrollments WHERE course_id = 101;` and the same query for the other two. Students without a score must be printed as "Not graded", must appear after the graded students, and must not be included in the average. A course with no enrollments must print "No students enrolled".

**D2.** For the department with salaries 1000, 2000 and 3000, the average is 2000.00 and only the employee earning 3000 is listed, with "+1,000.00 above average". For the department where everybody earns the same, the output must be "No employees above the average", because nobody earns strictly more than the average. For the department with no employees, the output must be "No staff in this department". The total at the end must equal the number of employee lines printed.

**E1.** I ran the block four times and changed `v_report` each time. With HONOURS, only students with a GPA of 3.7 or more are returned, highest first. With PROBATION, only students with a GPA below 3.0 are returned, lowest first. With NEW_INTAKE, only students who enrolled on or after 2024-09-01 are returned, newest first. With XYZ, the output is only "Unknown report type", and the block must not try to FETCH or CLOSE, because no cursor was opened. The last line of a valid run, "Rows returned", must equal the number of rows printed. I also tested the value ' honours ' in lowercase with spaces to confirm that UPPER and TRIM make the comparison case-insensitive.

**F1.** For the course with scores 90 and 70, the average is 80.00, the label is Satisfactory, and the below-average list contains only the student with 70. For the course with scores 95 and 90, the average is 92.50, the label is Strong, and the list is "None". For the course with no scores, the label is "No results yet", the Min/Max/Avg line is not printed and the list is "None". The summary at the end must show three courses processed, the course with the highest average, and the total number of below-average students (1 in this data).

**G1.** G1 has exactly the same structure as F1, so I repeated every F1 check and the output must match.

---

## 7. Problems you can face and how to fix them

**No output is shown.** The most common reason is that `SERVEROUTPUT` is off. Run `SET SERVEROUTPUT ON` before the blocks. In SQL Developer you must also open View > DBMS Output and add your connection.

**ORA-20000: ORU-10027: buffer overflow.** The default output buffer is small and the F1/G1 reports print a lot of text. Run `SET SERVEROUTPUT ON SIZE UNLIMITED` before them.

**ORA-00942: table or view does not exist.** You are connected to the wrong schema, or a table has a different name. Check the connection and use `DESCRIBE`. If the tables belong to another user, prefix them, for example `hr.students`.

**ORA-00904: invalid identifier, or PLS-00201: identifier must be declared.** A column name in the script does not match your table, for example `score` versus `grade_score`, or `course_name` versus `title`. Compare the script with the `DESCRIBE` output and rename the column.

**ORA-01403: no data found.** A `SELECT INTO` returned no rows. In A2 this is handled by the inner exception block. If it happens elsewhere, the ID does not exist, so use an existing one.

**ORA-01422: exact fetch returns more than one row.** A `SELECT INTO` returned several rows, usually because the WHERE condition is too weak. Make the condition more specific.

**ORA-02290: check constraint violated, in B1.** The `status` column may only accept certain values, and 'Completed' might not be one of them. Check the constraint with `SELECT search_condition FROM user_constraints WHERE table_name = 'ENROLLMENTS';` and use an allowed value.

**ORA-06511: PL/SQL: cursor already open.** An earlier run stopped with an error before `CLOSE` ran, and you ran the block again in the same session. A new run of an anonymous block normally starts clean, but if it persists, reconnect the session.

**ORA-01476: divisor is equal to zero.** This appears if the zero-guard is removed in A2, C1, D1 or F1. Keep the CASE or IF checks that test the count or the maximum before dividing.

**ORA-01722: invalid number.** This can happen when a numeric column contains text. Check the data types with `DESCRIBE`.

**PLS-00103: encountered the symbol ... when expecting one of the following.** A `;`, `END IF;`, `END LOOP;` or the closing `/` is missing. Count that every IF has an END IF and every LOOP has an END LOOP.

**A block runs but SQL*Plus shows a strange error after a blank line.** SQL*Plus can treat a blank line inside a SQL statement as the end of the statement. Run `SET SQLBLANKLINES ON`, or remove blank lines inside the query.

**The same result is printed again after pressing run twice.** B1 and B2 roll back, so they can be run repeatedly with the same result. If you removed the ROLLBACK, the second run gives different numbers, because the data was already changed.

**Names print as one blank value.** If `first_name` or `last_name` is NULL, the `||` concatenation prints only the other part. Use `NVL(first_name, '')` if your data has missing names.

---

## 8. Known limitations in my code

In F1 and G1, the last summary line uses `NVL(v_best_code || ' (' || ... || ')', 'n/a')`. It will not print `n/a` when there is no graded course, because joining NULL values with `||` gives a text value and not NULL, so the output would be an empty `()`. A more correct version is `CASE WHEN v_best_code IS NULL THEN 'n/a' ELSE v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')' END`.

In B2, the course 105 test only works if student 1050 really is enrolled in that course. If not, change the two values to a real pair from your data.

G1 currently has the same code as F1, so if the assignment expects something different for G1, that block must be replaced.


