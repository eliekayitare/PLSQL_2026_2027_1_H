# Assignment 2: PL/SQL Fundamentals

**Student:** Mugisha Adore Christian
**Student ID:** 28859
**Course:** INSY 8311 - Database Development with PL/SQL

## 1. Introduction

This assignment contains my work from **Task A1 through Task B2**. The work covers SQL recap, PL/SQL variables, `DBMS_OUTPUT`, `%TYPE`, and `SELECT INTO`.

The work was tested using the Oracle database schema provided for the course. The SQL file should be executed in an Oracle SQL environment such as SQL Developer or SQL*Plus while connected to the correct database and schema.

## 2. How to Run the SQL File

Before running the PL/SQL blocks, I enabled `SERVEROUTPUT` so that messages produced using `DBMS_OUTPUT.PUT_LINE` could be displayed.

```sql
SET SERVEROUTPUT ON;
```

I then ran the SQL statements in the assignment file from top to bottom.

For **Task A1**, the two statements are normal SQL queries, so they can be executed directly.

For **Task B1** and **Task B2**, the code is written as PL/SQL anonymous blocks. Each block uses `DECLARE`, `BEGIN`, and `END`, followed by `/` to execute the block.

The B1 and B2 code is currently commented in the SQL file while I was working through and testing the assignment. To execute one of the blocks, I remove the `--` comment markers from the block, make sure `SET SERVEROUTPUT ON` is enabled, and execute the complete block.

The output from `DBMS_OUTPUT.PUT_LINE` should then appear in the DBMS Output or Script Output section of the Oracle tool being used.

## 3. Task A1: SQL Recap

### A1(a)

The first query retrieves information for every department.

I started with the `DEPARTMENTS` table because every department needs to appear in the result, even when it has no employees. I therefore used a `LEFT JOIN` between `DEPARTMENTS` and `EMPLOYEES`.

I used:

* `COUNT(DISTINCT e.employee_id)` to count employees.
* `NVL(SUM(e.salary), 0)` to calculate the total salary bill and return `0` when there are no employees.
* `NVL(ROUND(AVG(e.salary), 2), 0)` to calculate the average salary rounded to two decimal places.
* A correlated subquery against `COURSES` to count how many courses belong to each department.
* `GROUP BY` to produce one result for each department.
* `ORDER BY total_salary_bill DESC` to show departments with the highest salary bill first.

The correlated subquery was used for the course count instead of joining both `EMPLOYEES` and `COURSES` at the same time. Joining both tables could create multiple combinations of employees and courses within the same department, which could cause employee counts and salary totals to be counted more than once.

### A1(b)

The second query calculates the total salary bill for every department and compares it with the department budget.

I used `GROUP BY` to calculate the salary total separately for each department.

I then used:

```sql
HAVING NVL(SUM(e.salary), 0) > d.budget
```

The `HAVING` clause filters the grouped results and keeps only departments where the total salary bill is greater than the budget.

The amount over budget is calculated using:

```sql
NVL(SUM(e.salary), 0) - d.budget
```

## 4. Task B1: Variables and DBMS_OUTPUT

For B1, I created an anonymous PL/SQL block.

I declared four variables:

* A `VARCHAR2` variable for the course name.
* A `NUMBER` variable for the number of credits.
* A `DATE` variable for the semester start date.
* A `BOOLEAN` variable for determining whether the course is heavy.

The course name and credits were initialized directly when the variables were declared.

The semester start date was created using `TO_DATE`.

The Boolean variable was determined using an `IF/ELSE` condition. If the number of credits was `3` or more, the course was considered heavy and the Boolean value was set to `TRUE`. Otherwise, it was set to `FALSE`.

Since `DBMS_OUTPUT.PUT_LINE` cannot directly display a PL/SQL Boolean value, I printed the text `TRUE` or `FALSE` from inside the conditional statement.

The output is displayed using `DBMS_OUTPUT.PUT_LINE`.

## 5. Task B2: Variables Using %TYPE

For B2, I used `%TYPE` variables.

The variables were declared based on the corresponding columns in the `COURSES` table:

```sql
v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
```

Using `%TYPE` means that the variables use the same data type as their corresponding database columns instead of manually choosing the data types.

I then used `SELECT INTO` to retrieve the information for:

```sql
course_id = 110
```

The selected values were stored in the four PL/SQL variables.

After retrieving the values, I used `DBMS_OUTPUT.PUT_LINE` to display:

* Course name
* Instructor
* Credits
* Maximum number of students

Finally, I used an `IF` statement to check the maximum number of students. If `max_students` is less than or equal to `25`, the program prints:

```text
Limited seats available!
```

## 6. Lessons Learned

Through this work, I learned how SQL and PL/SQL work together. Task A1 helped me practice `GROUP BY`, aggregate functions, `HAVING`, `ORDER BY`, `LEFT JOIN`, and correlated subqueries.

I also learned how to create PL/SQL anonymous blocks and declare variables. In B1, I practiced initializing variables and using conditions with PL/SQL.

In B2, I learned the purpose of `%TYPE` and how it can be used to make a PL/SQL variable use the same data type as a database column. I also practiced using `SELECT INTO` to retrieve database values and store them in PL/SQL variables.

I also learned that `SET SERVEROUTPUT ON` is necessary when I want to see output produced by `DBMS_OUTPUT.PUT_LINE`.

## 7. Challenges Faced

One of the main challenges was that I initially did not have the correct data in my database. This affected Task A1(a), where **Computer Science appeared twice** in the result.

I had to investigate the database data and make sure I was working with the correct data so that the query produced the expected department results.

Another challenge was getting `SERVEROUTPUT` enabled. At first, the PL/SQL code could execute without showing the messages from `DBMS_OUTPUT.PUT_LINE`. I learned that I needed to run:

```sql
SET SERVEROUTPUT ON;
```

before testing the PL/SQL blocks.

This helped me understand the difference between executing a PL/SQL block and actually displaying the output generated by that block.

## 8. Current Progress

The SQL file currently contains my completed work from **Task A1 through Task B2**.

The work after B2 has not been completed or included yet.
