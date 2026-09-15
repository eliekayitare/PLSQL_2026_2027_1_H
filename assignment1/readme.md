# Assignment 1 - Section A Solutions

This folder contains SQL queries as answers to Assignment 1.

---

## Overview of Queries

* **A1: Students with Highest GPAs**
  * **Question:** Retrieve names and email addresses of high gpa students.
  * **Criteria:** Filters for $\text{GPA} \ge 3.5$ and sorts results in descending order by GPA.

* **A2: Computer Science Courses**
  * **Question:** List course details including title, code, and instructor.
  * **Criteria:** Filters specifically for 4-credit courses offered by the Computer Science department.

* **A3: Academic Standing Classification**
  * **Question:** Categorize students into academic standings using case statement.
  * **Criteria:**
    * `Honors`: $\text{GPA} \ge 3.7$
    * `Good`: $3.0 \le \text{GPA} < 3.7$
    * `Probation`: $\text{GPA} < 3.0$

* **A4: Student Enrollment Filtering**
  * **Objective:** List student enrollment dates filtered by domain and date.
  * **Criteria:** Selects students with email domains ending in `email.com` enrolled on or after January 1, 2024, ordered chronologically by enrollment date.

---

## Execution Instructions

Run the SQL script against your target database using your preferred SQL interface (Oracle SQL Developer, psql, DBeaver, etc.):

```sql
@28859_mugisha_christian_assignment1.sql