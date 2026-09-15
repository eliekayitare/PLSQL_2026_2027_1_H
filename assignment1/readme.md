# Assignment 1 - Solutions

This folder contains SQL queries as answers to Assignment 1.

---

## Section A

* **A1: Students with Highest GPAs**
  * **Question:** Retrieve names and email addresses of high gpa students.
  * **Criteria:** Filters for GPA >= 3.5 and sorts results in descending order by GPA.

* **A2: Computer Science Courses**
  * **Question:** List course details including title, code, and instructor.
  * **Criteria:** Filters specifically for 4-credit courses offered by the Computer Science department.

* **A3: Academic Standing Classification**
  * **Question:** Categorize students into academic standings using case statement.
  * **Criteria:**
    * `Honors`: GPA >= 3.7
    * `Good`: 3.0 <= GPA < 3.7
    * `Probation`: GPA < 3.0

* **A4: Student Enrollment Filtering**
  * **Objective:** List student enrollment dates filtered by domain and date.
  * **Criteria:** Selects students with email domains ending in `email.com` enrolled on or after January 1, 2024, ordered chronologically by enrollment date.

---

## Section B

* **B1: Department Average Salary**
  * **Objective:** Display department name and the average salary of its employees.
  * **Criteria:** Average rounded to 2 decimal places. Ordered by average salary descending.

* **B2: Course Enrollment Counts**
  * **Objective:** Show each course name and total count of enrolled students.
  * **Criteria:** Includes courses with zero enrollments using a `LEFT JOIN`. Ordered by enrollment count descending.

* **B3: Courses with High Enrollment**
  * **Objective:** List courses that have more than 5 student enrollments.
  * **Criteria:** Filters aggregated group data using `HAVING COUNT(...) > 5`. Ordered by enrollment count descending.

* **B4: Student Average Enrollment Scores**
  * **Objective:** Display each student's full name and average score across enrollments.
  * **Criteria:** Includes only students with at least one non-NULL score. Average rounded to 1 decimal place.

* **B5: Overall Student GPA Summary Statistics**
  * **Objective:** Calculate overall GPA metrics across all students in a single query.
  * **Criteria:** Displays `MAX(gpa)`, `MIN(gpa)`, and `ROUND(AVG(gpa), 2)` in individually labeled columns.

---

## Section C

* **C1: Student Course Grades Overview**
  * **Objective:** List each enrollment with student full name, course name, and assigned grade.
  * **Criteria:** Uses an `INNER JOIN` across the `STUDENTS`, `COURSES`, and `ENROLLMENTS` tables.

* **C2: Courses and Department Budgets**
  * **Objective:** Display every course alongside the budget of its offering department.
  * **Criteria:** Performs a `LEFT JOIN` matching `COURSES.department` to `DEPARTMENTS.department_name` to include courses without a matching budget.

* **C3: Employee and Manager Self-Join**
  * **Objective:** List each employee's name next to their assigned manager's name.
  * **Criteria:** Uses a self-join on `EMPLOYEES` with `NVL()` to display `'No Manager'` for top-level staff without a manager.

* **C4: Unenrolled Students List**
  * **Objective:** Identify students who currently have zero course enrollments.
  * **Criteria:** Uses an outer `JOIN` combined with a `WHERE e.enrollment_id IS NULL` filter instead of subqueries.

* **C5: Department Managers and Staff Headcount**
  * **Objective:** Display each department, its manager's full name, and its total headcount of employees.
  * **Criteria:** Performs a triple join linking `DEPARTMENTS.manager_id` to `EMPLOYEES.employee_id` and grouping by department to count matching staff.

---

## Execution Instructions

Run the SQL script against your target database using your preferred SQL interface

```sql
@28859_mugisha_christian_assignment1.sql