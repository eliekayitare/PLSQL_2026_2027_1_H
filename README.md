# Assignment 3: Database Development with PL/SQL

**Done by:**
- NYIRIHIRWE Mike Oneal (20251SEN107)
- NKURUNZIZA Andy Umberto (29815)

**Submitted file:** `20251SEN107_29815_assignment3.pdf`
**Tool we used:** Oracle SQL Developer

---

## About this assignment

In this assignment we worked with a university database (students, courses, enrollments and employees). We wrote SQL queries and PL/SQL programs to get information out of the tables and show it in reports. The PDF has the code for each task and a screenshot of the result we got when we ran it.

## Tables we used

| Table | What it stores |
|-------|----------------|
| `students` | Student names, emails, GPA and the date they enrolled |
| `enrollments` | Which student is in which course, plus their score, grade and status |
| `courses` | Course code, name, department, instructor, credits and maximum students |
| `employees` | Staff names, salaries and departments |
| `departments` | Department names |

## What we did in each task

**A1: Ranking students.** We joined `students` and `enrollments`, grouped the scores by student and kept only students with an average of 85 or more (using `HAVING`). `RANK()` then ranks them from highest to lowest average. Students with the same average get the same rank. We got 28 students.

**A2: How busy each course is.** A loop checks courses 101 to 115. For each one we work out the fill rate (students enrolled divided by the maximum allowed) and label it Low (under 20%), Moderate (under 50%) or High Demand. Result: 11 Low, 4 Moderate, 0 High.

**B1: Updating with rollback.** We set the status of graded Mathematics enrollments to `Completed`. `SQL%ROWCOUNT` showed that 8 rows changed. Then we used `ROLLBACK` to undo it, so the data stayed the same.

**B2: Deleting with rollback.** We tried to delete one enrollment (student 1050, course 999). Nothing was found, so `SQL%NOTFOUND` printed a message. A comment in the code explains why `SQL%ISOPEN` is always `FALSE` for an implicit cursor: Oracle opens and closes it automatically.

**C1: Cursor for one cohort.** A cursor lists the students who enrolled on 2024-09-01, from the highest GPA to the lowest. It found 12 students with an average GPA of 3.71.

**C2: Cursor attributes.** A cursor reads employees from the highest salary down. We printed whether the cursor was open or closed before opening, after opening and after closing. We also printed `%ROWCOUNT`, which was 5 because we stopped after 5 rows.

**D1: Cursor with a parameter.** The cursor takes a course id and prints the class list with scores and grades. We ran it for courses 101, 103 and 110 and printed how many students each has, how many are graded and the average score.

**D2: Employees above the department average.** For each department we work out the average salary, then a cursor with two parameters lists the employees who earn more than that average. It listed 22 employees. English has no staff, so the program prints a message for it.

**E1: REF CURSOR report.** One program can run three different reports depending on the value of `v_report`:
- `HONOURS`: students with GPA 3.7 or more (17 rows in our run)
- `PROBATION`: students with GPA below 3.0
- `NEW_INTAKE`: students who enrolled on or after 2024-09-01

Any other value prints "Unknown report type".

**F1: Curving scores.** We used a `FOR UPDATE` cursor to add 3 points to scores below 80 in course 101 (never going above 100), with `WHERE CURRENT OF` to update the row being read. It curved 3 students (1008, 1040 and 1046) and then used `ROLLBACK`.

**G1: Computer Science course report.** Two cursors work together. For each Computer Science course we print the instructor, enrolled and graded counts, minimum, maximum and average score, a label, and the students below the average. The labels are:

| Course average | Label |
|----------------|-------|
| 85 or more | Strong |
| 75 up to 85 | Satisfactory |
| below 75 | Needs Attention |
| nobody graded yet | No results yet |

It processed 10 courses. The highest average was CS501 (93.75) and 26 students were below their course average.

## How to run the code

1. Open Oracle SQL Developer and connect to the database.
2. Open a SQL Worksheet.
3. Type `SET SERVEROUTPUT ON` so the printed messages show up.
4. Paste one task at a time and run it with **F5** (Run Script).
5. For E1, change `v_report` to try each report type.

B1, B2 and F1 end with `ROLLBACK`, so they do not change the real data.

## Interpretation

This assignment showed how SQL and PL/SQL work together to turn raw tables into useful reports. The main difficulties were combining tables with joins, summarising data with `GROUP BY`, `HAVING` and aggregate functions such as `COUNT`, `AVG` and `MAX`, ranking students by average score, and using variables declared with `%TYPE`, loops, conditions and cursors to process records one at a time. Cursor attributes (`%FOUND`, `%NOTFOUND`, `%ROWCOUNT` and `%ISOPEN`) and `NULL` values or missing records also needed careful handling. These problems were solved by reviewing each statement and testing different situations. In the end, explicit, parameterized and `REF` cursors proved effective for building reports, `ROLLBACK` allowed changes to be tested safely, and the overall result was stronger skills in writing clear code and checking that a program works as expected.
