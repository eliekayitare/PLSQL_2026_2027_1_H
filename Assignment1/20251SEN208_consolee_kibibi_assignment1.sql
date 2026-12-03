-- =====================================================================
-- INSY 8311 - Database Development with PL/SQL
-- Assignment 1: SQL Mastery
-- Student : Kibibi consolee ID:20251SEN208
-- Schema  : lecturer @ XEPDB1  (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS)
-- Notes   : Plain set-based SQL only - no loops, cursors or PL/SQL blocks.
--           Run top to bottom: section E modifies data (raise, delete, new column),
--           so the statements in A-D are written to run BEFORE section E.
-- =====================================================================
SET DEFINE OFF

-- =====================================================================
-- Section A - Filtering, Sorting, and Expressions (15 pts)
-- =====================================================================

-- ---- A1 (3 pts): Students with GPA >= 3.5
-- Task: List first name, last name and email of all students with GPA of 3.5 or higher, highest
--       GPA first.
-- Explanation:
--   Select only the three requested columns from STUDENTS.
--   WHERE gpa >= 3.5 keeps the qualifying students.
--   ORDER BY gpa DESC sorts highest to lowest; last_name is a tie-breaker so ordering is stable.
SELECT first_name,
       last_name,
       email
FROM   students
WHERE  gpa >= 3.5
ORDER  BY gpa DESC, last_name;

-- ---- A2 (3 pts): 4-credit Computer Science courses
-- Task: List all Computer Science courses that carry 4 credits: course name, course code,
--       instructor.
-- Explanation:
--   Filter COURSES on two conditions combined with AND: department = 'Computer Science' and credits = 4.
--   Return only the three requested columns: course name, course code and instructor.
SELECT course_name,
       course_code,
       instructor
FROM   courses
WHERE  department = 'Computer Science'
AND    credits = 4
ORDER  BY course_code;

-- ---- A3 (4 pts): Academic standing with CASE
-- Task: Using CASE, show each student's name and a 'standing' column: Honors (GPA >= 3.7), Good
--       (3.0-3.69), Probation (< 3.0).
-- Explanation:
--   Concatenate first and last name into one full_name column.
--   A searched CASE is evaluated top to bottom, so the first true branch wins:
--     GPA >= 3.7 -> 'Honors'; otherwise GPA >= 3.0 (i.e. 3.0 to 3.69) -> 'Good'; everything else -> 'Probation'.
--   GPA is NUMBER(3,2), so 3.69 is the largest value below 3.7, which makes the 'Good' range exact.
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       CASE
            WHEN gpa >= 3.7 THEN 'Honors'
            WHEN gpa >= 3.0 THEN 'Good'
            ELSE 'Probation'
       END AS standing
FROM   students
ORDER  BY gpa DESC, last_name;

-- ---- A4 (5 pts): email.com students enrolled on/after 1 Jan 2024
-- Task: List students whose email domain is email.com and who enrolled on or after 1-JAN-2024
--       (STUDENTS.enrollment_date): name and enrollment date, sorted by enrollment
--       date.
-- Explanation:
--   The domain is the part after '@', so LIKE '%@email.com' matches the domain exactly
--   (LOWER() makes the match case-insensitive and the '@' prevents matching e.g. 'notemail.com').
--   DATE '2024-01-01' is an ANSI date literal, so it does not depend on the session NLS date format.
--   enrollment_date is taken from STUDENTS, as the task requires, not from ENROLLMENTS.
SELECT first_name || ' ' || last_name AS full_name,
       enrollment_date
FROM   students
WHERE  LOWER(email) LIKE '%@email.com'
AND    enrollment_date >= DATE '2024-01-01'
ORDER  BY enrollment_date, last_name;

-- =====================================================================
-- Section B - Aggregation and Grouping (20 pts)
-- =====================================================================

-- ---- B1 (4 pts): Average salary per department
-- Task: For each department show the department name and average salary of its employees,
--       rounded to 2 decimals, highest first.
-- Explanation:
--   Start from DEPARTMENTS and LEFT JOIN EMPLOYEES on the department name so that every department appears
--   (a department with no employees, such as English, shows a NULL average instead of vanishing).
--   AVG() is computed per department via GROUP BY and rounded with ROUND(..., 2).
--   ORDER BY ... DESC NULLS LAST sorts by average salary, placing the NULL average at the bottom.
SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS avg_salary
FROM   departments d
LEFT   JOIN employees e
       ON e.department = d.department_name
