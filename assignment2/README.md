# Assignment 2: PL/SQL Fundamentals

**Student:** Nkurunziza Umberto Andy  
**Student ID:** 29815  
**Course:** INSY 8311 — Database Development with PL/SQL

## Assignment overview

This assignment combines SQL reporting with anonymous PL/SQL blocks. The SQL tasks summarize department staffing and budgets. The PL/SQL tasks demonstrate variables, row fetching, conditions, `CASE`, and loops. The bonus uses a window function, and the final SQL task checks the loop-based salary report against a set-based query.

## Approach

- **A1(a):** Start from `DEPARTMENTS` and use a `LEFT JOIN` to `EMPLOYEES` so departments without employees remain in the output. Aggregate the employee count and salaries, and use a correlated subquery to count courses by department.
- **A1(b):** Group employees by department, calculate the salary bill, and use `HAVING` to keep departments whose bill is greater than the budget.
- **B1–B3:** Declare variables with suitable types; fetch course columns with `%TYPE` and the employee row with `%ROWTYPE`. Print values with `DBMS_OUTPUT` and calculate completed years of service from the hire date.
- **C1–C3:** Use `IF`/`ELSIF` branches to check employee commission, course capacity, and student age. `NVL` handles a missing commission, and date functions calculate age and enrollment year.
- **D1–D3:** Use searched and simple `CASE` expressions for grade conversion, department building and funding labels, and job rank. Compare the calculated grade with the stored grade and apply the promotion rule.
- **E1–E3:** Use a basic `LOOP` to add courses until the credit target is reached, a `WHILE` loop to build a department salary report, and a numeric `FOR` loop to classify students and course loads.
- **F1:** Use `RANK()` partitioned by `enrollment_date` to rank students within each enrollment-date cohort.
- **G1:** Use one plain SQL query to calculate the Computer Science salary figures and highest-paid employee, then compare its result with E2.

## Lessons learned

Outer joins keep departments in a report even when they have no employees, and `COUNT(employee_id)` avoids counting the NULL placeholder row. Joining two one-to-many relationships at once can multiply rows and inflate counts and salary totals, so the course count is calculated separately in A1(a). SQL is concise for set-based summaries; PL/SQL is useful when the task requires step-by-step decisions, loops, or formatted output. `%TYPE` and `%ROWTYPE` help keep declared variables aligned with table definitions.

## Challenges and output notes

The provided assignment PDF shows the department summary and salary report, as well as examples of the PL/SQL output. It also documents missing-row results for some requested IDs, including course 110, course 103, student 1020, enrollment 5, and student 1010 in the academic performance loop. These results indicate that those rows were not available in the schema used for the captured run. Check that the correct schema and sample data are loaded, then rerun the affected blocks before treating their outputs as successful results. The PDF shows zero students printed by E3, so its displayed counts do not demonstrate the intended ten-student report.

For a reliable comparison, run E2 and G1 against the same database state. Their employee count, salary bill, average salary, high- and low-earner counts, and highest-paid employee should agree. The assignment PDF reports 16 Computer Science employees, a salary bill of RWF 1,147,000, an average salary of RWF 71,687.50, five high earners, four low earners, and Amy Professor as highest paid.

## Running the work in SQL Developer

1. Connect to the schema containing the assignment tables and sample data.
2. Enable the DBMS Output panel for that connection before running blocks that use `DBMS_OUTPUT.PUT_LINE`.
3. Run anonymous PL/SQL blocks as scripts so the `/` terminator is handled, then inspect the DBMS Output panel.
4. Run plain SQL statements and inspect the query result grid.
5. Compare E2 and G1, and capture screenshots of the actual results for the report.

## Submission reminder

Submit from the assignment's required branch. The assignment states that submissions outside the correct branch, including `main`, receive no credit. Confirm the exact branch name and submission method with the course instructions.
