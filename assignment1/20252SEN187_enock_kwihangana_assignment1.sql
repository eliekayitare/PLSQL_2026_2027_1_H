-- A1
/*
I used a SELECT statement to retrieve the first name, last name, and email from the STUDENTS table. 
A WHERE clause filters for students with a GPA of 3.5 or higher, and ORDER BY sorts the output from highest to lowest GPA.
*/
SELECT first_name, last_name, email
FROM students
WHERE gpa >= 3.5
ORDER BY gpa DESC;

-- A2
/*
I selected the course name, course code, and instructor from the COURSES table. 
The WHERE clause filters for rows where department equals 'Computer Science' and credits equal 4 using the AND operator.
*/
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
  AND credits = 4;

-- A3
/*
I used a CASE expression to evaluate each student's GPA and assign an academic standing: 'Honors' for 3.7 and above, 
'Good' for 3.0 to 3.69, and 'Probation' for anything below 3.0.
*/
SELECT first_name || ' ' || last_name AS student_name,
       CASE 
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM students;

-- A4
/*
I selected student names and enrollment dates filtered by email domain (@email.com) using LIKE, 
combined with a date condition for enrollments on or after 01-JAN-2024, sorted by enrollment date.
*/
SELECT first_name || ' ' || last_name AS student_name, enrollment_date
FROM students
WHERE email LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date ASC;

-- B1
/*
I grouped employees by department using GROUP BY and calculated the average salary using AVG(). 
The ROUND function formats the result to 2 decimal places, ordered from highest to lowest salary.
*/
SELECT department, ROUND(AVG(salary), 2) AS avg_salary
FROM employees
GROUP BY department
ORDER BY avg_salary DESC;

-- B2
/*
I performed a LEFT JOIN from COURSES to ENROLLMENTS to ensure courses with zero enrollments remain in the report. 
COUNT(enrollments.course_id) aggregates total students per course.
*/
SELECT c.course_name, COUNT(e.course_id) AS total_enrollments
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
ORDER BY total_enrollments DESC;

-- B3
/*
I joined COURSES and ENROLLMENTS, grouped by course, and used a HAVING clause to filter out courses 
that do not have strictly more than 5 enrollments.
*/
SELECT c.course_name, COUNT(e.enrollment_id) AS total_enrollments
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id) > 5;

-- B4
/*
I joined STUDENTS and ENROLLMENTS, filtered for non-null scores, and calculated the average score 
rounded to 1 decimal place grouped by student.
*/
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

-- B5
/*
I evaluated aggregate functions MAX(), MIN(), and AVG() across the GPA column in the STUDENTS table 
to output summary statistics in a single row.
*/
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM students;

-- C1
/*
I joined ENROLLMENTS, STUDENTS, and COURSES using inner joins on primary/foreign key relationships 
to display student name, course name, and assigned grade.
*/
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM enrollments e
INNER JOIN students s ON e.student_id = s.student_id
INNER JOIN courses c ON e.course_id = c.course_id;

-- C2
/*
I used a LEFT JOIN between COURSES and DEPARTMENTS matching on department name so all courses appear 
even if department budget information is missing.
*/
SELECT c.course_name, c.department, d.budget
FROM courses c
LEFT JOIN departments d ON c.department = d.department_name;

-- C3
/*
I created a self-join on EMPLOYEES connecting manager_id to employee_id. NVL replaces NULL values 
with 'No Manager' for top-level staff.
*/
SELECT e.first_name || ' ' || e.last_name AS employee_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

-- C4
/*
I performed an anti-join using LEFT JOIN from STUDENTS to ENROLLMENTS, filtering for rows where 
the enrollment student_id IS NULL to list un-enrolled students.
*/
SELECT s.first_name || ' ' || s.last_name AS student_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;

-- C5
/*
I joined DEPARTMENTS with EMPLOYEES to obtain manager names and aggregated employee counts per department 
in a single output row per department.
*/
SELECT d.department_name,
       NVL(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
       COUNT(e.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;

-- D1
/*
I used a nested subquery structure with IN to identify students enrolled in course code 'CS202' 
without using JOIN syntax.
*/
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id IN (
        SELECT course_id FROM courses WHERE course_code = 'CS202'
    )
);

-- D2
/*
I wrote a correlated subquery that compares each course's average enrollment score against the global average score 
across all non-null enrollments.
*/
SELECT c.course_id, c.course_name
FROM courses c
WHERE (
    SELECT AVG(e.score) 
    FROM enrollments e 
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score) 
    FROM enrollments 
    WHERE score IS NOT NULL
);

-- D3
/*
I used a correlated subquery to identify employees whose salary matches the maximum salary found 
within their specific department.
*/
SELECT e.employee_id, e.first_name || ' ' || e.last_name AS employee_name, e.department, e.salary
FROM employees e
WHERE e.salary = (
    SELECT MAX(emp.salary)
    FROM employees emp
    WHERE emp.department = e.department
);

-- D4
/*
I selected courses where the course_id does not appear in the distinct list of course_ids present in the ENROLLMENTS table.
*/
SELECT course_code, course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments 
    WHERE course_id IS NOT NULL
);

-- E1
/*
I executed an ALTER TABLE statement to add an advisor_id column to STUDENTS with a foreign key constraint 
referencing EMPLOYEES(employee_id).
*/
ALTER TABLE students ADD advisor_id NUMBER REFERENCES employees(employee_id);

-- E2
/*
I wrote an UPDATE statement that multiplies employee salaries by 1.05 for staff working in the 'Engineering' department.
*/
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';

-- E3
/*
I first wrote a SELECT statement to verify target rows, followed by a DELETE statement removing active enrollments 
with a grade of 'C' and a score under 73.
*/
-- Verification SELECT:
SELECT * FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- DELETE Statement:
DELETE FROM enrollments 
WHERE status = 'Active' AND grade = 'C' AND score < 73;

-- E4
/*
I created a view named honor_roll containing students with a GPA of 3.7 or higher sorted descending, 
followed by a query to verify view contents.
*/
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- View Verification Query:
SELECT * FROM honor_roll;

-- F1
/*
I used the DENSE_RANK() window function partitioned by enrollment_date to rank students by GPA 
within their respective enrollment cohorts.
*/
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;