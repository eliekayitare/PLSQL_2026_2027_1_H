# **INSY 8311 – Database Development with PL/SQL**

## **Assignment 3: Cursors and Advanced Data Processing**

**Students names:**Irakoze Prince/Teta celine

**Students ID:**20252SEN131/20252SEN341

### **1\. Assignment Overview**

This assignment focuses on processing database records using SQL and PL/SQL cursors. It covers SQL queries, PL/SQL variables, conditions, loops, implicit cursors, explicit cursors, cursor attributes, parameterized cursors, cursor variables, and updating records using `FOR UPDATE` and `WHERE CURRENT OF`.

The assignment uses the existing Oracle database schema containing the following tables:

* STUDENTS  
* COURSES  
* ENROLLMENTS  
* EMPLOYEES  
* DEPARTMENTS

### **2\. Assignment Objectives**

The main objectives of this assignment are to:

1. Retrieve and analyze student enrollment and performance information.  
2. Calculate course fill rates and classify courses according to demand.  
3. Use implicit cursor attributes to identify the results of data modification statements.  
4. Process multiple records using explicit cursors and cursor FOR loops.  
5. Use `%TYPE` and `%ROWTYPE` to declare variables based on database columns and cursor records.  
6. Use parameterized cursors to retrieve course rosters and department employees.  
7. Use `SYS_REFCURSOR` to generate different student reports.  
8. Update records safely using `FOR UPDATE` and `WHERE CURRENT OF`.  
9. Generate a performance report for Computer Science courses.

### **3\. Requirements**

Before running the assignment, ensure that:

* Oracle Database is available.  
* The required tables and sample data have been created.  
* The database connection uses the assigned schema.  
* The SQL script is saved with the appropriate filename.  
* The SQL execution environment supports PL/SQL anonymous blocks and `DBMS_OUTPUT`.

### **4\. How to Run the SQL Script**

1. Open Oracle SQL Developer or the Oracle SQL environment provided for the course.  
2. Connect to the assigned database schema.  
3. Open the assignment SQL file.  
4. Execute the following command to enable PL/SQL output:  
   SET SERVEROUTPUT ON;  
5. Execute the tasks individually when checking their results. In SQL Developer, use **Run Script (F5)** when executing a script containing SQL statements and PL/SQL blocks separated by `/`.  
6. Check the Script Output or DBMS Output panel for the messages produced by each task.  
7. For Task E1, change the value of `v_report` and run the block separately for `HONOURS`, `PROBATION`, `NEW_INTAKE`, and an invalid report value.  
8. For Task B2, execute both test cases separately.  
9. Capture screenshots of the actual output for every required query or PL/SQL block.  
10. Check for compilation errors, runtime errors, and incorrect results before preparing the final submission.

### **5\. Description of the Tasks**

**Task A1 – Student Performance Query**

Retrieves students with graded enrollments, calculates their number of graded courses, average score, and highest score, and ranks students whose average score is at least 85\.

**Task A2 – Course Fill Rate**

Uses a numeric FOR loop to process courses with IDs from 101 to 115\. It calculates enrollment counts and fill rates, assigns demand labels, and counts courses in each demand category.

**Task B1 – Implicit Cursor Attributes**

Updates graded enrollments belonging to Mathematics courses and uses `SQL%FOUND` and `SQL%ROWCOUNT` to report the result. The transaction is rolled back to preserve the original data.

**Task B2 – Delete and SQL%NOTFOUND**

Tests deletion of an enrollment using student ID 1050 and two different course IDs. It uses `SQL%NOTFOUND` to distinguish between a matching enrollment and no matching enrollment. Each test ends with `ROLLBACK`.

**Task C1 – Explicit Cursor**

Uses `OPEN`, `FETCH`, and `CLOSE` to process students enrolled on 1 September 2024\. It displays student details, counts the students, and calculates the cohort's average GPA.

**Task C2 – Cursor Attributes**

Uses an explicit employee cursor ordered by salary to display the five highest-paid employees. It demonstrates `%ISOPEN` and `%ROWCOUNT`.

**Task D1 – Course Roster**

Uses a parameterized cursor and cursor FOR loop to display student names, scores, and grades for courses 101, 103, and 110\. It also calculates the number of students, number graded, and average graded score.

**Task D2 – Employees Above Department Average**

Processes departments and identifies employees earning more than their department's average salary. It displays salary differences and counts the employees listed.

**Task E1 – Cursor Variables**

Uses `SYS_REFCURSOR` to produce honours, probation, and new-intake reports. An invalid report type is also tested.

**Task F1 – Score Curve**

Uses `FOR UPDATE` and `WHERE CURRENT OF` to add three points to eligible graded enrollments in course 101 and recalculate their letter grades. The changes are rolled back after the test.

**Task G1 – Computer Science Performance Report**

Calculates enrollment and graded-score statistics for Computer Science courses. It classifies course performance, identifies students scoring below the course average, and produces a summary.

### **6\. Transaction Handling**

Tasks B1, B2, and F1 modify database records. These tasks use `ROLLBACK` to cancel the changes after displaying the results. If `COMMIT` were used instead, the changes would be saved permanently as part of the database transaction.

### **7\. Testing and Verification**

Each task should be executed against the assigned Oracle schema. The output should be checked against the requirements in the assignment instructions.

For Task A1, record the actual number of rows returned by the query. For Task E1, check all four report types. For Task B2, verify the output of both deletion tests. The report should include screenshots showing the actual execution output.

