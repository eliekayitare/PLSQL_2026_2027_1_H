-- ==========================================================
-- lecturer worksheet
-- Run A-D and F freely. Sections E1-E4 CHANGE the database.
-- In SQL Developer: Ctrl+Enter runs one query or selected text.
-- ==========================================================


-- ==========================================================
-- SECTION A: Filtering, sorting, and expressions
-- ==========================================================

-- A1. Students with GPA 3.5 or higher
-- I used WHERE gpa >= 3.5 because it makes the result show only students with a high GPA.
-- I used ORDER BY gpa DESC because it makes the best GPA come first.
SELECT first_name, last_name, email, gpa
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- A2. Four-credit Computer Science courses
-- I used WHERE with AND because it makes both rules true at the same time.
-- I used department = 'Computer Science' and credits = 4 because it makes the list small and exact.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;


-- A3. Student standing using CASE
-- I used CASE because it makes a new word (Honors, Good, or Probation) from the GPA number.
-- I used AS standing because it makes the new column have a clear name.
SELECT first_name, last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;


-- A4. Students with email.com addresses enrolled on or after January 1, 2024
-- I used SUBSTR and INSTR because it makes the text after the @ sign easy to cut out.
-- I used LOWER and DATE '2024-01-01' because it makes the match ignore capital letters and check the date.
SELECT first_name, last_name, email, enrollment_date
FROM students
WHERE LOWER(SUBSTR(email, INSTR(email, '@') + 1)) = 'email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


-- ==========================================================
-- SECTION B: Aggregation and grouping
-- ==========================================================

-- B1. Average salary by department
-- I used AVG and GROUP BY because it makes one average salary for each department.
-- I used ROUND(..., 2) because it makes the number show only 2 decimal places.
SELECT department, ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;


-- B2. Enrollment count for every course, including courses with none
-- I used LEFT JOIN because it makes every course show, even if nobody joined it.
-- I used COUNT(e.enrollment_id) because it makes empty courses show 0, not 1.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;


-- B3. Courses with more than five enrollments
-- I used HAVING because it makes the filter work after the counting is done.
-- I used JOIN (not LEFT JOIN) because it makes only courses with enrollments appear.
SELECT c.course_name, COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;


-- B4. Average non-NULL score per student
-- I used WHERE e.score IS NOT NULL because it makes empty scores get skipped.
-- I used || ' ' || because it makes first name and last name join into one full name.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;


-- B5. Highest, lowest, and average GPA
-- I used MAX, MIN, and AVG because it makes the top, bottom, and middle GPA in one row.
-- I used ROUND because it makes the average GPA short and neat.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


-- ==========================================================
-- SECTION C: Joins
-- ==========================================================

-- C1. Each enrollment with student, course, and grade
-- I used INNER JOIN because it makes only rows that match in all tables show up.
-- I used two joins because it makes student name, course name, and grade appear together.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s ON s.student_id = e.student_id
INNER JOIN courses c ON c.course_id = e.course_id;


-- C2. Every course and its department budget, if matched
-- I used LEFT JOIN because it makes every course show, even with no matching department.
-- I used ON d.department_name = c.department because it makes each course find its budget.
SELECT c.course_name, c.department, d.budget
FROM courses c
LEFT JOIN departments d
       ON d.department_name = c.department;


-- C3. Employees and their managers
-- I used a self join (employees twice) because it makes an employee find their manager in the same table.
-- I used NVL because it makes 'No Manager' show when the manager is empty.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;


-- C4. Students with no enrollments, using a join
-- I used LEFT JOIN because it makes all students show, even those with no enrollment.
-- I used WHERE e.enrollment_id IS NULL because it makes only the students with no match stay.
SELECT s.first_name, s.last_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;


-- C5. Each department, manager, and employee count
-- I used two LEFT JOINs because it makes the manager and the employees connect to each department.
-- I used COUNT and GROUP BY because it makes one row per department with its number of employees.
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name
ORDER BY d.department_name;


-- ==========================================================
-- SECTION D: Subqueries
-- ==========================================================

-- D1. Students enrolled in PL/SQL Programming (CS202), using subqueries
-- I used IN with subqueries because it makes the query go step by step: course, then enrollments, then students.
-- I used course_code = 'CS202' because it makes the search start from the right course.
SELECT first_name, last_name
FROM students
WHERE student_id IN (
    SELECT student_id
    FROM enrollments
    WHERE course_id IN (
        SELECT course_id
        FROM courses
        WHERE course_code = 'CS202'
    )
);


-- D2. Courses whose average enrollment score is above the overall average score
-- I used a subquery for each course average because it makes every course get its own average score.
-- I used a second subquery for the overall average because it makes a fair number to compare with.
SELECT c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score)
    FROM enrollments
);


-- D3. Employees with the highest salary in their department
-- I used a correlated subquery because it makes the MAX salary be found for each employee's own department.
-- I used salary = MAX(...) because it makes only the top earner in each department stay.
SELECT e.first_name, e.last_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);


-- D4. Courses that have never had an enrollment, using IN
-- I used MINUS because it makes all course IDs lose the ones that appear in enrollments.
-- I used IN because it makes the main query keep only those left-over courses.
SELECT course_name
FROM courses
WHERE course_id IN (
    SELECT c.course_id
    FROM courses c
    MINUS
    SELECT e.course_id
    FROM enrollments e
);


-- ==========================================================
-- SECTION E: Data definition and manipulation
-- WARNING: These statements CHANGE your schema or data.
-- Run them only when you are ready.
-- ==========================================================

-- E1. Add advisor_id with a reference to employees
-- I used ALTER TABLE ... ADD because it makes a new column appear in the students table.
-- I used REFERENCES employees(employee_id) because it makes sure an advisor must be a real employee.
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);


-- E2. Raise Engineering salaries by 5%
-- I used UPDATE with salary * 1.05 because it makes each salary 5% bigger.
-- I used WHERE department = 'Engineering' because it makes only Engineering employees change.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E2 check: look at the new salaries
-- I used SELECT after the UPDATE because it makes me see the new salaries.
-- I used the same WHERE because it makes sure I look at the same rows I changed.
SELECT first_name, last_name, department, salary
FROM employees
WHERE department = 'Engineering';


-- E3 step 1. Preview the rows that will be deleted
-- I used SELECT first because it makes me see the rows before I delete them.
-- I used the same WHERE rules as the DELETE because it makes the preview match exactly.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3 step 2. Delete those rows (only if the preview looks right)
-- I used DELETE because it makes the matching enrollments go away.
-- I used a strong WHERE because it makes sure no other rows are deleted.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3 step 3. Save the changes
-- I used COMMIT because it makes my changes permanent in the database.
-- I run it last because it makes me check everything before saving.
COMMIT;


-- E4 step 1. Create the honor roll view
-- I used CREATE OR REPLACE VIEW because it makes a saved query that acts like a small table.
-- I used WHERE gpa >= 3.7 because it makes the view hold only honor students.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7;

-- E4 step 2. Query the honor roll view
-- I used ORDER BY gpa DESC here because it makes the best GPA come first.
-- I put ORDER BY in this query (not the view) because Oracle views do not promise any row order.
SELECT *
FROM honor_roll
ORDER BY gpa DESC;


-- ==========================================================
-- SECTION F: Bonus window function
-- ==========================================================

-- F1. Rank students by GPA within each distinct enrollment date
-- I used RANK() OVER because it makes a rank number for each student without hiding any rows.
-- I used PARTITION BY enrollment_date because it makes the ranking start again for each date.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS cohort_rank
FROM students
ORDER BY enrollment_date, cohort_rank;
