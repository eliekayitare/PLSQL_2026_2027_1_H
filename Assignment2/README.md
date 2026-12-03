# Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)

**Student:** kibibi consolee | **ID:** 20251SEN208
**Course:** INSY 8311 - Database Development with PL/SQL, AUCA


## 1. Approach

I worked section by section, ran each block in SQL Developer with `SET SERVEROUTPUT ON`, and took a screenshot of each output for the PDF report. Every value that comes from a table column is declared with `%TYPE` or `%ROWTYPE`, and counts and totals come from SQL rather than being typed in.

| Section | What I did |
|---|---|
| **A1** | (a) `DEPARTMENTS LEFT JOIN EMPLOYEES` so departments without staff still show (English has 0 employees), `NVL` to show 0 instead of NULL, and a correlated subquery for the course count. (b) `GROUP BY ... HAVING SUM(salary) > budget`. |
| **B1-B3** | B1 declares the four variables directly and converts the BOOLEAN to text with `CASE` before printing. B2 uses `SELECT INTO` with `%TYPE`. B3 uses `employees%ROWTYPE` and `TRUNC(MONTHS_BETWEEN(...)/12)` for complete years. |
| **C1-C3** | `IF/ELSIF/ELSE` chains arranged so exactly one message prints. In C2 the tests run from lowest to highest occupancy so each `ELSIF` needs only one boundary. C3 has a second, separate `IF` for the cohort note. |
| **D1-D3** | A searched `CASE` for the score ranges (D1) and for the job titles with `LIKE` (D3), a simple `CASE` on `department_name` (D2), and a `CASE` expression inside `PUT_LINE` for the budget status. D1 tests for NULL first. |
| **E1** | A basic `LOOP` with `EXIT WHEN`. It starts at course 101 and moves to the next course_id until the credits reach 15 or more. |
| **E2** | An explicit cursor read with a `WHILE c_cs%FOUND` loop. There is a second `FETCH` at the end of the loop body. |
| **E3** | A numeric `FOR i IN 1001..1010` loop, two `CASE` expressions for the label and the load, and counters for each label. |
| **F1** | One block combining `%ROWTYPE`, `IF/ELSIF/ELSE`, `CASE` and a `FOR` loop over Tom's colleagues. My pay grade ranges are in a comment: grade 1 below 50,000; 2 is 50,000-64,999; 3 is 65,000-79,999; 4 is 80,000-94,999; 5 is 95,000 and above. |
| **G1** | One SQL query using conditional `COUNT(CASE ...)` and `KEEP (DENSE_RANK FIRST ORDER BY salary DESC)` to get the highest-paid name. |

## 2. A1: Why joining EMPLOYEES and COURSES to DEPARTMENTS gives wrong counts

EMPLOYEES and COURSES are both linked to DEPARTMENTS but not to each other. If both are joined in one query, every employee of a department is paired with every course of that department, so each employee row is repeated once per course. For example, a department with 15 employees and 3 courses would return 45 rows, and `COUNT` and `SUM` would be wrong. I avoided this by joining only EMPLOYEES and counting the courses in a correlated subquery.

## 3. How I tested

I ran each block and compared the output with the task requirements and with the data in the tables.

