-- A1
/*
I have used select statement to get the names and emails of students from the students table. I have also used a where clause to filter for students with a gpa of 3.5 and above. Finally, I have used an order by clause to sort the results from highest to lowest gpa.
*/
SELECT first_name, last_name, email
FROM students
WHERE gpa>=3.5
ORDER BY gpa DESC;
-- A2
/*
I have used select statement to get the names, codes, and instructors of courses from the courses table. I have also used a where clause to filter for courses in the Computer Science department. Finally, I have used an And to add a filter for courses with 4 credits.
*/
SELECT course_name, course_code, instructor
FROM courses
WHERE department = 'Computer Science'
AND credits = 4;
-- A3
/*
I have used a case statement to categorize students based on their gpa, if the gpa is 3.7 or above, they are categorized as 'Honors', if the gpa is between 3.0 and 3.69, they are categorized as 'Good', otherwise they are categorized as 'Probation'.
*/
SELECT first_name,
case
when gpa>=3.7 then 'Honors'
when gpa>=3.0 then 'Good'
else 'Probation'
end as standing
from students;
-- A4
/*
I have used a select statement to get the first names and enrollment dates of students from the students table. I have also used a where clause to filter for students with email addresses ending in 'email.com' and enrollment dates on or after January 1, 2024. Finally, I have used an order by clause to sort the results by enrollment date.
*/
SELECT first_name, enrollment_date
from students
where email like '%email.com'
and enrollment_date>=DATE '2024-01-01'
order by enrollment_date;
-- B1
/*
I have used a SELECT to get department name and then used the AVG function to calculate the average salary of employees in each department. I have also used the ROUND function to round the average salary to 2 decimal places. Finally, I have used a GROUP BY clause to group the results by department and an ORDER BY clause to sort the results by average salary in descending order.
*/
SELECT department,
ROUND(AVG(salary), 2) AS average_salary
FROM employees
GROUP BY department
ORDER BY average_salary DESC;
-- B2
/*
I have used a SELECT statement to get the course name and the count of enrollments for each course. I have also used a LEFT JOIN to include all courses, even if they have no enrollments. Finally, I have used a GROUP BY clause to group the results by course and an ORDER BY clause to sort results by enrollment count in descending order.
*/
SELECT c.course_name,
COUNT(e.course_id) AS enrollment_count
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;
-- B3
/*
I have used a SELECT statement to get the course name. I used a JOIN to combine the courses and enrollments tables based on course_id. I have also used a GROUP BY clause to group the results by course name and a HAVING clause to filter for courses with more than 5 enrollments.
*/
SELECT c.course_name
From courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_name
HAVING COUNT(e.course_id) > 5;
-- B4
/*
I have used SELECT to get first_name and last_name, concatenated them to form a full_name, also calculated the average score for each student rounded to 1 decimal place. I have used a RIGHT JOIN to include all students, even if they have no enrollments. Finally, I have used a GROUP BY clause to group the results by student_id, first_name, and last_name.
*/
SELECT s.first_name || ' ' || s.last_name AS full_name,
ROUND(AVG(e.score), 1) AS average_score
FROM students s
RIGHT JOIN enrollments e ON s.student_id = e.student_id
GROUP BY s.student_id, s.first_name, s.last_name;
-- B5
/*
I have used SELECT to display the highest found using MAX, lowest found using MIN, and average GPA of all students.
*/
SELECT MAX(gpa) AS highest_gpa,
MIN(gpa) AS lowest_gpa,
ROUND(AVG(gpa), 2) AS average_gpa
FROM students;
-- C1
/*
I have used a SELECT statement to get the first name and last name of each student, concatenated them to form a full name, and also included the course name and grade for each enrollment using INNER JOINs.
*/
SELECT s.first_name || ' ' || s.last_name AS full_name,
c.course_name, e.grade
from students s
INNER JOIN enrollments e ON e.student_id = s.student_id
INNER JOIN courses c ON e.course_id = c.course_id;
-- C2
/*
I have used a SELECT statement to get the course name, department name, and department budget for each course. I have used a LEFT JOIN to include all courses, even if they don't have a corresponding department budget.
*/
SELECT c.course_name, d.department_name, d.budget
FROM courses c
left join departments d on c.department = d.department_name;
-- C3
/*
I have used SELECT to get the first name of employees and their manager's first name. I have used a LEFT JOIN to include all employees, even if they don't have a manager. I have also used NVL to display 'No Manager' for employees without a manager.
*/
SELECT e.first_name,
NVL(m.first_name, 'No Manager') AS manager_name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;
-- C4
/*
I have used a SELECT statement to get the first names of students who are not enrolled in any courses. I have used a LEFT JOIN to include all students, even if they don't have any enrollments. I have also used a WHERE clause to filter for students with no enrollments.
*/
SELECT s.first_name
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id
WHERE e.student_id IS NULL;
-- C5
/*
I have used a SELECT statement to get the department name, the first name of the department manager, and the number of employees in each department. I have used a JOIN to link the departments and employees tables, and a GROUP BY to group the results by department name and manager first name.
*/
SELECT d.department_name,
mgr.first_name AS manager_name,
COUNT(emp.employee_id) AS total_employees
FROM departments d
LEFT JOIN employees mgr ON d.manager_id = mgr.employee_id
LEFT JOIN employees emp ON d.department_name = emp.department
GROUP BY d.department_id, d.department_name, mgr.first_name;
-- D1
/*
I have used SELECT to get names of students enrolled in the course with course code 'CS202'. I have used a subquery to first get the course_id for 'CS202' from the courses table, then used that course_id to find student_ids from the enrollments table, and finally used those student_ids to get the first and last names from the students table.
*/
SELECT first_name, last_name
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
-- D2
/*
The inner most SELECT returns the average score of all enrollments. The middle SELECT returns the average score for each course. The outer SELECT compares the average score of each course to the overall average score and returns the names of courses with an average score higher than the overall average.
*/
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
-- D3
/*
The inner SELECT returns the maximum salary for each department. The outer SELECT compares each employee's salary to the maximum salary of their respective department and returns the first names of employees who have the highest salary in their department.
*/
SELECT e.first_name
FROM employees e
WHERE e.salary = (
    SELECT MAX(emp.salary)
    FROM employees emp
    WHERE emp.department = e.department
);
-- D4
/*
The inner SELECT returns a list of all course IDs that have at least one enrollment. The outer SELECT returns the names of courses whose IDs are NOT IN that list.
*/
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT course_id
    FROM enrollments
    WHERE course_id IS NOT NULL
);
-- E1
/*
I have used ALTER TABLE statement to add a new column named advisor_id to the students table. I have also added a foreign key constraint named fk_students_advisor that references the employee_id column in the employees table. This makes sure that any value entered in the advisor_id column of the students table must exist in the employee_id column of the employees table.
*/
ALTER TABLE students
ADD advisor_id NUMBER
CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);
-- E2
/*
I used UPDATE to update employees table to. The SET clause multiplies the current salary by 1.05, and the WHERE clause filters for employees in the 'Engineering' department.
*/
UPDATE employees
SET salary = salary * 1.05
WHERE department = 'Engineering';
-- E3
/*
I used SELECT to get every record of enrollment, then used a WHERE clause to filter status, grade, and score then in step 2 I Deleted the records that met the same criteria.
*/
-- Step 1: Verification SELECT
SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
-- Step 2: Target DELETE Statement
DELETE FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
-- E4
/*
I created a view, which is a virtual table, named honor_roll that displays the full name, GPA, and enrollment date of students with a GPA of 3.7 or higher.
*/
-- Create View Statement
CREATE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
gpa,
enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
/*
Now here I Selected the records from the honor_roll view to verify that it was created
*/
-- Verification SELECT Statement
SELECT * FROM honor_roll;

DROP TABLE ENROLLMENTS;
DROP sequence ENROLLMENTS_SEQ;














