# Assignment 4 (Project): The AUCA Registrar Module – Procedures and Functions
**Author:** Mugisha Adore Christian  
**Student ID:** 28859  
**Course Code & Name:** INSY 8311 - Database Development with PL/SQL

---

## Phase 0: Setup and SQL Baseline

This section documents the initial database setup and the baseline SQL queries executed to snapshot the registrar's data before deploying automated procedures.

### 1. Script File
* **`01_setup_and_baseline.sql`**: Contains the DDL statements for audit logging and the baseline reporting queries.

### 2. Implementation Details
* **Audit Logging Table (`REGISTRAR_LOG`)**: 
  * Created with an auto-incrementing sequence (`REGISTRAR_LOG_SEQ`) starting at 1.
  * Configured audit columns (`log_id`, `action`, `student_id`, `course_id`, `details`, `logged_by`, and `logged_at`) with appropriate defaults (`USER` and `SYSDATE`).
  * Enforced strict data governance using a `CHECK` constraint on the `action` column allowing only: `'ENROLL'`, `'ENROLL_REJECTED'`, `'SCORE'`, `'SCORE_REJECTED'`, and `'GPA_UPDATE'`.

* **SQL Baseline Queries**:
  1. **Capacity Overview**: Uses a `LEFT JOIN` on the `courses` and `enrollments` tables to compute active student counts, remaining seats, and fill rates. Ensuring a `LEFT JOIN` was critical so that courses with zero enrollments still correctly show up in the snapshot.
  2. **GPA Check**: Evaluates current student GPAs against Rule R7's formula ($\text{average score} / 25$, capped at 4.00) using graded scores (`score IS NOT NULL`) to detect historical discrepancies greater than 0.5.
  3. **Waiting for Grades**: Employs an `EXISTS` subquery (strictly avoiding joins as instructed) to isolate students with pending coursework and counts their ungraded courses.
<<<<<<< HEAD

---

## Phase 1: Helper Functions

This section documents the reusable PL/SQL functions implemented for registrar reporting and enrollment validation.

### 1. Script File
* **`02_functions.sql`**: Contains the helper functions used to calculate grades, retrieve student names, calculate course capacity, calculate student averages, and validate enrollment eligibility.

### 2. Implemented Functions
* **`FN_LETTER_GRADE`**: Converts a numeric score into a letter grade (`A` through `F`) and returns `NULL` when no score is provided.
* **`FN_STUDENT_NAME`**: Returns a student's full name and provides an `Unknown student` result when the student does not exist.
* **`FN_SEATS_LEFT`**: Calculates the remaining seats in a course using its maximum capacity and active enrollments.
* **`FN_STUDENT_AVERAGE`**: Calculates the student's rounded average from graded enrollments.
* **`FN_CAN_ENROLL`**: Validates whether a student can enroll in a course by checking that the student exists and is active, the course exists, the student is not already actively enrolled, seats are available, and 500-level courses meet the minimum GPA requirement of 3.0.

### 3. Verification Query
The script includes a reporting query that combines the functions with enrollment data to display student names, course codes, letter grades, seats remaining, student averages, and enrollment eligibility.
=======
>>>>>>> ac421bd55ba89d0159c2101fd41edd38e2ecfbed
