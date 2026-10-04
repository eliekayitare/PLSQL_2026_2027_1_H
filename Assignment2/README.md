# PL/SQL Programming Assignment

**Student:** Ange Monia Ikirezi
**Student ID:** 20251SEN323
**Course:** Database Development with PL/SQL (INSY 8311)

## What is in this submission

- `Assignment2_Ange_Monia_Ikirezi.sql` has all my queries and PL/SQL blocks, from Task A1 to Task G1. Every block starts with a comment header and has short comments explaining the code.
- `Assignment2_Report_Ange_Monia_Ikirezi.pdf` has every query and block with a screenshot of its output.
- `README.md` is this file.

## How to run the file

1. Open the `.sql` file in your Oracle SQL client (for example SQL Developer or SQL*Plus).
2. Run the blocks from top to bottom. `SET SERVEROUTPUT ON;` is in Task B1, so run it once per session before any block that prints.
3. Each PL/SQL block ends with `/`, which tells the client to run it.

## My approach

I read each question carefully, picked out exactly what it asked for, and made sure the code matched each requirement before moving on. That is why my comments say what each line was asked for.

**Section A: SQL recap.** For A1(a) I used a `LEFT JOIN` from DEPARTMENTS to EMPLOYEES so that departments with no employees still show up. `COALESCE` turns the empty results into 0. The number of courses comes from a correlated subquery, as the question asked. For A1(b) I used `GROUP BY` to add up the salaries for each department and `HAVING` to keep only the departments that were over budget.

**Section B: variables.** In B1 I declared the four variables and printed them, turning the BOOLEAN into text with a `CASE` because `DBMS_OUTPUT` cannot print a BOOLEAN. In B2 I used `%TYPE` with `SELECT INTO`, and in B3 I used `%ROWTYPE` to hold a whole employee row. I used `TRUNC(MONTHS_BETWEEN(...) / 12)` to count only complete years.

**Section C: IF / ELSIF / ELSE.** I wrote the conditions so that only one message prints each time. I used `IS NULL` and `IS NOT NULL` for commission, because `= NULL` never works. In C2 I checked the "FULL" case first and worked downwards, so every border value belongs to exactly one group. In C3 the cohort note is a separate `IF`, as the question asked.

**Section D: CASE.** D1 and D3 use searched `CASE` (each `WHEN` has its own condition), and D2 uses a simple `CASE` (one value compared for equality). In D1 the NULL check comes first so a missing score does not turn into an F. In D3 I used `LIKE '%Engineer%'` for titles that "contain" a word.

**Section E: loops.** E1 uses a basic `LOOP` with `EXIT WHEN`, placed after the totals are updated so the last course is still counted. E2 uses an explicit cursor with a `WHILE` loop, fetching once before the loop and again at the end of each pass. E3 uses a numeric `FOR` loop, and an inner block that skips student IDs that do not exist.

**Section F: combined report.** F1 puts everything together in one block, in the four steps from the question. I stated my pay grade ranges in a comment, as required.

**Section G: plain SQL.** G1 gives the same figures as E2 using one query. `COUNT(CASE WHEN ...)` counts the high and low earners, and `KEEP (DENSE_RANK FIRST ...)` finds the highest-paid employee.

## Why joining EMPLOYEES and COURSES to DEPARTMENTS together gives wrong counts

If I join both tables to DEPARTMENTS in one query, every employee in a department gets paired with every course of that department. For example, a department with 5 employees and 3 courses would produce 15 rows. Then `COUNT` is too big and each salary is added once for every course. Counting the courses in a separate subquery keeps the two counts apart, so both numbers come out right.

## How I tested my code

I tested my code by running each SQL query and PL/SQL block in Oracle SQL Developer to check if it worked correctly. I also checked the output against the requirements of each question to make sure the results were correct. Whenever I noticed an error I reviewed my code, made the necessary changes and ran it again until I got the expected output.
## Challenges I faced

One of the main challenges I faced was understanding how to use different PL/SQL concepts, especially loops, conditions, CASE statements and variables. Sometimes I also experienced syntax errors and it took me some time to identify where the problem was. Some tasks required me to think carefully about how to organize the code so that it could produce the correct results. However, through practice and reviewing my mistakes I was able to solve most of these challenges.

## What I learned

Through this assignment, I gained a better understanding of SQL and PL/SQL and how they are used to work with databases. I learned how to declare variables, retrieve information from tables, use conditions to make decisions and apply different types of loops to process records. I also understood the difference between using a simple SQL query and PL/SQL when solving database problems. Most importantly, I learned that making mistakes and correcting them is part of improving my programming skills.