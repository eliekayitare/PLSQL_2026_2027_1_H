# Assignment 2: PL/SQL Fundamentals

**Student:** Mugisha Adore Christian

**Student ID:** 28859

**Course:** INSY 8311 - Database Development with PL/SQL

## 1. Introduction

This assignment contains my work from **Task A1 through Task D3**. The work covers SQL recap, PL/SQL variables, `DBMS_OUTPUT`, `%TYPE`, `%ROWTYPE`, `SELECT INTO`, `IF/ELSIF/ELSE`, searched `CASE`, and simple `CASE` statements.

The work was tested using the Oracle database schema provided for the course. The SQL file should be executed in an Oracle SQL environment such as SQL Developer or SQL*Plus while connected to the correct database and schema.

## 2. How to Run the SQL File

Before running the PL/SQL blocks, I enabled `SERVEROUTPUT` so that messages produced using `DBMS_OUTPUT.PUT_LINE` could be displayed.

```sql
SET SERVEROUTPUT ON;
```

I then ran the SQL statements in the assignment file from top to bottom.

For **Task A1**, the two statements are normal SQL queries, so they can be executed directly.

For **Tasks B1 through D3**, the code is written as PL/SQL anonymous blocks. Each block uses `DECLARE`, `BEGIN`, and `END`, followed by `/` to execute the block.

The SQL file contains the code for each task in separate sections. Each section has a comment header identifying the task and explaining how the code was achieved.

When running the PL/SQL blocks, `SET SERVEROUTPUT ON` must be enabled so that the output from `DBMS_OUTPUT.PUT_LINE` can be displayed in the DBMS Output or Script Output section of the Oracle tool.

I can run the whole SQL file from top to bottom, or run each task separately while testing it.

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

The semester start date was initialized using the required date value.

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

## 6. Task B3: Variables Using %ROWTYPE

For B3, I used `%ROWTYPE` to create a variable capable of holding the complete row from the `EMPLOYEES` table.

I used `SELECT INTO` to fetch employee ID `22` and store the complete employee record in the `%ROWTYPE` variable.

I then accessed the required fields from the variable to display:

* The employee's full name
* Department
* Salary
* Hire year

For the hire year, I used:

```sql
EXTRACT(YEAR FROM v_employee.hire_date)
```

I also calculated the number of complete years the employee has worked at the university using:

```sql
TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12)
```

The results were displayed using `DBMS_OUTPUT.PUT_LINE`.

## 7. Task C1: Employee Commission Checker

For C1, I used `SELECT INTO` to fetch employee ID `1` from the `EMPLOYEES` table.

I stored the employee information in a `%ROWTYPE` variable so that I could access the employee's salary and commission percentage.

I then used `IF/ELSIF/ELSE` to check the four conditions given in the question.

The conditions check whether:

* The employee has a commission and earns more than `80,000`.
* The employee has a commission and earns `80,000` or less.
* The employee does not have a commission and earns more than `90,000`.
* None of the previous conditions apply.

I also calculated the employee's total potential earnings using:

```sql
salary + (salary * NVL(commission_pct, 0))
```

I used `NVL` so that a `NULL` commission is treated as zero.

The selected message and total potential earnings are printed using `DBMS_OUTPUT.PUT_LINE`.

## 8. Task C2: Course Availability Check

For C2, I fetched course ID `103` from the `COURSES` table using `SELECT INTO`.

I then used another `SELECT INTO` with `COUNT(*)` to count the students enrolled in course ID `103` from the `ENROLLMENTS` table.

I compared the current enrollment with the course's maximum capacity using `IF/ELSIF/ELSE`.

The conditions determine whether the course is:

* `Open, plenty of seats available`
* `Filling up, limited seats`
* `Almost full, enroll soon`
* `FULL, enrollment closed`

Finally, I printed the course name, maximum capacity, current enrollment, and availability status using `DBMS_OUTPUT.PUT_LINE`.

## 9. Task C3: Student Age Check

For C3, I fetched student ID `1020` from the `STUDENTS` table using `SELECT INTO`.

I calculated the student's age in complete years using:

```sql
TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12)
```

I then used `IF/ELSIF/ELSE` to determine the student's age category.

If the student is under `18`, the program prints:

```text
Minor student, parental consent required
```

If the student is between `18` and `25`, it prints:

```text
Traditional student age
```

Otherwise, it prints:

```text
Mature student, eligible for the evening program
```

I also used a separate `IF` statement to check the student's enrollment year.

If the enrollment year is `2023`, the program prints:

```text
First-year cohort (2023)
```

Otherwise, it prints the year the student joined.

## 10. Task D1: Score to Grade Conversion

For D1, I fetched the score and stored grade for enrollment ID `5`.