GROUP  BY d.department_name
ORDER  BY avg_salary DESC NULLS LAST;

-- ---- B2 (4 pts): Enrollment count per course (incl. zero)
-- Task: Show each course name and how many enrollments it has, including courses with zero
--       enrollments, highest count first.
-- Explanation:
--   LEFT JOIN from COURSES to ENROLLMENTS keeps courses that have no matching enrollment rows.
--   COUNT(e.enrollment_id) counts only real enrollment rows; COUNT(*) would wrongly count 1 for an empty course.
--   Group by course_id (unique) and course_name, then sort by the count descending.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
LEFT   JOIN enrollments e
       ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
ORDER  BY enrollment_count DESC, c.course_name;

-- ---- B3 (4 pts): Courses with more than 5 enrollments (HAVING)
-- Task: Using HAVING, list only the courses that have more than 5 enrollments.
-- Explanation:
--   Join COURSES to ENROLLMENTS and group per course.
--   WHERE cannot filter on an aggregate, so HAVING COUNT(...) > 5 filters the groups after aggregation.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM   courses c
JOIN   enrollments e
       ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER  BY enrollment_count DESC, c.course_name;

-- ---- B4 (4 pts): Average score per student
-- Task: For each student show full name and average score across enrollments; only students with
--       at least one non-NULL score; round to 1 decimal.
-- Explanation:
--   Join STUDENTS to ENROLLMENTS and group per student.
--   WHERE e.score IS NOT NULL removes unscored enrollments before grouping, so only students with at least
--   one scored enrollment appear and NULL scores cannot affect the average.
--   ROUND(AVG(score), 1) gives one decimal place.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1)              AS avg_score
FROM   students s
JOIN   enrollments e
       ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY avg_score DESC, full_name;

-- ---- B5 (4 pts): Highest, lowest and average GPA
-- Task: Find the highest, lowest and average GPA across all students in a single query, each in
--       its own labeled column.
-- Explanation:
--   Three aggregate functions over the whole table produce exactly one row, each with its own alias.
--   The average is rounded to 2 decimals for readability.
SELECT MAX(gpa)           AS highest_gpa,
       MIN(gpa)           AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM   students;

-- =====================================================================
-- Section C - Joins (25 pts)
-- =====================================================================

-- ---- C1 (5 pts): Enrollment report (3-table inner join)
-- Task: List each enrollment as: student full name, course name and grade, using an inner join
--       across the three tables.
-- Explanation:
--   ENROLLMENTS is the link table: join it to STUDENTS on student_id and to COURSES on course_id.
--   INNER JOIN returns only enrollments that have both a valid student and a valid course.
--   Grade can be NULL for courses still in progress; those rows are still enrollments so they are kept.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM   enrollments e
INNER  JOIN students s
       ON s.student_id = e.student_id
INNER  JOIN courses c
       ON c.course_id = e.course_id
ORDER  BY student_name, c.course_name;

-- ---- C2 (5 pts): Courses with department budget (LEFT JOIN)
-- Task: List every course with the budget of the department that offers it (courses.department =
--       departments.department_name), keeping courses with no matching department.
-- Explanation:
--   LEFT JOIN from COURSES keeps every course even when no department matches; the budget is then NULL.
--   The match is on the department NAME because COURSES stores the name, not the department_id.
SELECT c.course_name,
       c.department,
       d.budget AS department_budget
FROM   courses c
LEFT   JOIN departments d
       ON d.department_name = c.department
ORDER  BY c.course_name;

-- ---- C3 (5 pts): Employee and manager (self-join)
-- Task: Using a self-join on EMPLOYEES, list every employee's name next to their manager's name;
--       show 'No Manager' where there is none.
-- Explanation:
--   Join EMPLOYEES to itself: alias e is the employee and alias m is the manager (e.manager_id = m.employee_id).
--   LEFT JOIN keeps employees whose manager_id is NULL.
--   CASE is used instead of NVL on the concatenation because in Oracle  NULL || ' ' || NULL  returns ' '
--   (a single space), not NULL, so NVL would never fire. Testing m.employee_id IS NULL is reliable.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
            WHEN m.employee_id IS NULL THEN 'No Manager'
            ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM   employees e
