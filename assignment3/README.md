# Assignment 2: PL/SQL Fundamentals

**Student ID:** 28859 , 278359
**Course:** INSY 8311 - Database Development with PL/SQL

## 1. How to Get the Same Results

1. Connect to the provided Oracle database using SQL Developer or SQL*Plus.
2. Make sure the tables and records for `students`, `courses`, and `enrollments` are loaded correctly.
3. Enable PL/SQL output:

   ```sql
   SET SERVEROUTPUT ON;
   ```

4. Run [278359_28859_assignment.sql](./278359_28859_assignment.sql) from top to bottom.
5. Run Task A1 directly as SQL. Run the PL/SQL task as a complete block,
   including the `/` after `END;`.
6. Compare the printed totals and messages with the output requirements.

## 2. Approach Used for Each Question

### A1: Students with Average Score of 85 or Above

- Used `students` and `enrollments` with a join on `student_id`.
- Filtered out `NULL` scores with `WHERE e.score IS NOT NULL`.
- Used `COUNT`, `AVG`, `MAX`, and `ROUND` to calculate per-student results.
- Used `GROUP BY` to aggregate by each student.
- Used `HAVING AVG(e.score) >= 85` to keep only the required students.
- Used `RANK() OVER (ORDER BY AVG(e.score) DESC)` to rank them by average score.

### A2: Course Fill Rate Using a Numeric FOR Loop

- Used a numeric `FOR` loop for course IDs `101..115`.
- Used `SELECT ... INTO` to fetch each course's details into variables.
- Used `COUNT(*)` to count enrollments for the current course.
- Used `NVL(v_max_students, 0)` to avoid division by zero when capacity is missing.
- Used `CASE` to assign the `Low Demand`, `Moderate Demand`, or `High Demand` label.
- Used `IF / ELSIF / ELSE` to update the category counters.
- Printed each course result and the final total for each category with `DBMS_OUTPUT.PUT_LINE`.

## 3. Lessons Learned

- SQL queries need correct joins, grouping, and filter placement.
- PL/SQL variables make it easier to store and process values one record at a time.
- `CASE` and `IF` are useful for classifying values into categories.
- `DBMS_OUTPUT.PUT_LINE` helps check output while developing PL/SQL code.
- `first_name || ' ' || last_name` is the correct way to build full names when the database stores them separately.