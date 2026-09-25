# INSY 8311 Database Development with PL/SQL
## Assignment 1

## **Student:** Ange Monia Ikirezi (ID: 20251SEN323)
## **Tool used:** Oracle SQL Developer

---

## About this file

This is just a quick guide to how I ran my SQL queries for this assignment, in case
you (or whoever's grading it) wants to run them too. I worked with five tables
`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` and split
everything into six sections (A to F) that follow the order the assignment was given
in: filtering and sorting, aggregation, joins, subqueries, data manipulation and
views, and a bonus ranking question at the end.

---

## What is needed

 Oracle SQL Developer installed (or any other client that can connect to an Oracle
  database, I just used SQL Developer since that's what we've been using in class).
 A database connection where you can actually create, update, and delete data, not
  just read it.
 The schema/setup script that creates and fills the `STUDENTS`, `COURSES`,
  `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables. This has to run first, or
  none of my queries will have anything to work with.

---

## How I set it up

1. Opened SQL Developer and connected to my database with my usual credentials
   (username, password, host, port, and SID/service name).
2. Ran the schema/setup script first, before touching any of the assignment queries,
   so the tables and sample data were actually there.
3. Opened my SQL file with all the queries in a new SQL Worksheet.

---

## guidelines to help in running

1. Find the query you're looking for by its label, I commented each one with the
   section and question number (A1, B2, C3, etc.) so it's easy to match them back to
   the assignment.
2. To run one query on its own, highlight it and hit Ctrl+Enter (Run Statement). To
   run the whole file in one go, press F5 (Run Script).
3. Check the results in the Query Result / Script Output panel at the bottom of SQL
   Developer.
4. Section E needs a bit of extra care since it changes actual data:
   - Run **E1** first (adding the `advisor_id` column) before anything that depends
     on it.
   - For **E3**, run the `SELECT` check *before* the `DELETE`, so you can see which
     rows are about to be affected before you actually delete anything.
   - After creating the view in **E4**, run `SELECT * FROM honor_roll;` just to
     confirm it's pulling the right students.
5. Basically, go through each section in order a few of the later queries build on
   something from an earlier step, so jumping around isn't a great idea.

---

## short review

- **Section A: Filtering, Sorting and Expressions (A1 to A4):** basic `WHERE` and
  `ORDER BY` queries, a `CASE` statement, and a `LIKE` search.
- **Section B: Aggregation and Grouping (B1 to B5):** `AVG`, `COUNT`, `MAX`, `MIN`,
  `GROUP BY`, and `HAVING`.
- **Section C: Joins (C1 to C5):** regular joins, a `LEFT JOIN`, and a self-join on the
  `EMPLOYEES` table (matching employees to their managers).
- **Section D: Subqueries (D1 to D4):** nested and correlated subqueries, plus a
  `NOT IN` query.
- **Section E: Data Manipulation and Views (E1 to E4):** altering a table, an `UPDATE`,
  a checked `DELETE`, and creating a view.
- **Section F: Bonus (F1):** ranking students by GPA using `RANK()` and
  `PARTITION BY`.

---

## key points worth to know before running every query

- Some queries (B2, C2, C4) use `LEFT JOIN` on purpose, so rows with no match
  courses with zero enrollments, missing department budgets, students with no
  enrollments and still show up. Please don't swap these for a regular `JOIN`, or
  those rows will just disappear from the results.
- E2 and E3 actually change data (`UPDATE` and `DELETE`), so double-check the
  `WHERE` condition before running either one, especially if you're using a shared
  or graded database.
- I tested all of these in SQL Developer against the sample data before submitting,
  so the results should match what each question is asking for.
