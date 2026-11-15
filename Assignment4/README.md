# **AUCA Registrar Module – Assignment 4**

**Course:** INSY 8311 – Database Development with PL/SQL  
**Project:** The AUCA Registrar Module – Procedures and Functions  
**Student Name:** NYIRIHIRWE Mike Oneal  
**Student ID:** 20251SEN107  
**Institution:** Adventist University of Central Africa (AUCA)

---

## **1\. Project Description**

The AUCA Registrar Module is a database application developed using Oracle SQL and PL/SQL. Its purpose is to manage student course registration, score recording, GPA calculation, and course reporting.

The system uses PL/SQL functions and procedures to enforce registration rules and automate registrar activities. It also includes a logging mechanism to record important operations performed in the database.

The module was developed to ensure that students register only when they meet the required conditions and that course and student information is managed consistently.

## **2\. Project Objectives**

The main objectives of this project are:

* To create a registrar logging table and sequence.  
* To develop functions for checking student information, course capacity, grades, and registration eligibility.  
* To create procedures for student enrollment and score recording.  
* To calculate and update student GPAs.  
* To generate course reports using cursors.  
* To test successful and rejected registration scenarios.  
* To maintain a record of registrar activities.  
* To leave transaction control (COMMIT and ROLLBACK) to the calling script, as required by rule R9.  

## **3\. Project Structure**

The `Assignment4` folder contains the following files:

```
Assignment4/
│
├── 01_setup_and_baseline.sql
│
├── 02_functions.sql
│
├── 03_procedures.sql
│
├── 04_batch_and_reports.sql
│
├── 05_registration_day_test.sql
│
├── README.md
│
└── 20251SEN107_mike_oneal_nyirihirwe_assignment4.pdf
```

### **Description of Files**

| File | Description |
| ----- | ----- |
| `01_setup_and_baseline.sql` | Creates the registrar log table and sequence and performs baseline database analysis. |
| `02_functions.sql` | Contains the five functions used for grade calculation, student information, available seats, average scores, and enrollment eligibility. |
| `03_procedures.sql` | Contains procedures for logging activities, rounding scores, enrolling students, recording scores, and recalculating GPA. |
| `04_batch_and_reports.sql` | Contains batch GPA recalculation and course reporting procedures. |
| `05_registration_day_test.sql` | Contains test scenarios for enrollment, score recording, GPA updates, logging, and rollback verification. |
| `README.md` | Provides project information, file descriptions, execution instructions, and design decisions. |
| PDF Report | Contains the assignment explanation, source code, and screenshots of test results. |

## **4\. Technologies Used**

The project uses the following technologies:

* **Oracle Database:** Used to store and manage student, course, enrollment, and registrar information.  
* **Oracle SQL:** Used to create tables, retrieve records, and update database information.  
* **PL/SQL:** Used to develop functions, procedures, cursors, and exception handling.  
* **Oracle SQL Developer:** Used to write, execute, and test SQL and PL/SQL scripts.  
* **Git and GitHub:** Used for version control and assignment submission.

## **5\. Business Rules Implemented**

The registrar module follows the business rules provided in the assignment:

1. Only active students are allowed to register for courses.  
2. A student cannot register for the same course more than once.  
3. Active enrollments cannot exceed the maximum capacity of a course.  
4. Students registering for 500-level courses must have a GPA of at least 3.0.  
5. Scores must be between 0 and 100 and rounded to the nearest 0.5.  
6. Letter grades are assigned according to the required grading scale.  
7. Student GPA is calculated using the average of graded scores divided by 25 and rounded to two decimal places.  
8. Important registrar activities are recorded in the `REGISTRAR_LOG` table.  
9. COMMIT and ROLLBACK are not included inside the functions and procedures.

## **6\. How to Run the Project**

Before running the scripts, make sure that the existing database schema and required tables are available.

### **Step 1: Connect to Oracle Database**

Connect to the appropriate Oracle database and use the `XEPDB1` database service with the schema containing the assignment tables.

### **Step 2: Enable Output**

