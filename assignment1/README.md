# INSY 8311 - Assignment1: SQL MASTERY

This repository contains my SQL queries for Assignment1, together with the report that explains each query and shows its results.

## What the queries cover

The queries cover five sections A to E with a bonus past F, Section A covers filtering sorting and Expressions | A1- A4 |
Section B covers Aggregation and Grouping | B1 - B5|
Section C covers Joins | C1- C5 |
Section D covers Subqueries | D1 - D4|
Section E covers Data Definition & Manipulation | E1 - E4 |
Section F is a bonus part covering (window function) | F |

The queries use these tables : `Students`, `Courses`, `Enrollments`, `Employees`, `Departments`.

## Requirements

- Oracle Database
- Oracle SQL Developer
- The assignment tables (`students`, `courses`, `enrollments`, `employees`, `departments`)

## How to run

1. Open SQL Developer and connect to XEPDB1 database as the lecture user.
2. Go to File > Open and select `20251SEN068_clauvine_chrissie_irakoze_kayitesi_assigment1.sql`
3. Run the whole script with F5 or run one query at a time by pressing Ctrl+Enter
4. Section E contain statements that change data (UPDATE, DELETE, ALTER TABLE) Run these individually rather than with F5, and use ROLLBACK, after testing E2 and E3 If you don't want to keep changes
5. E1 will fall with an error (ORA-01430) because it was ran first , since the advisor_id column already exists after the first run.