- **A1(a):** all 6 departments appear, including English with 0 employees, ordered by salary bill from highest to lowest. Computer Science: 15 employees, 1,082,000 total, 72,133.33 average (1,082,000 / 15 = 72,133.33). The `num_courses` column was cut off at the right edge of my screenshot because the line was too wide.
- **A1(b):** only Computer Science is over budget: budget 750,000, salary bill 1,082,000, so 332,000 over.
- **B1:** all four lines print. "Heavy Course" is TRUE because 4 credits is 3 or more.
- **B2:** Machine Learning, 4 credits, 20 seats, so "Limited seats available!" printed, which is correct since 20 is at most 25. The instructor name prints on two lines (see section 5).
- **B3:** Amy Professor, Computer Science, salary 102,000, hired in 2014, 12 complete years of service.
- **C1:** John Manager has a commission and a salary over 80,000, so only "High-value manager with commission" printed. Total potential earnings 89,250.00.
- **C2:** PL/SQL Programming has capacity 25 and 9 enrolled. 9 is below 12.5 (half of 25), so "Open, plenty of seats available" is correct.
- **C3:** Tom Clark is 22 years old, so "Traditional student age" printed. He joined in 2024, so the second `IF` printed "Joined in 2024".
- **D1:** score 80, stored grade B, computed grade B, "Grade match: YES". A score of 80 falls in the B range of 80 to 89.99.
- **D2:** Computer Science gets building code BLD-CS | ICT Wing. Its budget of 750,000 is above 600,000, so "Well Funded".
- **D3:** Nina is an Assistant Professor, rank 3 (Junior Academic), salary 88,000. She is "Not eligible for promotion yet" because the rule needs rank 2 or better.
- **E1:** five courses were added: 3, 4, 3, 4 and 3 credits. The loop stopped at 17 credits (2,550,000 RWF), because 14 credits was still below 15 and the next course pushed the total past it. 17 x 150,000 = 2,550,000, and the average per credit is 150,000.
- **E2:** 15 employees, 1,082,000 total, average 72,133.33, 5 high earners, 4 low earners, highest paid Amy Professor at 102,000.
- **E3:** 10 students printed. Label counts: Summa 1, Magna 2, Cum Laude 2, Satisfactory 3, Probation 2, which adds up to 10. Alice has the only "Full Load" and Jack the only "Under-enrolled".
- **F1:** Tom Engineer was hired on 15-SEP-19, so 7.2 years of service (Senior Staff). His salary of 80,000 gives pay grade 4. He has more than 3 years of service and a salary below 85,000, so "Raise recommended" with a proposed salary of 88,000. He has 14 colleagues (15 - 1), the department's highest salary is 102,000, and 2 colleagues earn more than him.
- **Cross-check of E2, G1 and A1(a):** the three agree. Computer Science shows 15 employees and 1,082,000 total in A1(a), and E2 and G1 report the same figures plus the same averages and earner counts.

## 4. Lessons learned

- `%TYPE` and `%ROWTYPE` keep variables in line with the table columns, so I do not have to guess data types.
- `SELECT INTO` must return exactly one row. Zero rows raises `NO_DATA_FOUND` and more than one raises `TOO_MANY_ROWS`, so it works well for lookups by ID.
- A simple `CASE` compares one expression with fixed values. A searched `CASE` accepts any condition, so I needed it for ranges, NULL checks and `LIKE`. A `CASE` statement runs actions and ends with `END CASE`, while a `CASE` expression returns a value.
- Comparisons with NULL are never true, so D1 checks for NULL first. `NVL` is needed for NULL commissions in C1.
- A basic `LOOP` needs an `EXIT WHEN`. A `WHILE` loop over a cursor needs a second `FETCH` at the end of its body, otherwise it never moves to the next row. A numeric `FOR` loop manages its own counter.
- The loop-exit rule decides the result. In E1 "15 credits or more" meant the loop ended at 17, not exactly 15.
- Many results that look like they need a loop (E2) can be written as one SQL query (G1).

## 5. Challenges faced

- **ORA-01481 in E3:** the block failed with "ORA-01481: invalid number format model" at line 45. My GPA format `'FM0.0D0'` mixed a literal decimal point with the `D` element, which Oracle does not accept. I changed it to `'FM0.00'` and the block ran.
- **GPA layout in E3:** with `'FM0.00'` the GPA prints as 3.80 where the task sample shows 3.8. The numbers and labels are correct, only the number of decimals differs from the sample layout.
- **Output cut off in screenshots:** in A1(a) the `num_courses` column was cut off, and in G1 the highest-salary column was cut off. Increasing the line size in SQL Developer fixes this.
- **Instructor name on two lines in B2:** the output shows "Dr." and "Thomas" on separate lines. The code only prints the column value, so the line break comes from how the name is stored in the data.
- **Early boundary mistakes to avoid:** in C2 the order of the `ELSIF` tests matters, and in E2 forgetting the second `FETCH` would make the loop run forever.

## 6. G1: SQL vs PL/SQL for the E2 report

| Figure | E2 (PL/SQL, WHILE loop) | G1 (plain SQL) |
|---|---|---|
| Total employees | 15 | 15 |
| Total salary bill | RWF 1,082,000 | 1,082,000 |
| Average salary | RWF 72,133.33 | 72,133.33 |
| High earners (>75k) | 5 | 5 |
| Low earners (<65k) | 4 | 4 |
| Highest paid | Amy Professor - RWF 102,000 | Amy Professor |

Both approaches return the same figures, and they also match the Computer Science row of A1(a). In practice I would use the single SQL query (G1). The database does all the work in one pass, so it is shorter, easier to read and usually faster, because there is no row-by-row fetching between the SQL and PL/SQL engines. The `WHILE` loop in E2 is useful for learning how cursors and counters work, and PL/SQL is the better choice when the work needs step-by-step logic, such as calling other procedures for each row, handling exceptions or writing results to other tables. For a simple report like this one, plain SQL is the better tool.