LEFT   JOIN employees m
       ON m.employee_id = e.manager_id
ORDER  BY e.employee_id;

-- ---- C4 (5 pts): Students with no enrollments (anti-join)
-- Task: List all students who have no enrollments at all, using a JOIN (no subquery).
-- Explanation:
--   Anti-join pattern: LEFT JOIN students to enrollments, then keep rows where the enrollment side is NULL.
--   A NULL enrollment_id after the join means the student had no matching enrollment row.
--   With the supplied data every student has at least one enrollment, so 0 rows is the correct result.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name
FROM   students s
LEFT   JOIN enrollments e
       ON e.student_id = s.student_id
WHERE  e.enrollment_id IS NULL
ORDER  BY s.student_id;

-- ---- C5 (5 pts): Departments, manager and employee count
-- Task: List every department with its manager's name (DEPARTMENTS.manager_id ->
--       EMPLOYEES.employee_id) and the number of employees in it (matching by name).
--       One row per department.
-- Explanation:
--   Two LEFT JOINs to EMPLOYEES with different aliases: m = the department's manager, e = the department's staff.
--   LEFT JOINs keep departments that have no manager (English) or no employees.
--   COUNT(e.employee_id) counts staff only (0 when there are none). Each department has at most one manager row,
--   so the manager join does not multiply rows and the count stays correct.
--   GROUP BY the department and manager columns guarantees exactly one row per department.
SELECT d.department_name,
       CASE
            WHEN m.employee_id IS NULL THEN 'No Manager'
            ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM   departments d
LEFT   JOIN employees m
       ON m.employee_id = d.manager_id
LEFT   JOIN employees e
       ON e.department = d.department_name
GROUP  BY d.department_id, d.department_name,
          m.employee_id, m.first_name, m.last_name
ORDER  BY d.department_id;

-- =====================================================================
-- Section D - Subqueries (20 pts)
-- =====================================================================

-- ---- D1 (5 pts): Students enrolled in CS202 (subquery)
-- Task: Using a subquery (not a join), list the names of students enrolled in 'PL/SQL
--       Programming' (code CS202).
-- Explanation:
--   Innermost subquery finds the course_id for code CS202 (no hardcoded id).
--   The middle subquery finds every student_id enrolled in that course.
--   The outer query returns the names of students whose id is IN that list.
SELECT first_name || ' ' || last_name AS full_name
FROM   students
WHERE  student_id IN (SELECT e.student_id
                      FROM   enrollments e
                      WHERE  e.course_id = (SELECT c.course_id
                                            FROM   courses c
                                            WHERE  c.course_code = 'CS202'))
ORDER  BY full_name;

-- ---- D2 (5 pts): Courses above the overall average score (correlated)
-- Task: Using a correlated subquery, list every course whose average enrollment score is above
--       the overall average score across all enrollments.
-- Explanation:
--   The subquery on the left of the comparison is CORRELATED: it references c.course_id from the outer query,
--   so it is re-evaluated for each course and returns that course's average score.
--   The right-hand subquery is the overall average across all enrollments (AVG ignores NULL scores).
--   Courses with no scores yield a NULL average, which never satisfies the > comparison, so they are excluded.
SELECT c.course_name,
       c.course_code
FROM   courses c
WHERE  (SELECT AVG(e.score)
        FROM   enrollments e
        WHERE  e.course_id = c.course_id)
       >
       (SELECT AVG(score)
        FROM   enrollments)
ORDER  BY c.course_name;

-- ---- D3 (5 pts): Top earner in each department (correlated)
-- Task: Find the employee(s) with the highest salary in their own department, using a correlated
--       subquery.
-- Explanation:
--   For every employee e1 the correlated subquery computes MAX(salary) among employees e2 in the SAME department
--   (e2.department = e1.department). The employee is kept only when their salary equals that maximum.
--   Ties are all returned because the test is equality, which is why the task says employee(s).
SELECT e1.first_name || ' ' || e1.last_name AS employee_name,
       e1.department,
       e1.salary
FROM   employees e1
WHERE  e1.salary = (SELECT MAX(e2.salary)
                    FROM   employees e2
                    WHERE  e2.department = e1.department)
ORDER  BY e1.department;

