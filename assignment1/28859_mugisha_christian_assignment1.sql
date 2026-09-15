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
