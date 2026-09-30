# **Assignment 2 – PL/SQL Fundamentals**

**Course:** INSY 8311 – Database Development with PL/SQL  
\*\*Student Name:\*\*Irakoze Prince  
**Student ID:** 20252SEN131  
**Branch:** 20252SEN131\_Irakoze\_Prince\_assignment2

## **1\. Introduction**

This assignment focuses on PL/SQL fundamentals using the AUCA database schema. The main concepts covered are variables, `%TYPE`, `%ROWTYPE`, `SELECT INTO`, `IF/ELSIF/ELSE`, `CASE` statements, and different types of loops.

The work was completed using the existing `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` tables.

## **2\. Approach Used**

I started with the SQL recap in Section A before working on the PL/SQL sections. For each PL/SQL task, I first identified the required database information, declared variables using `%TYPE` or `%ROWTYPE` where appropriate, retrieved the required records using `SELECT INTO`, and then applied the required PL/SQL construct.

For the loop exercises, I used the specific loop type requested by the assignment. For example, E1 uses a basic `LOOP`, E2 uses a `WHILE` loop with an explicit cursor, and E3 uses a numeric `FOR` loop.

For the combined challenge in Section F, I combined `%ROWTYPE`, conditions, `CASE`, calculations, and a `FOR` loop to produce the employee profile report.

## **3\. Section A – SQL Recap**

In Section A, I used plain SQL to summarize department information and identify departments whose salary costs are above their budgets.

For A1(a), I used a `LEFT JOIN` between `DEPARTMENTS` and `EMPLOYEES` and a correlated subquery to count courses. This allows departments with no employees to remain in the result.

I avoided joining `EMPLOYEES` and `COURSES` directly because doing so could create multiple rows for the same employee and course. This multiplication of rows could cause employee counts and salary totals to be counted more than once. The assignment specifically requires the employee `LEFT JOIN` and correlated course-count subquery.

## **4\. Section B – Variables and DBMS\_OUTPUT**

Section B helped me practice declaring variables and displaying values using `DBMS_OUTPUT.PUT_LINE`.

I used `%TYPE` in B2 so that variables such as course name, instructor, credits, and maximum students use the corresponding database column types.

In B3, I used `%ROWTYPE` to store the complete employee record and then selected the required information from that record.

## **5\. Section C – IF / ELSIF / ELSE**

Section C focuses on decision-making.

In C1, I checked the employee's salary and commission status to determine the required employee message.

In C2, I counted course enrollments and compared the result with the maximum course capacity.

In C3, I calculated the student's age using `MONTHS_BETWEEN` and classified the student according to the required age ranges.

## **6\. Section D – CASE Statements**

Section D introduced both simple and searched `CASE` logic.

In D1, I converted an enrollment score into a letter grade and compared it with the stored grade.

In D2, I used a simple `CASE` to assign the Computer Science building code and another `CASE` to classify the department budget.

In D3, I used a searched `CASE` to assign an employee rank based on the employee's job title.

## **7\. Section E – Loops**

Section E helped me understand how loops can process multiple database records.

### **E1 – Basic LOOP**

I started with course ID 101 and continued adding courses until the total number of credits reached at least 15\. The tuition was calculated using RWF 150,000 per credit.

### **E2 – WHILE LOOP**

I used an explicit cursor to process Computer Science employees one at a time. During the loop, I calculated the total salary, counted high and low earners, and identified the highest-paid employee.

### **E3 – FOR LOOP**

I used a numeric `FOR` loop from student ID 1001 to 1010\. For each student, I retrieved the GPA and enrollment count and then used `CASE` statements to determine the academic performance and course load.

## **8\. Section F – Combined Challenge**

The combined challenge brought together several PL/SQL concepts.

I used `%ROWTYPE` to retrieve the complete employee record for employee 5\. I then calculated years of service, classified the service status, assigned a pay grade, checked the raise condition, and used a `FOR` loop to analyze employees in the same department.

The pay-grade ranges used in my block are documented in the SQL file.

## **9\. Section G – SQL Comparison**

For G1, I used one plain SQL query to calculate the same Computer Science salary statistics produced by E2.

The purpose of this comparison was to check that the PL/SQL loop results agree with the SQL results.

## **10\. Testing and Verification**

I tested the SQL and PL/SQL blocks in my Oracle database with `SERVEROUTPUT` enabled.

For each task, I checked that:

* The block/query compiled without errors.  
* The required database records were returned.  
* The calculations matched the database data.  
* The required output was displayed.  
* The E2 totals agreed with the Computer Science result from A1(a).  
* The G1 SQL result agreed with the E2 result.

**Important:** I will update this section with the exact testing details and observations from my own database execution.

## **11\. Lessons Learned**

Through this assignment, I learned how PL/SQL can combine SQL queries with procedural programming.

I improved my understanding of:

* `%TYPE` and `%ROWTYPE`  
* `SELECT INTO`  
* `IF/ELSIF/ELSE`  
* Simple and searched `CASE`  
* Basic `LOOP`  
* `WHILE` loops  
* Numeric `FOR` loops  
* Explicit cursors  
* `DBMS_OUTPUT.PUT_LINE`  
* Combining SQL and PL/SQL in one anonymous block

I also learned that the exact loop or PL/SQL construct requested in an assignment matters because different constructs demonstrate different programming concepts.

## **12\. Challenges Faced**

One challenge I faced was making sure that the number of columns selected by a cursor matched the variables used in the `FETCH`.

Another challenge was ensuring that variables such as `v_proposed_salary` were declared before being used.

I also had to check the output carefully to make sure that calculated totals and classifications were based on the actual database records.

\* One challenge I faced was understanding how to combine SQL and PL/SQL correctly in the same assignment.  
\* I had some difficulty creating and using cursors and variables, especially when processing records one by one.  
\* Another challenge was making sure the calculations and results were correct, so I compared the output with the expected results.  
\* I also had to fix some syntax errors and carefully check the code before running it.

## **13\. Conclusion**

This assignment gave me practical experience with PL/SQL anonymous blocks and showed me how SQL queries can be combined with procedural logic. The exercises also helped me understand how variables, conditions, `CASE` statements, cursors, and loops can be used to process database information.