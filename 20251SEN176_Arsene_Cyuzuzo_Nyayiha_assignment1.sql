
-- SECTION A:

-- A1: Students with a GPA of 3.5 or higher,
-- ordered from highest to lowest GPA.

SELECT first_name,
       last_name,
       email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- A2:  Computer Science courses with 4 credits.

SELECT course_name,
       course_code,
       instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;


-- A3: Classify students as Honors, Good, or Probation.

SELECT first_name,
       last_name,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;


-- A4:Students with email.com addresses who enrolled
-- on or after 1 January 2024.

SELECT first_name,
       last_name,
       enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;

-- Section B

-- B1: Average salary per department
SELECT department,
       ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;


-- B2: Enrollment count per course, including courses with zero enrollments
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;


-- B3: Courses with more than 5 enrollments
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM courses c
JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;


-- B4: Average score for students with at least one non-NULL score
SELECT s.first_name || ' ' || s.last_name AS full_name,
       ROUND(AVG(e.score), 1) AS average_score
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name
HAVING COUNT(e.score) > 0;


-- B5: Highest, lowest, and average student GPA
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;


-- Section C

-- C1: Join students, enrollments, and courses
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s
    ON e.student_id = s.student_id
INNER JOIN courses c
    ON e.course_id = c.course_id;


-- C2: Include every course and its department budget
SELECT c.course_name,
       d.budget
FROM courses c
LEFT JOIN departments d
    ON c.department = d.department_name;


-- C3: Join employees to their managers
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       CASE
           WHEN m.employee_id IS NULL THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name
FROM employees e
LEFT JOIN employees m
    ON e.manager_id = m.employee_id;


-- C4: Find students with no enrollments
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.enrollment_id IS NULL;


-- C5: Join departments to managers and employee counts
SELECT d.department_name,
       m.first_name || ' ' || m.last_name AS manager_name,
       NVL(ec.employee_count, 0) AS employee_count
FROM departments d
LEFT JOIN employees m
    ON d.manager_id = m.employee_id
LEFT JOIN (
    SELECT department,
           COUNT(*) AS employee_count
    FROM employees
    GROUP BY department
) ec
    ON d.department_name = ec.department;
    
-- Section D

-- D1: Find students enrolled in CS202 using a subquery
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


-- D2: Find courses with an average score above the overall average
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


-- D3: Find employees with the highest salary in their department
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       e.department,
       e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM employees e2
    WHERE e2.department = e.department
);


-- D4: Find courses with no enrollments using IN and a subquery
SELECT course_name
FROM courses
WHERE course_id IN (
    SELECT course_id
    FROM courses
    MINUS
    SELECT course_id
    FROM enrollments
);


-- Section E

-- E1: Add an advisor reference to students
ALTER TABLE students
ADD (
    advisor_id NUMBER,
    CONSTRAINT fk_students_advisor
        FOREIGN KEY (advisor_id)
        REFERENCES employees(employee_id)
);


-- E2: Increase Engineering employees' salaries by 5%
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';


-- E3: Check enrollments before deleting them
SELECT *
FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3: Delete the matching enrollments
DELETE FROM enrollments
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;


-- E4: Create the honor roll view
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
-- E4: Create the honor roll view
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4: Check the honor roll view
SELECT *
FROM honor_roll;

-- Section F

-- F1: Rank students by GPA within each enrollment cohort
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank,
       DENSE_RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS dense_gpa_rank
FROM students
ORDER BY enrollment_date, gpa DESC;



COMMIT;




