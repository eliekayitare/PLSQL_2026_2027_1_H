# Assignment 1 - Solutions

SQL answers for Assignment 1, covering filtering, aggregation, joins, subqueries, and DDL/DML. Each query was run and verified against the school schema (students, courses, enrollments, employees, departments) before being included here.

---

## Section A — Filtering, Sorting, Expressions

* **A1: High GPA Students** — Students with GPA >= 3.5, sorted highest to lowest.
* **A2: 4-Credit CS Courses** — Computer Science courses with exactly 4 credits (name, code, instructor).
* **A3: Academic Standing (CASE)** — Buckets each student into `Honors` (GPA >= 3.7), `Good` (3.0–3.69), or `Probation` (< 3.0).
* **A4: Enrollment Filter by Domain/Date** — Students with an `email.com` address who enrolled on or after 1-Jan-2024, sorted by enrollment date. Uses `enrollment_date` from `STUDENTS`, not `ENROLLMENTS`.

---

## Section B — Aggregation & Grouping

* **B1: Avg Salary by Department** — Grouped by department, sorted by average salary descending.
* **B2: Enrollment Counts per Course** — Uses a `LEFT JOIN` so courses with zero enrollments still show up, sorted by count descending.
* **B3: High-Enrollment Courses** — Same grouping as B2, filtered down with `HAVING COUNT(...) > 5`.
* **B4: Avg Score per Student** — Only includes students with at least one non-NULL score, rounded to 1 decimal.
* **B5: GPA Summary Stats** — `MAX`, `MIN`, and `AVG` GPA in one row, each in its own labeled column.

---

## Section C — Joins

* **C1: Enrollment Detail** — Inner join across `STUDENTS`, `ENROLLMENTS`, `COURSES` for name, course, and grade.
* **C2: Courses + Department Budget** — Left join matching `COURSES.department` to `DEPARTMENTS.department_name`, so courses keep showing even without a budget match.
* **C3: Employee/Manager Self-Join** — Self-join on `EMPLOYEES`; `NVL()` swaps in `'No Manager'` where there's none.
* **C4: Students With No Enrollments** — Outer join plus `WHERE enrollment_id IS NULL`, no subquery, per the assignment spec.
* **C5: Department Managers + Headcount** — Joins `DEPARTMENTS.manager_id` to `EMPLOYEES.employee_id` for the manager name, and groups by department to count staff.

---

## Section D — Subqueries

* **D1: Students in CS202** — Subquery resolves the course_id for CS202 first, then filters enrollments/students off that.
* **D2: Courses Above Average Score** — Correlated subquery comparing each course's average score to the overall average.
* **D3: Top Earner(s) per Department** — Correlated subquery checking each employee's salary against `MAX(salary)` in their own department.
* **D4: Courses With No Enrollments** — `NOT IN` subquery against distinct enrolled course IDs.

---

## Section E — DDL & DML

* **E1: Add advisor_id Column** — `ALTER TABLE students ADD advisor_id NUMBER REFERENCES employees(employee_id)`.
* **E2: 5% Raise for Engineering** — `UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering'`.
* **E3: Delete Low-Scoring C Grades** — Run the `SELECT` first to check which rows match (`status = 'Active'`, grade `'C'`, score < 73), then the matching `DELETE`. Both are included so you can verify before/after.
* **E4: Honor Roll View** — Creates `honor_roll` (GPA >= 3.7, ordered descending), followed by `SELECT * FROM honor_roll` to confirm it.

---

## How to Run

Run the script against the school schema (`students`, `courses`, `enrollments`, `employees`, `departments` should already exist and be populated). Queries are laid out in order by section, so you can run the whole file top to bottom or jump to a specific question.

```sql
@28859_mugisha_christian_assignment1.sql
```

If you want to test a single query, just copy the relevant block out — none of them depend on session state from earlier questions, except E3 (SELECT before DELETE) and E4 (view creation before the check query), which are meant to be run in sequence.


This is for testing purpose