--A1: Lists students with GPA>= 3.5,Highest first.
-- SELECT is for picking the columns and WHERE for filtering rows and ORDER BY to sort the results
SELECT first_name, last_name, email from students
where gpa >= 3.5
order by gpa DESC;

--A2: Lists Computer Science courses worth 4 credits.
--WHERE with AND requires both conditions to be true. 
SELECT course_name, course_code, instructor from courses
WHERE department = 'Computer Science' AND credits = 4;

--A3: Displays each student's full name and academic standing based on GPA.
--|| joins text together, CASE checks conditions in order and stops at the first match.
SELECT first_name|| ' ' || last_name AS student_name,
CASE
WHEN gpa >= 3.7 THEN 'Honors'
WHEN gpa between 3.0 and 3.69 THEN 'Good'
ELSE 'Probation'
END AS standing
FROM students;

--A4: Lists students with email.com adresses enrolled from January 1, 2024.
--LIKE '%@email.com' matches  any email ending in email.com, LOWER()ignores upper or lower cases, ORDER BY sorts by enrollment date from earliest to latest
SELECT first_name || ' ' || last_name as student_name, enrollment_date
FROM students
WHERE LOWER(email) LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

--B1: Calculates average salary for each department.
--GROUP BY makes one row per department, ROUND(AVG(salary),2) gives salary rounded to 2 decimal places, ORDER BY avg_salary desc sorts from highest to lowest
SELECT department AS department_name, ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;

--B2: number of enrollments per course, icluding courses with no enrollments.
--LEFT JOIN keeps every course from the table even those with no enrollments, COUNT counts only real enrollment rows, GROUP BY gives one row per course, ORDER BY sorts from most enrollments to least.
SELECT course_name, COUNT(e.enrollment_id) as enrollment_count
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_name
ORDER BY enrollment_count DESC;

--B3: Lists courses with more than 5 enrollments.
--JOIN links each enrollment to its course, HAVING filters after grouping 
 SELECT c.course_name, COUNT (*) AS enrollment_count 
 FROM courses c JOIN enrollments e ON e.course_id = c.course_id
 GROUP BY c.course_id, c.course_name
 HAVING COUNT (*) > 5;

--B4: Calculates the average score for each student with at least one score.
--JOIN links each enrollment to its student, IS NOT NULL removes enrollments with no scores. 
SELECT s.first_name || ' ' || s.last_name AS full_name, ROUND(AVG(e.score),1) AS average_score
FROM students s Join enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;

--B5: Displays the highest, lowest and average GPA.
--MAX, MIN and AVG are aggregate functions used to find maximum, minimum and average of values respectively
SELECT MAX(gpa) as highest_gpa, MIN(gpa) as lowest_gpa, ROUND(AVG(gpa), 2) as average_gpa
FROM students;

--C1: Displays each enrollment with the student's name, course name and grade.
--INNER JOIN keeps only rows that match on both sides, || builds the full name from first and last name.
SELECT s.first_name || ' ' || s.last_name AS student_full_name, c.course_name, e.grade
FROM enrollments e 
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id;

--C2: Lists each course with the budget of its department.
--LEFT JOIN keeps all courses, if no department matches the budget shows as null. 
SELECT c.course_name, c.department, d.budget as department_budget
FROM courses c 
LEFT JOIN departments d ON d.department_name = c.department;

--C3: Displays each employee alongside their manager. 
--SELF JOIN uses same table twice under different aliases m is for manager and e for employee, CASE replaces NULL with text.
SELECT e.first_name || ' ' || e.last_name AS employee_name,
CASE
WHEN m.employee_id IS NULL THEN 'No Manager'
ELSE m.first_name || ' ' || m.last_name 
END AS manager_name
FROM employees e
LEFT JOIN employees m ON m.employee_id = e.manager_id;

--C4: Lists students with no enrollments.
--LEFT JOIN keeps every student and IS NULL finds rows with no match to the condition.
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name
FROM students s 
LEFT JOIN enrollments e ON e.student_id =  s.student_id
WHERE e.enrollment_id IS NULL;

--C5: Lists each department with its manager and number of employees.
--the first LEFT JOIN (m) finds the manager and the second one (e) finds the department's employee
SELECT d.department_name, m.first_name || ' ' || m.last_name AS manager_name,
COUNT(e.employee_id) AS employee_count FROM departments d
LEFT JOIN employees m ON m.employee_id = d.manager_id
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, m.first_name, m.last_name;

--D1: Lists students enrolled in PL/SQL Programming (CS202)
--inner query finds the course_id for CS202, the middle subquery lists the student_ids enrolled in this course, the outer query uses IN to keep students whose student id is in that list.
SELECT first_name || ' ' || last_name AS student_name
FROM students
WHERE student_id IN (SELECT student_id FROM enrollments WHERE course_id=
(SELECT course_id FROM courses WHERE course_code = 'CS202'));

--D2: Lists courses whose average score is above the overall average.
--correlated subquery recalculates the average for each course, one row at a time, the second subquery gives overall average across all enrollments.
SELECT c.course_name FROM courses c
WHERE (SELECT AVG(e.score) FROM enrollments e
WHERE e.course_id = c.course_id) > (SELECT AVG(score) FROM enrollments);

--D3: Lists employees with the highest salary in their department.
--correlated subquery compares each employee's salaryto the max in their own department
SELECT e.first_name || ' ' || e.last_name AS employee_name, e.department, e.salary
FROM employees e
WHERE e.salary = (SELECT MAX(e2.salary) FROM employees e2 
WHERE e2.department = e.department);

--D4: Lists courses that have never had an enrollment.
--subquery lists every course_id that appears in enrollment, NOT IN excludes anything in the subquery's list, IS NOT NULL keeps NOT IN working correctly.
SELECT course_name
FROM courses
WHERE course_id NOT IN (SELECT course_id FROM enrollments WHERE course_id IS NOT NULL);

--E1: Adds an advisor_id foreign key column to STUDENTS.
--ALTER TABLE creates a new column, CONSTRAINT * REFERENCES makes it a foreign key.
ALTER TABLE students
ADD advisor_id NUMBER
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

--E2: Increases the salary of Engineering employees by 5%.
--UPDATE changes existing rows, SET defines the new value (salary * 1.05)
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
ROLLBACK;

--E3(check): first Identifies the rows that would be deleted.
--SELECT here previews which rows DELETE will remove
SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C' AND score < 73;
-- DELETE remove active enrollments with grade C and score< 73
DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C' AND score < 73;
ROLLBACK;
--rollsback both E2'S update and E3's delete.


--E4: Creates a view containing honor roll students.
--CREATE OR REPLACE makes sure that a view can be ran again without an existing row, 
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
select * from honor_roll;

--F1: Rank students by GPA within their enrollment-date cohort
--PARTITION BY splits rows into groups and RANK numbers rows within each group.
Select first_name || ' ' || last_name AS student_name, enrollment_date, gpa,
RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC NULLS LAST) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
SELECT COUNT(*) FROM enrollments WHERE course_id = (SELECT course_id FROM courses WHERE course_code='CS202');