I declared the variables using `%TYPE` so that they use the same data types as the corresponding columns in the `ENROLLMENTS` table.

I then used a searched `CASE` statement to convert the score into a letter grade.

The conditions are:

* `90` and above gives `A`.
* `80` to `89.99` gives `B`.
* `70` to `79.99` gives `C`.
* `60` to `69.99` gives `D`.
* Below `60` gives `F`.
* A `NULL` score gives `Not yet graded`.

After calculating the grade, I compared it with the stored grade.

If both grades are the same, the program prints:

```text
Grade match: YES
```

Otherwise, it prints:

```text
Grade match: NO
```

and includes the stored and computed grades.

## 11. Task D2: Department Building Codes

For D2, I fetched the Computer Science department from the `DEPARTMENTS` table.

I used a simple `CASE` statement based on `department_name` to assign the required building code.

The building codes are assigned according to the department name. If the department does not match one of the specified departments, the general building code is used.

I then used another `CASE` expression to determine the department's budget status.

The conditions are:

* Budget above `600,000`: `Well Funded`
* Budget from `400,000` to `600,000`: `Adequately Funded`
* Budget below `400,000`: `Underfunded`

The department name, building code, budget, and budget status are then displayed using `DBMS_OUTPUT.PUT_LINE`.

## 12. Task D3: Job Title Rank

For D3, I fetched employee ID `14` from the `EMPLOYEES` table using `SELECT INTO`.

I then used a searched `CASE` statement to assign a rank number and rank title based on the employee's job title.

The specified ranks are:

* `Full Professor`: Rank 1, `Senior Academic`
* `Associate Professor`: Rank 2, `Mid Academic`
* `Assistant Professor`: Rank 3, `Junior Academic`
* Job titles containing `Developer` or `Engineer`: Rank 4, `Technical Staff`
* Job titles containing `Admin` or `Coordinator`: Rank 5, `Administrative Staff`
* Any other title: Rank 6, `General Staff`

I used `LIKE` together with `UPPER()` to check whether a job title contains the required words.

After assigning the rank, I printed the employee's name, job title, rank number, rank title, and salary.

Finally, I used an `IF` statement to check the promotion condition.

If the employee has a rank of `2` or better and a salary below `100,000`, the program prints:

```text
Promotion eligible
```

Otherwise, it prints:

```text
Not eligible for promotion yet
```

## 13. Lessons Learned

Through this work, I learned how SQL and PL/SQL work together. Task A1 helped me practice `GROUP BY`, aggregate functions, `HAVING`, `ORDER BY`, `LEFT JOIN`, and correlated subqueries.

I learned how to create PL/SQL anonymous blocks and declare different types of variables. In B1, I practiced initializing variables and using conditions with PL/SQL.

In B2, I learned the purpose of `%TYPE` and how it can be used to make a PL/SQL variable use the same data type as a database column. I also practiced using `SELECT INTO` to retrieve database values and store them in PL/SQL variables.

In B3, I learned how `%ROWTYPE` can be used to store an entire row from a table and access individual columns through the variable.

In C1, C2, and C3, I practiced using `IF/ELSIF/ELSE` to make decisions based on database values.

In D1, I learned how to use a searched `CASE` statement to evaluate different conditions and produce a result. In D2, I practiced using a simple `CASE` statement with a specific column value. In D3, I practiced using a searched `CASE` statement with multiple conditions, including `LIKE`.

I also learned that `SET SERVEROUTPUT ON` is necessary when I want to see output produced by `DBMS_OUTPUT.PUT_LINE`.

## 14. Challenges Faced

One of the main challenges was that I initially did not have the correct data in my database. This affected Task A1(a), where **Computer Science appeared twice** in the result.

I had to investigate the database data and make sure I was working with the correct data so that the query produced the expected department results.

Another challenge was getting `SERVEROUTPUT` enabled. At first, the PL/SQL code could execute without showing the messages from `DBMS_OUTPUT.PUT_LINE`. I learned that I needed to run:

```sql
SET SERVEROUTPUT ON;
```

before testing the PL/SQL blocks.

As I progressed through the assignment, I also had to understand how the different PL/SQL constructs work together. For example, B3 required `%ROWTYPE`, while the tasks in Section C required retrieving database values and then using conditions on those values. Section D then required using both simple and searched `CASE` statements.

These tasks helped me understand that the PL/SQL block first retrieves or stores the required data and then uses variables, conditions, or `CASE` expressions to process that data.

## 15. Current Progress

The SQL file currently contains my completed work from **Task A1 through Task D3**.

The work included in the SQL file covers:

* Task A1: SQL Recap
|...
|...
|...
* Task D3: Job Title Rank

Tasks after D3 have not been included yet.
