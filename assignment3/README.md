# Assignment 3: PL/SQL Fundamentals

**Student ID:** 28859 , 278359
**Course:** INSY 8311 - Database Development with PL/SQL

## 1. How to Get the Same Results

1. Connect to the provided Oracle database using SQL Developer or SQL*Plus.
2. Make sure the tables and records for `students`, `courses`, and `enrollments` are loaded correctly.
3. Enable PL/SQL output:

   ```sql
   SET SERVEROUTPUT ON;
   ```

4. Run [278359_28859_assignment.sql](./278359_28859_assignment.sql) from top to bottom.
5. Run Task A1 directly as SQL. Run the PL/SQL task as a complete block,
   including the `/` after `END;`.
6. Compare the printed totals and messages with the output requirements.

## 2. Approach Used for Each Question

### A1: Students with Average Score of 85 or Above

- Used `students` and `enrollments` with a join on `student_id`.
- Filtered out `NULL` scores with `WHERE e.score IS NOT NULL`.
- Used `COUNT`, `AVG`, `MAX`, and `ROUND` to calculate per-student results.
- Used `GROUP BY` to aggregate by each student.
- Used `HAVING AVG(e.score) >= 85` to keep only the required students.
- Used `RANK() OVER (ORDER BY AVG(e.score) DESC)` to rank them by average score.

### A2: Course Fill Rate Using a Numeric FOR Loop

- Used a numeric `FOR` loop for course IDs `101..115`.
- Used `SELECT ... INTO` to fetch each course's details into variables.
- Used `COUNT(*)` to count enrollments for the current course.
- Used `NVL(v_max_students, 0)` to avoid division by zero when capacity is missing.
- Used `CASE` to assign the `Low Demand`, `Moderate Demand`, or `High Demand` label.
- Used `IF / ELSIF / ELSE` to update the category counters.
- Printed each course result and the final total for each category with `DBMS_OUTPUT.PUT_LINE`.

### B1: SQL%ROWCOUNT and SQL%FOUND

- Used `UPDATE` to mark graded enrollments in Mathematics courses as `Completed`.
- Used a subquery on `courses` to identify the Mathematics department.
- Used `SQL%FOUND` to determine whether the update changed at least one row.
- Used `SQL%ROWCOUNT` to print the number of enrollments updated.
- Used `ROLLBACK` so the demonstration does not permanently change the data.

### B2: SQL%NOTFOUND

- Used `DELETE` with student and course variables to search for a specific enrollment.
- Used `SQL%NOTFOUND` to report when no matching enrollment was deleted.
- Ran the block with a missing course ID and a valid course ID.
- Used `ROLLBACK` to preserve the original enrollment data after each test.

### C1: Explicit Cursor with OPEN-FETCH-CLOSE

- Declared an explicit cursor for students enrolled on `2024-09-01`.
- Ordered the cohort by GPA from highest to lowest, with missing GPAs last.
- Used `OPEN`, `FETCH`, and `CLOSE` to process each cursor row manually.
- Used `%ROWTYPE` for a record containing the cursor's selected columns.
- Calculated and printed the total students and average cohort GPA.
- Closed the cursor in the exception handler before re-raising errors.

### C2: Cursor Attributes

- Declared an explicit cursor for employees ordered by salary descending.
- Used `%ISOPEN` to show the cursor state before opening, after opening, and after closing.
- Used `%ROWCOUNT` to print the number of fetched rows.
- Stopped fetching after the first five employees.
- Closed the cursor in the exception handler before re-raising errors.

### D1: Course Roster with a Parameterized Cursor

- Declared a parameterized cursor that receives a course ID.
- Used the cursor to print rosters for courses `101`, `103`, and `110`.
- Displayed scores and grades for graded students and a separate message for missing scores.
- Counted enrolled and graded students independently.
- Calculated the average using graded scores only and handled courses without graded students.

### D2: Staff Above Their Department Average

- Declared a cursor for all departments and a parameterized cursor for staff.
- Used the department name to match `departments` with the `employees.department` column.
- Used `AVG(salary)` and `COUNT(*)` to calculate each department's salary benchmark and staff total.
- Passed the department name and average salary to the staff cursor.
- Printed employees whose salary is above their department average.
- Reported departments with no salary data or no employees above the average.
- Calculated how much each listed employee exceeds the department average.
- Printed the total number of employees listed across all departments.

### E1: One SYS_REFCURSOR, Three Reports

- Used one `SYS_REFCURSOR` for the `HONOURS`, `PROBATION`, and `NEW_INTAKE` reports.
- Used conditional logic to open the cursor with the appropriate query.
- Kept the selected columns consistent so one `FETCH` loop could process every report.
- Printed each student's ID, name, GPA, enrollment date, and the total rows returned.
- Printed an error message for an unsupported report type.

### F1: Score Curve Using FOR UPDATE and WHERE CURRENT OF

- Declared a `FOR UPDATE` cursor for graded enrollments in course `101` with scores below `80`.
- Used `FOR UPDATE OF score, grade` to lock the selected columns while processing rows.
- Added `3` points to each selected score with `LEAST` to prevent scores from exceeding `100`.
- Used `CASE` to calculate the new letter grade from each curved score.
- Used `WHERE CURRENT OF` to update the row currently fetched by the cursor.
- Printed the original and updated score and grade for each student.
- Used `ROLLBACK` to undo the demonstration changes and release the row locks.

### G1: Computer Science Course Performance Report

- Declared an explicit outer cursor for courses in the Computer Science department.
- Used a parameterized inner cursor to retrieve each course's enrolled students and scores.
- Processed the outer cursor with `OPEN`, `FETCH`, and `CLOSE`.
- Counted enrolled students, graded students, and scores below the course average while fetching rows.
- Calculated each course's minimum, maximum, and average score without using an aggregate query.
- Classified courses as `Strong`, `Satisfactory`, `Needs Attention`, or `No results yet`.
- Performed a second cursor pass to print students whose scores were below their course average.
- Tracked the course with the highest average and the total below-average students across all courses.
- Closed the outer cursor in the exception handler before re-raising errors.

## 3. Lessons Learned

- SQL queries need correct joins, grouping, and filter placement.
- PL/SQL variables make it easier to store and process values one record at a time.
- `CASE` and `IF` are useful for classifying values into categories.
- `DBMS_OUTPUT.PUT_LINE` helps check output while developing PL/SQL code.
- `first_name || ' ' || last_name` is the correct way to build full names when the database stores them separately.