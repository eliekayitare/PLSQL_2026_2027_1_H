HOW TO RUN THE SQL FILE

1. Requirements
   Before running the SQL file, make sure you have:
- Oracle Database access.
- Oracle SQL Developer installed and connected to the correct database.
- The tables created and populated, including STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS.
- Permission to query and, where required, update or delete records in the relevant tables.
- The column names used in the script must match the schema provided for the question

2. How to Open and Run the SQL File

1. Start Oracle SQL Developer.
2. Connect to the database connection containing the assignment/questions tables.
3. Open the .sql file using File → Open, or open a new SQL Worksheet and paste the code into it.
4. Confirm that the worksheet is connected to the correct database.
5. Ensure SET 'SERVEROUTPUT ON' appears near the beginning of the script so DBMS_OUTPUT.PUT_LINE messages can be displayed.
6. Run the script using Run Script (F5). This is recommended for a file containing multiple PL/SQL blocks separated by /.
7. Check the Script Output panel. If needed, use View → DBMS Output and enable output for the active connection.
8. Review the output and any Oracle errors. If an error appears, check the reported line number, table and column names, syntax, and database connection.


IN A1, THE QUERY RETURNED 28 STUDENTS

IN A2, the approach runs one SELECT INTO query for each course because the numeric FOR loop processes course IDs individually. 
A parameterized cursor could perform the same task more efficiently by reusing a query for different course IDs,
while a single cursor over all courses could retrieve the required records in one query.