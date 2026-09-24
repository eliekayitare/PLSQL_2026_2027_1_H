--SECTION A
-- Question 1: About displaying students's names and email whose GPA is 3.5 or higher.
-- Selects the student's first name, last name, email, and GPA.
select first_name, last_name, email, gpa from students where gpa >= 3.5 order by gpa desc;

-- Question 2: Displays courses offered by the Computer Science department that have 4 credits
-- Shows the course name, course code, and instructor.
select course_name, course_code, instructor from courses where credits = 4 and department = 'Computer Science';

-- Question 3: Categorize students according to their GPA using case.
-- the gpa category will be displayed in another column called gpa_category
select first_name, last_name, gpa, 
case
when gpa>=3.7 then 'Honors'
when gpa between 3.0 and 3.69 then 'Good'
when gpa<3.0 then 'Probation'
else 'INVALID CATEGORY'
end as gpa_category
from students;

--Question 4: Find students whose email ends with the domain email.com and who enrolled on or after 1 January 2024.
--It will show names and enrollment date
select first_name, last_name, email, enrollment_date from students where email like '%email.com' and enrollment_date >= date '2024-01-01';

--SECTION B
--Question 1: Calculate the average salary for each department
--d and e are table aliases
--FROM departments d starts with the DEPARTMENTS table.
-- JOIN employees e combines department and employee information.
-- ON specifies the condition used to match the two tables.
-- GROUP BY creates one group for each department name.
-- ORDER BY average_salary DESC displays the highest average first.
select d.department_name,round(avg(e.salary),2) as average_salary
from departments d 
join employees e
on d.manager_id = e.manager_id
group by d.department_name
order by average_salary desc;

--Question 2: Count enrollments for every course, including courses that have zero enrollments. It will display course's names and their number of enrollments
--A LEFT JOIN is used so every course remains in the result, even when no enrollment matches that course.
select c.course_name , count(e.course_id) as enrollment_number
from courses c
left join enrollments e
on c.course_id = e.course_id
group by c.course_name, e.course_id
order by enrollment_number desc;

--Question 3: Find courses with more than 5 enrollments.
--COUNT(e.course_id) calculates the number of enrollments.
--LEFT JOIN keeps courses even when they have no enrollments.
--GROUP BY groups rows by course.
--HAVING filters GROUP BY results after the counting has occurred.
--COUNT(e.course_id) > 5 keeps only courses with more than 5 enrollments.
select c.course_name, count(e.course_id) as enrollment_count
from courses c
left join enrollments e
on c.course_id = e.course_id
group by c.course_name, e.course_id
having count(e.course_id)>5;

--Question 4: Calculating each student's average enrollment score, and will also show the student's names
--JOIN connects STUDENTS with ENROLLMENTS using student_id.
--GROUP BY creates one group for each student's name.
--HAVING COUNT(e.score) > 0 ensures that the student has at least one enrollment with a non-NULL score.
select s.first_name || ' ' || s.last_name as full_names, round(avg(e.score), 1) as average_score
from students s
join enrollments e
on s.student_id = e.student_id
group by s.first_name, s.last_name
having count(e.score) >0;

--Question 5: Finding the highest, lowest, and average GPA.
--the query will return one row containing the overall values
select  max(gpa) as highest_gpa , min(gpa) as lowest_gpa , avg(gpa) as average_gpa
from students;

--SECTION C:

--Question1: Displays each enrollment with the student's full name, course name, and grade.
--The first JOIN connects a student to their enrollment using student_id.
--The second JOIN connects an enrollment to its course using course_id.
--a JOIN returns only rows where matching records exist in both joined tables.
select s.first_name || ' ' || s.last_name as full_names, c.course_name, e.grade
from students s
join enrollments e
on s.student_id = e.student_id
join courses c
on e.course_id = c.course_id;

--Question 2: Display every course' s name and the budget of its department.
-- c represents COURSES and d represents DEPARTMENTS.
--LEFT JOIN is used because every course must be included, even when there is no matching department budget.
-- The tables are matched using courses.department and departments.department_name.
select c.course_name,d.budget
from courses c
left join departments d
on c.department = d.department_name
group by c.course_name , d.budget;

--Question 3: Displaying every employee beside their manager. 
--In this query, the expression attempts to provide a manager name or 'No Manager' when the manager value is NULL.
--NVL displays 'No Manager' when manager_id is NULL.

