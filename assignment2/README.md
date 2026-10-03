# Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)

**Course:** INSY 8311, Database Development with PL/SQL
**University:** Adventist University of Central Africa (AUCA), Department of Information Technology
**Student:** KARURANGA Christian
**Student ID:** 27839

---

## 1. What is in this submission

| File | What it is |
|------|------------|
| `27839_KARURANGA_Christian_assignment2.pdf` | The report. For every task it has the question, an output screenshot, a plain English explanation and the code. |
| `27839_KARURANGA_Christian_assignment2.sql` | All the SQL and PL/SQL code in one script. |
| `README.md` | This file. It explains the work in simple words. |

---

## 2. How to run the code

1. Open **Oracle SQL Developer** and connect to the database.
2. Make sure the tables from Assignment 1 exist: `DEPARTMENTS`, `EMPLOYEES`, `COURSES`, `STUDENTS`, `ENROLLMENTS`.
3. Turn on output so you can see the messages:
   ```sql
   SET SERVEROUTPUT ON;
   ```
4. Open the `.sql` file and run each block with **Run Script (F5)**.
5. Each PL/SQL block ends with `/`. Run one block at a time to see its own output.

---

## 3. What each section does

### Section A: SQL Recap
- **A1(a)** Shows every department with its location, number of employees, total salary bill, average salary and number of courses.
  - It uses a `LEFT JOIN`, so departments with no employees still show up (for example English shows 0).
  - A correlated subquery counts the courses.
  - Results are sorted by total salary bill, highest first.
- **A1(b)** Uses `GROUP BY` and `HAVING` to show only departments whose salary bill is **more than** their budget. Only **Computer Science** is over budget (by 397,000).

**Why joining EMPLOYEES and COURSES to DEPARTMENTS in one query gives wrong counts**

When both tables are joined to the same department, every employee is matched with every course, so the rows multiply (employees × courses). Computer Science has 16 employees and 10 courses, so the query would make 160 rows, and `COUNT` and `SUM` would be repeated 10 times. That is why I joined only `EMPLOYEES` and counted the courses in a separate subquery.

**Check for Task E2:** the Computer Science row of A1(a) is 16 employees, 1,147,000 total salary, 71,687.50 average. The E2 report gives the same numbers.

### Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
- **B1** Four variables (text, number, date, boolean). The boolean is turned into text with `CASE` so it can be printed.
- **B2** Gets course 110 (Machine Learning) with `%TYPE` variables. It has 20 seats, so it prints *Limited seats available!*
- **B3** Gets employee 22 (Amy) into an `employees%ROWTYPE` variable. It prints her name, department, salary, hire year (2014) and complete years worked.

### Section C: IF / ELSIF / ELSE
- **C1** Employee 1 (John Manager) is a *High-value manager with commission*. Total potential earnings: 89,250.00.
- **C2** Course 103 (PL/SQL Programming) has 10 students out of 25, so it is *Open, plenty of seats available*.
- **C3** Student 1020 (Tom Clark) is 22, so *Traditional student age*. He joined in 2024.

### Section D: CASE
- **D1** Turns the score of enrollment 5 into a letter grade and compares it with the stored grade. Result: *Grade match: YES*.
- **D2** Computer Science gets building code `BLD-CS | ICT Wing`. Its budget of 750,000 is *Well Funded*.
- **D3** Employee 14 (Nina, Assistant Professor) is Rank 3, *Junior Academic*, so *Not eligible for promotion yet*.

### Section E: Loops
- **E1 (basic LOOP)** Adds courses from ID 101 at RWF 150,000 per credit and stops at 15 credits or more. Final: **17 credits, RWF 2,550,000**, average RWF 150,000 per credit.
- **E2 (WHILE loop)** Computer Science salary report:

  | Figure | Value |
  |--------|-------|
  | Total employees | 16 |
  | Total salary bill | RWF 1,147,000 |
  | Average salary | RWF 71,687.50 |
  | High earners (over 75k) | 5 |
  | Low earners (under 65k) | 4 |
  | Highest paid | Amy Professor, RWF 102,000 |

- **E3 (FOR loop)** Goes through student IDs 1001 to 1010. For each student it prints name, GPA, a performance label and a course load label. At the end it prints how many students were printed and the count for each label.

### Section F: Combined Challenge
- **F1** One block that builds an *Employee Profile Report* for employee 5 (Tom Engineer) in four steps:
  1. **Profile:** `%ROWTYPE`, years of service, service status (Probationary, Confirmed, Senior Staff).
  2. **Salary analysis:** pay grade 1 to 5 with `CASE`, and a raise check (more than 3 years and salary below 85,000 gives a 10% raise).
  3. **Department summary:** a `FOR` loop counts colleagues, finds the highest salary, and counts who earns more than Tom.
  4. **Report:** printed in the required layout with thousands separators.

  Pay grade ranges I designed:

  | Grade | Salary (RWF) |
  |-------|--------------|
  | 1 | below 40,000 |
  | 2 | 40,000 to 59,999 |
  | 3 | 60,000 to 79,999 |
  | 4 | 80,000 to 99,999 |
  | 5 | 100,000 and above |

- **F1 (extra)** A plain SQL query that uses `RANK()` to rank students by GPA inside each enrollment-date group. Students with the same GPA share the same rank.

### Section G: Plain SQL
- **G1** One query (using `WITH`) that gives the same figures as E2, with no loop. Both give 16, 1,147,000, 71,687.5, 5, 4 and Amy Professor.

**Which approach I would use in practice:** the plain SQL query. It is short, the database does all the work at once, it is easier to read and test, and it can be saved as a view. A PL/SQL loop reads rows one by one, needs more code and is slower on big tables. I would use PL/SQL loops only when the logic is too complex for one query, such as many steps, row-by-row actions or error handling.

---

## 4. Important notes

- **E3:** the loop variable is called `student_id`, which is also a column name. Inside the SQL, Oracle reads `student_id` as the column, not the loop number, so the output screenshot shows *Student not found* and 0 students printed. To fix it, rename the loop variable (for example `v_id`) and use `WHERE students.student_id = v_id` and `WHERE enrollments.student_id = v_id`. Then run the block again and replace the screenshot.
- **F1:** the PDF needs the output screenshot of the Employee Profile Report. Run the block with `SET SERVEROUTPUT ON` and paste the result.
- Currency: reports use **RWF**. Some earlier outputs (B3, C1, D3) show `$`. Change the format mask to `'FM999,999,990.00'` and add `RWF ` in front if you want them to match.
- The code uses `EXCEPTION WHEN NO_DATA_FOUND` so a missing row prints a clear message instead of a crash.

---

## 5. Skills practised

`%TYPE` and `%ROWTYPE` · `SELECT INTO` · `IF / ELSIF / ELSE` · simple and searched `CASE` · basic `LOOP`, `WHILE` and `FOR` loops · cursors and `BULK COLLECT` · `LEFT JOIN`, `GROUP BY`, `HAVING` · window function `RANK()` · `DBMS_OUTPUT` formatting with `TO_CHAR`.
