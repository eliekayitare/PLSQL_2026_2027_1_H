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
SELECT s.first_name || ' ' || s.last_name AS full_name, ROUND(AVG(e.score), 1) AS average_score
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


