-- SECTION A

-- A1. OBJECTIVE: Retrieve the contact details of top-performing students.
-- STRATEGY: Filters the 'students' table for GPA >= 3.5 and sorts results from highest to lowest GPA.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2. OBJECTIVE: List specific 4-credit courses belonging to the Computer Science department.
-- STRATEGY: Applies a dual-condition WHERE clause filtering by department name and credit value.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science' AND credits = 4;

-- A3. OBJECTIVE: Categorize student academic standing based on their GPA thresholds.
-- STRATEGY: Evaluates individual GPAs using conditional CASE logic to assign custom performance labels.
SELECT first_name || ' ' || last_name AS student_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa BETWEEN 3.0 AND 3.69 THEN 'Good'
           WHEN gpa < 3.0 THEN 'Probation'
           ELSE 'Invalid'
       END AS student_category
FROM students;

-- A4. OBJECTIVE: Identify specific external domain sign-ups since the start of 2024.
-- STRATEGY: Extracts names and registration dates using text pattern matching (LIKE) and date filtering.
SELECT first_name || ' ' || last_name AS Name, enrollment_date
FROM students
WHERE email LIKE '%.com' AND enrollment_date >= '1-JAN-2024'
ORDER BY enrollment_date;

-- SECTION B

-- B1. OBJECTIVE: Calculate the baseline average compensation paid across different departments.
-- STRATEGY: Uses the AVG aggregation function combined with GROUP BY, rounding outcomes to two decimal places.
SELECT department, ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY AVG(salary) DESC;

-- B2. OBJECTIVE: Show total registration counts across all individual academic courses.
-- STRATEGY: Applies a LEFT JOIN to preserve courses with zero registrations while running an aggregate COUNT.
SELECT c.course_name, COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name
ORDER BY COUNT(e.course_id) DESC;

-- B3. OBJECTIVE: Isolate popular courses that exceed a critical volume of active students.
-- STRATEGY: Applies a HAVING clause to post-filter grouped data based on aggregate row counts.
SELECT c.course_name, COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_name
HAVING COUNT(e.course_id) > 5;

-- B4. OBJECTIVE: Find student GPA metrics across graded assignments.
-- STRATEGY: Joins personal files with course metrics, filtering out non-graded items during GROUP BY aggregation.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
GROUP BY s.first_name, s.last_name
HAVING AVG(e.score) >= 1;

-- B5. OBJECTIVE: Provide a single-row system dashboard overview of global student GPAs.
-- STRATEGY: Executes simultaneous MAX, MIN, and AVG statistical functions over the entire student dataset.
SELECT MAX(gpa) AS highest, MIN(gpa) AS lowest, AVG(gpa) AS average_gpa
FROM students;

-- SECTION C

-- C1. OBJECTIVE: Generate an interactive grade sheet connecting names, classes, and performance marks.
-- STRATEGY: Connects records cleanly across three relational tables using standard INNER JOIN matching.
SELECT s.first_name || ' ' || s.last_name AS full_name, c.course_name, e.grade
FROM enrollments e
JOIN courses c ON c.course_id = e.course_id
JOIN students s ON s.student_id = e.student_id;

-- C2. OBJECTIVE: Map out organizational course offerings alongside corporate funding boundaries.
-- STRATEGY: Employs a LEFT JOIN matching text names to keep all courses visible if their department has no budget.
SELECT c.course_name, d.budget, d.department_name
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3. OBJECTIVE: Map out clear supervisor management relationships within staff networks.
-- STRATEGY: Connects the employee table to itself (Self-Join) while replacing empty entries using NVL.
SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
       NVL(mng.first_name || ' ' || mng.last_name, 'No manager') AS manager_name
FROM employees emp
LEFT JOIN employees mng ON emp.employee_id = mng.employee_id;

-- C4. OBJECTIVE: Find missing-in-action students who have no active class sign-ups.
-- STRATEGY: Leverages a LEFT JOIN combined with an IS NULL filter to isolate records lacking connection pairs.
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.student_id IS NULL;

-- C5. OBJECTIVE: Compile department overviews detailing leadership and employee footprint.
-- STRATEGY: Uses regular table joining methods grouped by identity keys to securely tally headcount columns.
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,  -- This creates the manager's name
       COUNT(e.employee_id) AS employee_count
FROM departments d
JOIN employees m ON d.manager_id = m.employee_id
JOIN employees e ON d.department_name = e.department        
GROUP BY d.department_name, m.first_name, m.last_name;

-- SECTION D

-- D1. OBJECTIVE: Locate class rosters for targeted courses without executing a standard table join.
-- STRATEGY: Passes criteria down across operational levels using nested, multi-tiered IN subqueries.
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id = (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);

-- D2. OBJECTIVE: Find high-performing courses whose testing baseline beats typical company averages.
-- STRATEGY: Uses a correlated subquery to isolate course averages against a global baseline value.
SELECT c.course_name, c.course_code
FROM courses c
WHERE (
    -- Correlated subquery: Calculates the average score for THIS specific course
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    -- Non-correlated subquery: Calculates the overall baseline average score across all courses
    SELECT AVG(score)
    FROM enrollments
);

-- D3. OBJECTIVE: Highlight top-tier earner exceptions inside distinct department networks.
-- STRATEGY: Evaluates salary metrics row-by-row via a correlated subquery calculating department maximums.
SELECT emp_outer.first_name || ' ' || emp_outer.last_name AS employee_name,
       emp_outer.department,
       emp_outer.salary
FROM employees emp_outer
WHERE emp_outer.salary = (
    -- Correlated subquery: Calculates the max salary ONLY for the current row's department
    SELECT MAX(emp_inner.salary)
    FROM employees emp_inner
    WHERE emp_inner.department = emp_outer.department
);

-- D4. OBJECTIVE: Audit instructional records for course shells missing student interest.
-- STRATEGY: Uses an uncorrelated subquery checking for structural reference presence via NOT IN.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    -- Subquery: Collects IDs of all courses that have at least one enrollment
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);

-- SECTION E   

-- E1. OBJECTIVE: Establish a data tracking bridge connecting assigned student mentors to core staff.
-- STRATEGY: Executes an ALTER TABLE operation injecting a foreign key constraint linking back to employee tables.
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees (employee_id);

-- E2. OBJECTIVE: Deploy mandated compensation scaling adjustments targeting engineering divisions.
-- STRATEGY: Updates rows selectively inside targeted operational departments using an inline multiplier.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3. OBJECTIVE: Safe deletion workflow: Preview targets first, then execute the removal.
-- STRATEGY: Run a diagnostic SELECT statement to preview targeted rows, followed by the matching DELETE command.

-- Step 1: Confirmation Query
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- Step 2: Delete
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E4. OBJECTIVE: Publish an abstract, auto-updating portal tracking exceptional honor students.
-- STRATEGY: Builds a virtual database VIEW grouping key performance metrics together.
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- SECTION F
-- F1. OBJECTIVE: Run relative peer-group standing evaluations divided by active intake periods.
-- STRATEGY: Applies a window function using DENSE_RANK() PARTITION BY tracking cohorts by enrollment dates.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY TRUNC(enrollment_date) ORDER BY gpa DESC) AS cohort_gpa_rank
FROM students;