-- ---- D4 (5 pts): Courses that never had an enrollment (NOT IN)
-- Task: Using IN with a subquery, list the names of courses that have never had a single
--       enrollment.
-- Explanation:
--   Subquery lists every course_id that appears in ENROLLMENTS; NOT IN keeps courses missing from that list.
--   The IS NOT NULL filter inside the subquery is a safety guard: if the subquery ever returned a NULL,
--   NOT IN would return no rows at all (three-valued logic).
--   With the supplied data every course has at least one enrollment, so 0 rows is the correct result.
SELECT course_name
FROM   courses
WHERE  course_id NOT IN (SELECT course_id
                         FROM   enrollments
                         WHERE  course_id IS NOT NULL)
ORDER  BY course_name;

-- =====================================================================
-- Section E - Data Definition and Manipulation (15 pts)
-- =====================================================================

-- ---- E1 (4 pts): Add advisor_id with foreign key
-- Task: Add a new column advisor_id NUMBER to STUDENTS referencing employees(employee_id).
-- Explanation:
--   ALTER TABLE ... ADD adds the column; the inline REFERENCES clause creates the foreign key to EMPLOYEES.
--   A named constraint (fk_students_advisor) makes it easy to find or drop later.
--   Existing rows get NULL, which a foreign key allows (a student need not have an advisor).
ALTER TABLE students
  ADD (advisor_id NUMBER
       CONSTRAINT fk_students_advisor REFERENCES employees (employee_id));

-- ---- E2 (4 pts): 5% raise for Engineering
-- Task: Write an UPDATE that raises the salary of every employee in the 'Engineering' department
--       by 5%.
-- Explanation:
--   Multiply the current salary by 1.05, rounded to 2 decimals to fit NUMBER(10,2).
--   The WHERE clause limits the change to the Engineering department only; without it every employee would be updated.
--   Run this only once: running it twice would apply the raise twice.
UPDATE employees
SET    salary = ROUND(salary * 1.05, 2)
WHERE  department = 'Engineering';

-- ---- E3 (3 pts): Delete Active / grade C / score < 73
-- Task: Write a DELETE that removes enrollments with status = 'Active', grade = 'C' and score <
--       73. First write the equivalent SELECT used to preview the rows.
-- Explanation:
--   STEP 1 - preview: the SELECT uses exactly the same WHERE clause as the DELETE, so it shows precisely
--   which rows would be removed. Review this output before deleting.
--   STEP 2 - delete: identical WHERE clause. A NULL score is never < 73, so unscored rows are safe.
-- Step 1: preview the rows that will be affected
SELECT enrollment_id, student_id, course_id, grade, score, status
FROM   enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73
ORDER  BY enrollment_id;

-- Step 2: delete exactly those rows
DELETE FROM enrollments
WHERE  status = 'Active'
AND    grade  = 'C'
AND    score  < 73;

COMMIT;

-- ---- E4 (4 pts): honor_roll view
-- Task: Create a view honor_roll with full name, GPA and enrollment date of every student with
--       GPA >= 3.7, ordered by GPA descending; then write the SELECT * to check it.
-- Explanation:
--   CREATE OR REPLACE VIEW lets the script be re-run safely.
--   The view stores the query (not the data), so it always reflects current STUDENTS data.
--   Aliases (full_name) become the view's column names.
--   Then SELECT * FROM honor_roll checks the view.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM   students
WHERE  gpa >= 3.7
ORDER  BY gpa DESC;

SELECT * FROM honor_roll;

-- =====================================================================
-- Section F - Bonus (up to 5 pts extra credit)
-- =====================================================================

-- ---- F1 (5 pts): Bonus: GPA rank within enrollment cohort
-- Task: Using RANK() or DENSE_RANK(), rank students by GPA within their enrollment cohort (each
--       distinct enrollment_date). Show name, enrollment date, GPA and rank.
-- Explanation:
--   PARTITION BY enrollment_date restarts the ranking for each cohort (each distinct date).
--   ORDER BY gpa DESC ranks the highest GPA first inside each cohort.
--   RANK() gives tied students the same rank and then skips numbers (1,1,3); DENSE_RANK() would not skip.
--   The alias is gpa_rank because RANK is a reserved word.
SELECT first_name || ' ' || last_name AS full_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date
                    ORDER BY gpa DESC) AS gpa_rank
FROM   students
ORDER  BY enrollment_date, gpa_rank, full_name;