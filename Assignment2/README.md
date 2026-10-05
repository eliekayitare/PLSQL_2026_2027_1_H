 # Assignment 2: PL/SQL Fundamentals
Name: Bisage Annah Melissa 
 ID: 29800



A1
a.
Approach

-Displayed the department name, location, number of employees, total salary bill, average salary and the number of courses the department offers.
-Used LEFT JOIN to keep every department in the display.

Lessons

-Understood the importance of using NVL and COUNT. COUNT(e.employee_id) returns 0 for a department with no employees, while COUNT(*) would wrongly return 1.

-Placement of AS (alias).

Challenges

-Got ORA-00904 (invalid identifier) because I used department_id, which is not in the database. I checked the real columns by selecting all from departments.
b.
Approach

-Used INNER JOIN to return rows that match in both departments and employees.
-Used GROUP BY and HAVING to return the exact values the question demanded, because WHERE cannot filter on aggregates like SUM.

Lessons

-Better understanding of INNER JOIN and that it works the same as JOIN.
-GROUP BY and HAVING work together. WHERE filters rows before grouping, HAVING filters the groups afterwards.
Challenges

-Oracle does not allow the alias total_salary_bill in HAVING, so I had to repeat SUM(e.salary). Every non-aggregated column also had to be listed in GROUP BY.

B1.
Approach

-Declared variables with data types and used TO_CHAR to format the date.
-Used CASE to convert the BOOLEAN to text.

Lessons

-Proper conversion of BOOLEAN to text, because DBMS_OUTPUT cannot print a BOOLEAN directly.
-Declaration syntax of variables in PL/SQL.

Challenges

-Printing the BOOLEAN directly caused an error, so I wrapped it in a CASE expression that returns 'TRUE' or 'FALSE'.

B2.

Approach

-Declared variables with %TYPE and used SELECT INTO to fetch the course name, instructor, credits and max_students for course_id 110.

-Added an IF to warn "Limited seats available!" when max students is 25 or fewer.

Lessons

-%TYPE copies the column's data type, so the variable stays correct even if the table changes.

Challenges

-Got ORA-00904 because of a wrong column name. I wrote v_instructors instead of v_instructor.


B3.
Approach

-Declared a variable with %ROWTYPE.
-Fetched the full row for employee_id = 22 (Amy, Full Professor).
-Displayed the full name, department, salary, hire year and years at the university.

Lessons

-Use of EXTRACT to get the year from a date.
-%ROWTYPE holds a whole row, and fields are read with dot notation such as v_emp.salary.

Challenges

-The record must be filled with SELECT * so the columns match the %ROWTYPE structure exactly.

C1.
Approach

-Used IF / ELSIF / ELSE to test the NULL and NOT NULL commission together with the salary.
-Fetched employee 1 (John Manager) and printed exactly one message.

Lessons

-NULL must be tested with IS NULL or IS NOT NULL, never = NULL.
-NVL treats a NULL commission as 0 when calculating total earnings.


Challenges

-Ordering the branches so that only one message prints for each combination of commission and salary.

C2.
Approach

-Declared variables with %TYPE.
-Fetched course 103.
-Counted enrolled students using COUNT(*).
-Checked availability against capacity (50%, 80% and 100%).

Lessons

-Use of COUNT(*) with SELECT INTO inside PL/SQL.

Challenges

-Getting the boundary cases right, such as exactly 50%, 80% and 100% of capacity.


C3.
Approach

-Declared variables with %TYPE.
-Fetched student 1020 (Tom Clark).
-Calculated the age and checked the age category using IF.

Lessons

-Calculating age with MONTHS_BETWEEN and TRUNC.
-Use a separate IF block when a second, independent decision is needed.

Challenges

-The cohort check had to be its own IF, because adding it to the age ELSIF chain would stop it from running.

D1.
Approach

-Fetched the score and stored grade for enrollment 5.
-Used a searched CASE to convert the score to a letter grade.
-Compared the computed grade with the stored grade.

Lessons

-Handled NULL scores with NVL(TO_CHAR(...)) so the output does not break.

Challenges

-The NULL check had to come first in the CASE, or a NULL score would fall through to the wrong branch.
-A CASE statement needs END CASE; and raises an error if no branch matches and there is no ELSE.

D2.
Approach

-Fetched the Computer Science row.
-Used a simple CASE on department_name for the building code.
-Used a CASE expression in the assignment for the budget status (Well Funded, Adequately Funded, Underfunded).

Lessons

-A simple CASE compares one value against fixed options, while a searched CASE tests conditions.
-A CASE can be used as a statement or as an expression inside an assignment.
Challenges

-Setting the budget so they do not overlap or leave gaps.

D3.
Approach

-Fetched employee 14 (Nina).
-Used CASE with LIKE to assign a rank number and rank title from the job title.
-Checked promotion eligibility: rank 1 or 2 with a salary under 100,000.

Lessons

-Using LIKE with % inside CASE to match job titles that contain a keyword.
-Combining CASE and IF with AND / OR.
Challenges
•	The order of the WHEN branches affects which one matches first, so the specific titles had to come before the LIKE patterns.


E1.
Approach

-Used a basic LOOP with EXIT WHEN to add courses until the total reached 15 credits.
-Calculated tuition at RWF 150,000 per credit using a CONSTANT, with a running total and average cost per credit.

Lesson

-Formatting numbers with TO_CHAR.

Challenges

-Guarding against division by zero when no credits were added.

E2.
Approach

-Used  WHILE loop over the Computer Science employees.
-Tracked the count, total salary, high earners (above 75k), low earners (below 65k) and the highest-paid employee.

Lessons

-The WHILE pattern needs one FETCH before the loop and another at the end of each iteration.

Challenges

-v_max_salary starts as NULL and is checked for NULL, so the first employee is always picked as the highest so far.

E3.

Approach

-Assigned a GPA label using CASE.
-Counted the students in each category and printed a summary.
-Used DESC first to check the column names.

Lessons

-FOR loop declares and increments its counter automatically.
-A nested BEGIN EXCEPTION block inside the loop lets one missing student be skipped without stopping the whole run.
Challenges

-IDs missing from the table raised NO_DATA_FOUND until I added the inner exception handler.

F1.
Approach

These commands produce an employee profile report for employee_id 5 (Tom Engineer). They combine the concepts from Sections B to E as namely: profile, salary analysis and department salary summary, all in one report.
Lessons

-Combination of CASE and IF conditions.
-Application of a loop, here a FOR loop over a query result.
-Using %ROWTYPE for the whole employee row.

Challenges
-The employee had to be excluded from their own colleague count and from the "colleagues earning more" count.

G.
Approach
A plain SQL command to return the same figures as the E2 report, which includes total employees, total salary bill, average salary, number of high earners, number of low earners, and the name and salary of the highest-paid employee in Computer Science.

Lessons
-Two different approaches can return the same answers, but one can be more practical than the other.
-Plain SQL is shorter and faster because the database does the work in one pass. PL/SQL with a cursor loop is better when there is step-by-step logic or formatted output.

Challenges
-Getting the highest-paid employee's name and salary in a single aggregate query without a subquery.


