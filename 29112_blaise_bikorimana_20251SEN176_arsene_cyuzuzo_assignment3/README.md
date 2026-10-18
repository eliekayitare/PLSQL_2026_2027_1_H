# Assignment 3 – Running the SQL File

1. Open **Oracle SQL Developer**.
2. Connect to the **lecturer** user in the **XEPDB1** database.
3. Make sure the **STUDENTS**, **COURSES**, **ENROLLMENTS**, **EMPLOYEES**, and **DEPARTMENTS** tables have been created and populated using the class installation guide.
4. Open **29112_20251SEN176_Assignment3.sql** in SQL Developer (**File → Open**).
5. Check that `SET SERVEROUTPUT ON;` is at the top of the script.
6. Press **F5 (Run Script)** to run all tasks in order.
7. Check the **Script Output** panel for the results and any errors. Tasks that update or delete data use `ROLLBACK` to keep the original records.