select e.first_name || ' ' || e.last_name AS employee_name,
    NVL(m.first_name || ' ' || m.last_name,
        'No Manager'
    ) AS manager_name
from employees e
left join employees m
    on e.manager_id = m.employee_id;

--Question 4: Finding students who have no enrollments.
--If a student has no matching enrollment, the enrollment columns will contain NULL.
-- IS NULL must be used to test for NULL values.
select s.first_name || ' ' || s.last_name as student_names
from students s
left join enrollments e
on s.student_id = e.student_id
where e.student_id is null;

--Question 5: Lists the department name, with the number of employees in that department
-- The first join finds the manager using manager_id.
-- The second join counts employees using department name.

select d.department_name,
    m.first_name || ' ' || m.last_name AS manager_name,
    count(e.employee_id) AS employee_count
from departments d
left join employees m
on d.manager_id = m.employee_id
left join employees e
on d.department_name = e.department
group by
    d.department_name,
    m.first_name,
    m.last_name
order by d.department_name;

--SECTION D: 

--Question 1: Finding students ' names enrolled in PL/SQL
--The outer query selects student names from STUDENTS.
--IN checks whether a student's ID is contained in the list returned by the subquery.
-- The first subquery gets student IDs from ENROLLMENTS.
-- The next subquery gets the course_id for course code CS202.
-- The nested subquery therefore identifies the course first, then identifies students enrolled in that course. 
select s.first_name || ' ' || s.last_name as student_names
from students s
where s.student_id in (
select e.student_id
from enrollments e
where e.course_id = (
select c.course_id
from courses c
where c.course_code = 'CS202'
    )
);

--Question 2: Finding courses whose average enrollment score is above the overall average score.
select c.course_name
from courses c
where (
select avg(e.score)
from enrollments e
where e.course_id = c.course_id
) > (
select avg(e.score)
from enrollments e
);

--Question 3: Finding employees with the highest salary in their department.
select e.first_name || ' ' || e.last_name as employee_name,
       e.salary,
       e.department
from employees e
where e.salary = (
    select max(e2.salary)
    from employees e2
    where e2.department = e.department
);

--Question 4: Question 4: Find courses that have never had an enrollment.
select course_name
from courses
where course_id not in (
select course_id
from enrollments
);

--SECTION E

--Question 1: Add advisor_id to STUDENTS and make it a foreign key.
alter table students
add advisor_id NUMBER;
alter table students
add constraint fk_students_advisor
foreign key (advisor_id)
references employees(employee_id);

--Question 2: Increasing the salary of every Engineering employee by 5%.
--UPDATE changes existing rows in a table.
--SET calculates the new salary.
--Multiplying the old salary by 1.05 adds 5 percent to it.
update employees
set salary = salary * 1.05
where department = 'Engineering';

--Question 3: We first identify the enrollment rows that will be deleted.
select *
from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;
-- Then delete the rows confirmed by the SELECT above.
delete from enrollments
where status = 'Active'
and grade = 'C'
and score < 73;

--Question 4: Creating the honor_roll view.
--The student's first and last names are combined into full_name.
-- s.gpa provides the student's GPA.
-- e.enrollment_date provides the enrollment date.
-- JOIN connects STUDENTS and ENROLLMENTS using student_id.
-- WHERE keeps only students with GPA >= 3.7.
-- ORDER BY sorts the result from highest GPA to lowest GPA.
create view honor_roll AS
select
s.first_name || ' ' || s.last_name as full_name,
s.gpa,
e.enrollment_date
from students s
join enrollments e
on s.student_id = e.student_id
where s.gpa >= 3.7
order by s.gpa desc;

-- checks the honor_roll view.
select * from honor_roll;

--SECTION F: Rank students by GPA within their enrollment cohort.
--RANK() assigns a ranking number.
-- PARTITION BY enrollment_date creates a separate ranking group
-- for every distinct enrollment date (each date is a cohort).
-- ORDER BY gpa DESC ranks the highest GPA first within each cohort.
-- RANK() gives the same rank to tied GPAs and leaves gaps after ties.
select s.first_name || ' ' || s.last_name as student_name,
       e.enrollment_date,
       s.gpa,
       rank() over (
           partition by e.enrollment_date
           order by s.gpa desc
       ) as gpa_rank
from students s
join enrollments e
on s.student_id = e.student_id;













