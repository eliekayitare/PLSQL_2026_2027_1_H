# Assignment Report — SQL Queries & Verification

This project contains the SQL solutions for the assignment, written and tested using Oracle SQL Developer / Oracle Autonomous Database.

The queries work with the following tables:

- `STUDENTS`
- `COURSES`
- `ENROLLMENTS`
- `EMPLOYEES`
- `DEPARTMENTS`

## What is Covered

The assignment includes:

- **Filtering & Sorting** — `WHERE`, `ORDER BY`, `CASE`
- **Aggregation** — `GROUP BY`, `HAVING`, `AVG`, `COUNT`, `MAX`, `MIN`
- **Joins** — `INNER JOIN`, `LEFT JOIN`, and self-joins
- **Subqueries** — nested and correlated subqueries
- **DDL & DML** — `ALTER`, `UPDATE`, `DELETE`, and `CREATE VIEW`
- **Window Functions** — `DENSE_RANK()` for student ranking

All queries were executed and verified against the database schema.

## How to Run

Make sure the required tables exist in your Oracle database, then run:

```sql
report.sql