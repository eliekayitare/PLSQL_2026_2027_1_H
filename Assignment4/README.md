# Assignment 4 (Project): The AUCA Registrar Module – Procedures and Functions
**Author:** Mugisha Adore Christian  
**Student ID:** 28859  
**Course Code & Name:** INSY 8311 - Database Development with PL/SQL

---

## Phase 0: Setup and SQL Baseline

This section documents the initial database setup and the baseline SQL queries executed to snapshot the registrar's data before deploying automated procedures[cite: 5].

### 1. Script File
* **`01_setup_and_baseline.sql`**: Contains the DDL statements for audit logging and the baseline reporting queries.

### 2. Implementation Details
* **Audit Logging Table (`REGISTRAR_LOG`)**: 
  * Created with an auto-incrementing sequence (`REGISTRAR_LOG_SEQ`) starting at 1[cite: 5].
  * Configured audit columns (`log_id`, `action`, `student_id`, `course_id`, `details`, `logged_by`, and `logged_at`) with appropriate defaults (`USER` and `SYSDATE`)[cite: 5].
  * Enforced strict data governance using a `CHECK` constraint on the `action` column allowing only: `'ENROLL'`, `'ENROLL_REJECTED'`, `'SCORE'`, `'SCORE_REJECTED'`, and `'GPA_UPDATE'`[cite: 5].

* **SQL Baseline Queries**:
  1. **Capacity Overview**: Uses a `LEFT JOIN` on the `courses` and `enrollments` tables to compute active student counts, remaining seats, and fill rates[cite: 5]. Ensuring a `LEFT JOIN` was critical so that courses with zero enrollments still correctly show up in the snapshot[cite: 5].
  2. **GPA Check**: Evaluates current student GPAs against Rule R7's formula ($\text{average score} / 25$, capped at 4.00) using graded scores (`score IS NOT NULL`) to detect historical discrepancies greater than 0.5[cite: 2, 5].
  3. **Waiting for Grades**: Employs an `EXISTS` subquery (strictly avoiding joins as instructed) to isolate students with pending coursework and counts their ungraded courses[cite: 5].
