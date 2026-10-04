# Assignment 2: PL/SQL Fundamentals

**Student:** Mugisha Adore Christian  
**Student ID:** 28859  
**Course:** INSY 8311 - Database Development with PL/SQL

## 1. Overview

This assignment applies SQL and PL/SQL to the university database. It covers
queries, variables, conditions, `CASE`, loops, aggregate functions, and
formatted output.

## 2. How to Get the Same Results

1. Connect to the provided Oracle database using SQL Developer or SQL*Plus.
2. Make sure the tables and records for `DEPARTMENTS`, `EMPLOYEES`, `COURSES`,
   `STUDENTS`, and `ENROLLMENTS` are loaded correctly.
3. Enable PL/SQL output:

   ```sql
   SET SERVEROUTPUT ON;
   ```

4. Run
   [28859_christian_mugisha_assignment.sql](./28859_christian_mugisha_assignment.sql)
   from top to bottom.
5. Run Task A1 directly as SQL. Run the PL/SQL tasks as complete blocks,
   including the `/` after each `END;`.
6. Compare the printed totals and messages with the output requirements.

The employee and student names are built with `first_name || ' ' ||
last_name` because the tables store the names in separate columns.

## 3. Approach Used for Each Question

### A1: SQL Recap

- **A1(a):** Used `DEPARTMENTS` as the main table and a `LEFT JOIN` so
  departments without employees are also shown. Used `COUNT`, `SUM`, `AVG`,
  `NVL`, `ROUND`, `GROUP BY`, `ORDER BY`, and a correlated course-count
  subquery.
- **A1(b):** Grouped employees by department, calculated the salary bill,
  compared it with the budget, and used `HAVING` to show only departments
  that are over budget.

### B1: Variables and `DBMS_OUTPUT`

Declared `VARCHAR2`, `NUMBER`, `DATE`, and `BOOLEAN` variables, assigned
sample course values, used `IF/ELSE` to decide whether the course is heavy,
and printed the results with `DBMS_OUTPUT.PUT_LINE`.

### B2: Variables Using `%TYPE`

Declared variables using the data types of columns in `COURSES`. Used
`SELECT INTO` to retrieve course 110, displayed the values, and used `IF` to
check whether the maximum number of students is 25 or less.

### B3: Variables Using `%ROWTYPE`

Used `employees%ROWTYPE` to store the complete record for employee 22.
Calculated complete service years with `MONTHS_BETWEEN` and `TRUNC`, extracted
the hire year, and printed the employee details.

### C1: Employee Commission Checker

Fetched employee 1 into a `%ROWTYPE` variable. Used `NVL` to treat a missing
commission as zero, calculated potential earnings, and used
`IF/ELSIF/ELSE` to classify the employee by commission and salary.

### C2: Course Availability Check

Fetched course 103 and counted its enrollments with `COUNT(*)`. Compared the
enrollment with 50%, 80%, and full capacity using `IF/ELSIF/ELSE`, then
printed the availability status.

### C3: Student Age Check

Fetched student 1020, calculated complete age using `MONTHS_BETWEEN` and
`TRUNC`, used conditions to assign an age category, and checked whether the
student joined in 2023.

### D1: Score to Grade Conversion

Fetched the score and stored grade for enrollment 5. Used a searched `CASE`
to calculate the letter grade, handled a `NULL` score, and compared the
calculated grade with the stored grade.

### D2: Department Building Codes

Fetched the Computer Science department. Used a simple `CASE` to select its
building code and a searched `CASE` to classify the budget as well funded,
adequately funded, or underfunded.

### D3: Job Title Rank

Fetched employee 14. Used searched `CASE`, `UPPER`, and `LIKE` to assign a
rank based on the job title, then used `IF` to check promotion eligibility
from the rank and salary.

### E1: Basic `LOOP` Tuition Calculator

Started at course 101 and used a basic `LOOP` to add course credits and
calculate tuition. `EXIT WHEN` stops the loop at 15 or more credits, after
which the total and average tuition are printed.

### E2: `WHILE` Loop Salary Report

Found the minimum and maximum employee IDs in Computer Science and processed
the range with a `WHILE` loop. Each matching employee contributes to the
salary total, high-earner count, low-earner count, and highest-paid employee.
The full name is created from `first_name` and `last_name`. Missing IDs are
handled with `NO_DATA_FOUND`, and the final report is printed.

### E3: `FOR` Loop Academic Performance Table

Used a `FOR` loop for student IDs 1001 through 1010. Retrieved each GPA,
counted enrollments, assigned performance and course-load labels with
`CASE`, printed each student, and counted every performance category.

### F1: Combined Employee Profile

Fetched employee 5 and combined several techniques: service-year
calculation, service classification, salary pay grades, raise recommendation,
and a `FOR` query over department colleagues. The report includes the
employee profile, salary analysis, highest department salary, and colleagues
earning more.

### G1: Computer Science Salary Report

Filtered employees to Computer Science and used aggregate functions for the
employee count, salary total, average, high earners, and low earners.
`KEEP` with `DENSE_RANK FIRST` identifies the name of the highest-paid
employee.

## 4. Lessons Learned

- SQL aggregate queries need correct `GROUP BY`, `HAVING`, joins, and
  `NULL` handling.
- PL/SQL variables can use `%TYPE` and `%ROWTYPE` to match table structures.
- `IF`, `CASE`, and loops allow database results to be processed step by
  step.
- `DBMS_OUTPUT.PUT_LINE` is useful for checking results while developing but I need to remember to use `SET SERVEROUTPUT ON`
  PL/SQL.
- Names must be built from the actual database columns instead of assuming a
  `full_name` column exists.
  I had this question when it came to fullname variables.

## 5. Challenges

The main challenge was writing the SQL queries because they were more complex
than those in the previous assignment. Joins, grouped totals, correlated
subqueries, and aggregate conditions required careful testing.

Many problems came from incorrect records in the database. For example,
`Computer Science` was sometimes spelled incorrectly or appeared with the
wrong number of records. I checked the stored values and corrected the
queries and data assumptions before comparing the totals.