Enable server output before running scripts that use `DBMS_OUTPUT`.

```
SET SERVEROUTPUT ON;
```

### **Step 3: Execute the SQL Files in Order**

Run the files in the following order:

1. `01_setup_and_baseline.sql`  
2. `02_functions.sql`  
3. `03_procedures.sql`  
4. `04_batch_and_reports.sql`  
5. `05_registration_day_test.sql`

The order is important because later files depend on tables, functions, and procedures created in earlier files.

### **Step 4: Check Compilation Status**

After creating the functions and procedures, check their status using:

```
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
```

The expected compilation status for successfully created objects is `VALID`.

### **Step 5: Review Test Results**

Execute the registration-day test script and review the messages, score updates, GPA calculations, registrar log counts, and rollback verification.

**Note:** Run the registration-day test according to the assignment instructions. It uses ROLLBACK at the end so that test changes can be reversed.

## **7\. Design Decisions**

### **7.1 Using VARCHAR2 Instead of BOOLEAN**

The `FN_CAN_ENROLL` function returns `VARCHAR2` values such as `OK`, `STUDENT NOT FOUND`, `COURSE FULL`, and `GPA TOO LOW`.

This approach was selected because the function needs to communicate different registration results, not only true or false.

Also, a PL/SQL BOOLEAN value cannot be returned directly as a normal SQL SELECT result in the Oracle environment targeted by this assignment. Using VARCHAR2 allows the function to be tested directly in SQL queries.

### **7.2 Reusing Functions and Procedures**

The project uses existing functions and procedures inside other procedures to avoid repeating the same logic.

For example:

* `PR_ENROLL_STUDENT` uses `FN_CAN_ENROLL` to check registration eligibility.  
* `PR_RECORD_SCORE` uses `PR_ROUND_SCORE` and `FN_LETTER_GRADE`.  
* Other procedures use `PR_LOG_ACTION` to record registrar activities.  
* `PR_RECALCULATE_GPA` uses `FN_STUDENT_AVERAGE` to calculate the student's average score.

### **7.3 Transaction Management**

The project does not use COMMIT or ROLLBACK inside its functions and procedures.

Transaction control is handled by the calling script. This allows the user to decide whether changes should be permanently saved or reversed.

## **8\. Testing**

The project includes different test scenarios to verify the registrar module.

The tests cover:

* Successful student enrollment.  
* Rejection of duplicate enrollment.  
* Rejection of inactive students.  
* Rejection when course capacity is full.  
* Rejection of students with insufficient GPA.  
* Handling of non-existing students and courses.  
* Valid and invalid score recording.  
* Score rounding and letter-grade assignment.  
* Student GPA recalculation.  
* Course reporting.  
* Registrar activity logging.  
* Transaction rollback verification.

The actual test results are documented in the assignment PDF report using screenshots captured during execution.

## **9\. Challenges Encountered**

The following are areas that required attention during the development of the project:

* Understanding the difference between PL/SQL functions and procedures.  
* Applying multiple registration conditions in the correct order.  
* Working with explicit and parameterized cursors.  
* Handling exceptions and rejected operations.  
* Ensuring that registrar activities are recorded correctly.  
* Managing transactions and verifying rollback behavior.

## **10\. Lessons Learned**

Through this assignment, I gained practical experience in:

* Developing PL/SQL functions and procedures.  
* Applying business rules in database applications.  
* Using cursors to process multiple records.  
* Handling exceptions in PL/SQL.  
* Using sequences to generate unique identifiers.  
* Recording database activities through logging.  
* Calculating student grades and GPA.  
* Managing database transactions.  
* Testing and debugging PL/SQL programs.

## **11\. Conclusion**

The AUCA Registrar Module demonstrates how Oracle PL/SQL can be used to automate important academic registration activities.

The project combines functions, procedures, cursors, exception handling, logging, and transaction management to support student enrollment, score recording, GPA calculation, and course reporting.

It also provides practical experience in designing and testing database applications while following specified business rules.

---

**End of README**

