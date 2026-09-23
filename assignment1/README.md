# INSY 8311 -Assignment 1 : SQL Mastery 

Sql solutions covering filtering, aggreagtion,joins, subqueries, and DDL/DML ,run against the AUCA course schema (STUDENTS, COURSES,ENROLLMENTS,EMPLOYEES,DEPARTMENTS) in the XEPDB1 database.

##  Requirements

- Oracle Database XE(21C) installed and running
- SQL Developer installed
- The schema already created and populated as the `lecturer` user (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS), as the course install guide says.

 ##  How To Run

1. Open **SQL Developer**. 
2. Connect using the `lecturer` account:
   - Hostname:`localhost`
   - Port: `1521`
   - SID: `XE`
3. Open the file  `20251SEN077_ange_iturinde_assignment1.sql` in a new SQL work sheet.
4. You can run the whole file at once with **Run Script (F5)**, or run one question at a time by clicking inside a statement  and press **Run Statement(F9)** - Each query is separated by `;` and labeled with a comment above it (e.g.    `--A1:`).

## Notes on running order

Most queries are independent SELECT statements  and can be run in any order. Afew sections depend on running in sequence:

- **Section  E1-E4** should be run in order,top to bottom, since they modify the database(ALTER TABLE,UPDATE,DELETE,CREATE VIEW) rather than just reading it.
- **E3** includes  `SELECT` before the `DELETE`, run the SELECT  first to preview affected rows,then the DELETE.
- **E4** creates the `honor_roll` view, then immediately selects from it to confirm it works, then run both lines together.
- If you re-run the whole script a second time , note that E1(ALTER TABLE) AND E4(CREATE VIEW) will throw an "already exists" error unless you drop them first, and E2/E3 will not have anything left to update /delete a second time since those changes are already applied to the data. 