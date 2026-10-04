_Approach

SUMMARY OF THE QUESTIONS GIVEN: 
Section A uses plain SQL; the remaining tasks use anonymous PL/SQL blocks and 'DBMS_OUTPUT.PUT_LINE'. Variables that hold table values use '%TYPE' or '%ROWTYPE'. The examples use 'SELECT INTO', conditional statements, searched and simple 'CASE', and the basic 'LOOP', 'WHILE', and numeric 'FOR' loop forms.

_How to run:

-Opening Oracle SQL Developer and connect to the lecturer schema in XEPDB1 using the the password AUCA2025
-Opening the .sql file in a SQL Worksheet.
-Run SET SERVEROUTPUT ON first. Run the file  so the SQL statements, PL/SQL blocks and DBMS Output are processed as intended. 
-Confirm each task completes without errors. 

_EXPLANATION FOR TASK A1(a):

For A1(a), joining EMPLOYEES and COURSES directly to DEPARTMENTS in the same query can multiply rows when a department has multiple employees and multiple courses. For example, if a department has 4 employees and 3 courses, the join can produce 12 rows, leading to incorrect employee counts, course counts, and salary totals. Using a LEFT JOIN for employees and a correlated subquery for courses avoids this problem and keeps the results accurate.

_Lessons learned:

-I have learnt new concepts of PL/SQL
-'%TYPE' and '%ROWTYPE' help keep PL/SQL variables aligned with the table structure.
-'SELECT INTO' is useful when a query should return one row, while aggregate queries can calculate counts and totals.
-'IF/ELSIF/ELSE' and 'CASE' allow a program to select a result based on conditions.
-Basic, 'WHILE', and 'FOR' loops are useful for different repetition patterns.

_Challenges:

-I faced a shortage of time to work on my assignment as some things were not covered / done perfectly as I would have wished.
-Some questions were tricky.