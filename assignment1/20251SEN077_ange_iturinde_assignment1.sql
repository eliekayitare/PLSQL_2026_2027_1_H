
-- A1:Filter students by GPA threshold, sort by descending
select first_name, last_name, email
from students
where gpa >=3.5
order by gpa DESC;
--A2:department and credits are columns directly on courses, no join needed
select course_name, course_code, instructor
from courses
where department ='Computer Science'
AND credits = 4;
--A3:CASE evaluates top to bottom; first matching condition wins
select first_name, last_name,
CASE
WHEN gpa >=3.7 THEN 'Honors'
WHEN gpa >= 3.0 THEN 'Good'
ELSE 'Probation'
END AS standing
from students;
--A4: Students with email.com domain, enrolled on/after 1-jan-2024
--I used LIKE with % to show emails ending in @email.com regardless of what comes before it.
select first_name, last_name,enrollment_date
from students
where email LIKE '%@email.com'
AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;

--B1:GROUP BY department, aggregate with AVG, ROUND to 2 decimals
select department, ROUND(AVG(salary),2) as avg_salary
from employees 
GROUP BY department
ORDER BY avg_salary DESC;
--B2:LEFT JOIN keeps courses with no matching enrollment rows (count = 0)
select c.course_id, c.course_name, COUNT(e.enrollment_id)AS enrollment_count
from courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
order by enrollment_count DESC;
--B3:HAVING filters AFTER aggregation
select c.course_id, c.course_name, COUNT(e.enrollment_id) AS enrollment_count
from courses c
JOIN enrollments e ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_name
HAVING COUNT(e.enrollment_id)> 5;
--B4: Filtering e.score IS NOT NULL before grouping naturally excludes students with only NULL scores
select s.student_id, s.first_name|| ' ' || s.last_name AS full_name, ROUND(AVG(e.score),1) as avg_score
from students s
JOIN enrollments e ON s.student_id = e.student_id
where e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name;
--B5: find highest, lowest, and average GPA across all students in one query
--MAX, MIN, AVG can all run in asingle query since they are independent aggregate functions. 
select MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, ROUND(AVG(gpa),2) AS avg_gpa
from students;

--C1: List each enrollment as full name ,course name and grade using an inner join across students,enrollments,courses
-- chain two inner joins-- first link enrollments to students, then link the same query to courses. 
select s.first_name || ' ' || s.last_name AS full_name, c.course_name, e.grade
from enrollments e
INNER JOIN students s ON s.student_id = e.student_id
INNER JOIN courses c ON c.course_id = e.course_id;
--C2:courses.department stores a name string; match it to departments.department_name
--LEFT JOIN so courses without a matching department row still appear (budget = NULL)
select c.course_name, d.budget
from courses c
LEFT JOIN departments d ON c.department = d.department_name;

--C3:JOIN employees to it'self:e= the employee, m= their manager
--left join so employees with manager_id = NULL still appear
-- and we used CASE so that we can name the place were we have  null in manager's name  to NO Manager.
select e.first_name || ' ' || e.last_name AS employee_name,
CASE 
WHEN m.employee_id IS NULL THEN 'NO Manager'
else m.first_name || ' ' || m.last_name
end as manager_name
from employees e
LEFT JOIN employees m ON  e.manager_id = m.employee_id;

--C4: LEFTJOIN then keep only rows where the enrollment is NULL
select s.student_id, s.first_name || ' ' || s.last_name AS student_name
from students s 
LEFT JOIN enrollments e ON s.student_id = e. student_id
where e.enrollment_id IS NULL;

--C5:for each department, show department name, manager's name and count of employees in that department
-- two left joins off the same departments table --one to find the manager by employee_id and another one to count staff by matching the department name string.
select d.department_name, nvl(m.first_name || ' ' || m.last_name, 'No Manager') AS manager_name,
COUNT(emp.employee_id) AS employee_count
from departments d
LEFT JOIN employees m ON d.manager_id = m.employee_id
LEFT JOIN employees emp ON emp.department =d.department_name
GROUP BY d.department_name, m.first_name, m.last_name;

--D1:using a subquery ,list names of students enrolled in "PL/SQL Programming" 
--nest two subqueries -- inner most finds the course_id for CS202 ,middle uses that ID to pull matching student_ids from 
--enrollments , outer query resolves those ids IDS to actual student names.
select  first_name, last_name
from students
where student_id IN (select student_id 
from enrollments where course_id = (select course_id from courses where course_code = 'CS202'));

--D2: the  inner subquery re-runs for each  course
select c.course_name
from courses c
where (select AVG(e.score) from enrollments e where e.course_id = c.course_id)
> (select AVG(score) from enrollments);

--D3:Find the employee(s) salary with the highest salary in their own department, using correlated subquery
--alias emloyees twice (e and e2) so the inner MAX can be comparing salary = that max naturally allows ties to both appear.
select e.first_name, e.last_name,e.department, e.salary
from employees e
where e.salary =( select MAX(e2.salary) from employees e2
where e2.department =e.department);

--D4:Using IN with a subquery , list the names of courses that have never had enrollments
--the subquery builds a list of every course_id that appears at least once in enrollments
--the outer query then keeps only courses whose ID is absent  from that list. 
select course_name
from courses
where  course_id NOT IN (select course_id from enrollments 
where course_id is NOT null);

--E1:Add advisor_id column to STUDENTS table,referencing employees(employee_id)
-- alter table adds anew  column and references ties it to employees.
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);


--E2:Raise salary of every employee in the Engineering department by 5%
--UPDATES with salary *1.05 re-runs each matching row's salary in place; WHERE restricts the change to only that department
--so no one else's salary is touched.
UPDATE employees
SET salary = salary * 1.05
where department = 'Engineering';
select first_name, last_name, salary
from employees
where department = 'Engineering';

--E3: step 1 let us first check exactly which rows will be deleted
select *
from enrollments 
where status ='Active' AND grade ='C' AND score < 73;
--step2 after confirming now let us run the DELETE  with the same condition
DELETE FROM enrollments
where status ='Active' AND grade = 'C' AND score < 73;

--E4:create a view showing full name ,GPA, enrollment date of students with GPA >=3.7,ordered by GPA DESC.
--CREATE VIEW wraps a SELECT  as avirtual table so this exact query can be reused later by selecting from honor_roll,
--instead of retyping the filter  and sort every time.
CREATE OR REPLACE VIEW honor_roll AS 
select first_name || ' ' || last_name AS full_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa DESC;
--let us check our view table
select * from honor_roll;

--F1: PARTITION  BY creates one "group" per distinct enrollment_date
--RANK() orders within each group by GPA, highest first
select first_name || ' ' || last_name AS student_name, enrollment_date, gpa,
RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS gpa_rank
from students;











