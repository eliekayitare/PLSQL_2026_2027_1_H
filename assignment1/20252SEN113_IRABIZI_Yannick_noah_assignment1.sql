-- Section A

-- A1: SELECT picks the first name, last name and email columns.
-- WHERE keeps only students with gpa 3.5 or more.
-- ORDER BY gpa DESC puts the highest gpa first.
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2: WHERE uses AND so both conditions must be true:
-- the department is Computer Science and the course has 4 credits.
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

-- A3: || joins first and last name with a space in between.
-- CASE checks the gpa from top to bottom and stops at the first true condition,
-- so 3.7 and above is Honors, 3.0 to 3.69 is Good, and the rest is Probation.
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE
         WHEN gpa >= 3.7 THEN 'Honors'
         WHEN gpa >= 3.0 THEN 'Good'
         ELSE 'Probation'
       END AS standing
FROM students
ORDER BY gpa DESC;

-- A4: LIKE '%@email.com' matches any email that ends with @email.com
-- (% means any characters before it).
-- DATE '2024-01-01' is a date literal, >= keeps dates on or after 1 Jan 2024.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;


--Section B

-- B1: GROUP BY department makes one group per department.
-- AVG(salary) gets the average salary of each group and ROUND(..., 2) keeps 2 decimals.
SELECT department AS department_name,
       ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2: LEFT JOIN keeps every course even if it has no enrollment.
-- COUNT(e.enrollment_id) counts only real enrollments, so a course with none shows 0.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

-- B3: HAVING filters groups after GROUP BY (WHERE can not use COUNT).
-- Only courses with more than 5 enrollments are shown.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5
ORDER BY enrollment_count DESC;

-- B4: JOIN links each student to their enrollments.
-- AVG ignores NULL scores. COUNT(e.score) counts only non NULL scores,
-- so HAVING COUNT(e.score) >= 1 keeps students with at least one real score.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) >= 1
ORDER BY avg_score DESC;

-- B5: MAX, MIN and AVG work on the whole table since there is no GROUP BY,
-- so the result is one row. AS gives each column a label.
SELECT MAX(gpa)           AS highest_gpa,
       MIN(gpa)           AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


--Section C

-- C1: Inner JOIN on three tables. Enrollments is linked to students by student_id
-- and to courses by course_id. Only rows that match in all tables are shown.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
JOIN students s ON e.student_id = s.student_id
JOIN courses  c ON e.course_id  = c.course_id
ORDER BY student_name, c.course_name;

-- C2: LEFT JOIN keeps all courses. The match is on the department name.
-- If no department matches, budget shows as NULL.
SELECT c.course_name,
       c.department,
       d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name
ORDER BY c.course_name;

-- C3: Self join, the employees table is used twice (e = employee, m = manager).
-- LEFT JOIN keeps employees with no manager.
-- CASE is used instead of NVL because in Oracle NULL || ' ' || NULL gives a space, not NULL.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
         WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id
ORDER BY e.employee_id;

-- C4: LEFT JOIN keeps all students, students with no enrollment get NULL on the
-- enrollments side. WHERE e.enrollment_id IS NULL keeps only those students.
-- (With the sample data this returns no rows because every student has enrollments.)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;

-- C5: First LEFT JOIN gets the manager (manager_id to employee_id).
-- Second LEFT JOIN gets all employees whose department name matches.
-- COUNT(e.employee_id) counts them and GROUP BY gives one row per department.
SELECT d.department_name,
       CASE
         WHEN m.employee_id IS NULL THEN 'No Manager'
         ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       COUNT(e.employee_id) AS employee_count
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, m.employee_id, m.first_name, m.last_name
ORDER BY d.department_id;


--Section D

-- D1: Nested subqueries with IN, no join. The inner query finds the course_id of CS202,
-- the middle one finds students enrolled in it, the outer one shows their names.
SELECT first_name || ' ' || last_name AS student_name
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

-- D2: Correlated subquery, the first subquery uses c.course_id from the outer query
-- so it runs for each course and gets that course's average score.
-- It is compared with the second subquery which is the average of all enrollments.
SELECT c.course_name
FROM courses c
WHERE (SELECT AVG(e.score)
       FROM enrollments e
       WHERE e.course_id = c.course_id)
      >
      (SELECT AVG(score)
       FROM enrollments);

-- D3: Correlated subquery, for each employee it finds the MAX salary of employees
-- in the same department (e2.department = e.department).
-- The employee is shown if their salary equals that max.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (SELECT MAX(e2.salary)
                  FROM employees e2
                  WHERE e2.department = e.department)
ORDER BY e.department;

-- D4: NOT IN keeps courses whose course_id is not in the enrollments list.
-- WHERE course_id IS NOT NULL is added because one NULL in the list makes NOT IN return nothing.
-- (With the sample data this returns no rows because every course has enrollments.)
SELECT course_name
FROM courses
WHERE course_id NOT IN (
        SELECT course_id
        FROM enrollments
        WHERE course_id IS NOT NULL
);

--Section E


-- E1: ALTER TABLE ... ADD adds the new column advisor_id.
-- CONSTRAINT ... REFERENCES makes it a foreign key to employees(employee_id).
ALTER TABLE students
ADD (advisor_id NUMBER CONSTRAINT fk_students_advisor REFERENCES employees(employee_id));

-- E2: UPDATE changes existing rows. salary * 1.05 adds 5%.
-- WHERE limits it to Engineering. COMMIT saves the change.
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
COMMIT;

-- E3 (check): SELECT with the same conditions as the DELETE,
-- to see which rows will be removed before deleting.
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3 (delete): DELETE removes the rows that match all three conditions. COMMIT saves it.
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;
COMMIT;

-- E4: CREATE OR REPLACE VIEW saves the query as a view called honor_roll.
-- It shows students with gpa 3.7 or more, highest gpa first.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4 (check): SELECT * reads everything from the view.
SELECT * FROM honor_roll;


--Section F

-- F1: RANK() is a window function. PARTITION BY enrollment_date makes each date a cohort,
-- ORDER BY gpa DESC ranks inside each cohort. Students with the same gpa get the same rank.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students
ORDER BY enrollment_date, cohort_rank;
