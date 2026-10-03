# Assignment 2: SQL and PL/SQL

**Name:** ITURINDE Ange | **Student ID:** 20251SEN077 | **Database:** Oracle
**Script:** `20251SEN077_ange_iturinde_assignment2sql`

## About

I worked on a university database (`departments`, `employees`, `courses`, `students`, `enrollments`). The tasks go from SQL queries (A) to PL/SQL with variables (B), IF (C), CASE (D), loops (E), a combined report (F) and a pure SQL check (G). Run `SET SERVEROUTPUT ON` first so the messages show.

## Approach

**A: SQL queries**
- **A1(a):** `LEFT JOIN` so empty departments still appear, `NVL` to change `NULL` into 0, and a subquery for the number of courses.
- **A1(b):** `GROUP BY` with `HAVING`, because `WHERE` cannot check a `SUM`.

**B: Variables**
- **B1:** `DBMS_OUTPUT` cannot print a `BOOLEAN`, so I used a `CASE` to print TRUE or FALSE.
- **B2 and B3:** `%TYPE` and `%ROWTYPE` so the variables copy the table's types. Years worked = `TRUNC(MONTHS_BETWEEN / 12)`.

**C: IF / ELSIF / ELSE**
- **C1:** `IS NULL` instead of `= NULL`, and `NVL` so earnings do not become `NULL`.
- **C2:** `COUNT(*)` for enrollments, and I check FULL first and go downwards so ranges never overlap.
- **C3:** The joining-year message is in a separate `IF` because both messages must print.

**D: CASE**
- **D1:** Searched `CASE` for score ranges, with the `NULL` check first so a missing score is not graded as F.
- **D2:** Simple `CASE` for building codes and a `CASE` expression inside `PUT_LINE` for budget status.
- **D3:** Searched `CASE` with `=` and `LIKE` (a simple `CASE` cannot use `LIKE`).

**E: Loops**
- **E1:** Basic `LOOP` with `EXIT WHEN` at 15 credits, and the fee as a `CONSTANT`.
- **E2:** Cursor with `WHILE c_cs%FOUND`: `FETCH` once before the loop and again as the last line inside.
- **E3:** Numeric `FOR` loop because the range (1001 to 1010) is known, with counters for the summary.

**F1:** `%ROWTYPE` for the employee, `CASE` for pay grade, `IF` with `AND` for the raise rule, and a `FOR` loop over the department for colleague counts. Pay grades are my own choice: under 50,000 = 1, up to 64,999 = 2, up to 79,999 = 3, up to 94,999 = 4, above that = 5.

**G1:** `COUNT`, `SUM`, `AVG`, `COUNT(CASE ...)` for high and low earners, and `KEEP (DENSE_RANK LAST ORDER BY salary)` for the highest-paid name.

## Why joining employees and courses together gives wrong counts

Employees and courses are both linked to departments but not to each other. If I join both in one query, every employee gets matched with every course in the department. For example, 5 employees and 3 courses become 15 rows, so `COUNT` and `SUM` run on repeated rows and come out too big. That is why I counted courses with a subquery in A1(a).

## Comparing A1(a) with E2

Both report on Computer Science. A1(a) uses SQL (`LEFT JOIN`, `GROUP BY`, aggregates) while E2 adds up the figures row by row with a cursor and `WHILE` loop. The employee count, total salary bill and average salary should be the same in both, and G1 gives them a third time. All three gave the same result (15 employees, RWF 1,082,000 total, RWF 72,133.33 average), so my joins and my loop are both correct.

| Computer Science      | A1(a)       | E2         | G1       |
|-----------------------|-------------|------------|----------|
| Employees             | 15          | 15         | 15       |
| Total salary bill     |RWF 1,082,000|RWF 1,082,000| RWF 1,082,000 |
| Average salary        | RWF 72,133.33| RWF 72,133.33 | RWF 72,133.33 |

## Lessons learned

1. Joining two child tables at once repeats rows and gives wrong counts without any error.
2. `WHERE` filters rows before grouping, `HAVING` filters after, so anything checking `SUM`, `COUNT` or `AVG` goes in `HAVING`.
3. `NULL` fails every comparison and makes calculations `NULL`, so I use `IS NULL`, check it first, and use `NVL`.
4. In IF / ELSIF and `CASE` the first true condition wins, so the order matters.
5. Use separate `IF`s when more than one message must print.
6. `%TYPE` and `%ROWTYPE` keep variables in line with the table.
7. Pick the loop that fits: `LOOP` for unknown rounds, `WHILE` with a cursor to read all rows, `FOR` for a known range.
8. One aggregate query (G1) can replace a whole loop (E2) and is easier to check.

## Challenges faced

| Challenge | What went wrong | How I fixed it |
|-----------|-----------------|----------------|
| No printed output, only "successfully completed" | The lines were going to the Dbms Output panel, not Script Output | Ran the whole script with F5 and put `SET SERVEROUTPUT ON` at the top. It only needs to run once per session. I also closed the extra panel and tab so I only use two views. |
| B3: `PLS-00201: V_HIRE_DATE must be declared` | I used `v_hire_date`, a variable I never declared | Used `v_emp.hire_date`, because `v_emp` is `employees%ROWTYPE` and already holds every column |
| C2: `PLS-00201: COURSE.COURSE_NAME must be declared` | I wrote the wrong table name, `course` | Changed it to `courses` |
| C3: `PLS-00103: Encountered the symbol "THEN"` | A missing closing bracket in `IF (EXTRACT(YEAR FROM v_enr) = 2023 THEN` | Closed the bracket (or removed the outer one) |
| B1: output text did not match the sample | I printed `Semester start` but the sample says `Semester Start` | Fixed the wording, because the brief says to match the sample layout |

## Notes and how to run

- E1 only works because course ids 101 to 115 have no gaps, and the blocks use fixed ids with no exception handling, so a missing id raises `NO_DATA_FOUND`.
- F1 uses `SYSDATE`, so years of service depend on the day it runs.

To run: create and fill the tables, run `SET SERVEROUTPUT ON`, then run the script in SQL Developer or SQL*Plus (each PL/SQL block ends with `/`).
