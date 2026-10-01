-- ===========================================
-- TASK A1: SQL Recap(group by, having, order by, aggregate functions)
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I used SELECT to get department name and location from the departments, then I used COUNT(DISTINCT e.employee_id) to get the number of employees in each department, NVL(SUM(e.salary), 0) to get the total salary bill for each department, and NVL(ROUND(AVG(e.salary), 2), 0) to get the average salary for each department.
*/

SELECT d.department_name, d.location,
COUNT(DISTINCT e.employee_id) AS number_of_employees,
NVL(SUM(e.salary), 0) AS total_salary_bill,
NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

/*
This time i used SELECT to get department name and budget from the departments, then I used NVL(SUM(e.salary), 0) to get the total salary bill for each department, and NVL(SUM(e.salary), 0) - d.budget AS amount_over_budget to calculate the amount over budget for each department. I also used HAVING clause to filter out departments that are not over budget.
*/

SELECT d.department_name, d.budget,
NVL(SUM(e.salary), 0) AS total_salary_bill,
NVL(SUM(e.salary), 0) - d.budget AS amount_over_budget
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING NVL(SUM(e.salary), 0) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I declared variables for course name, credits, semester start date, and a boolean variable to indicate if the course is heavy. I then used DBMS_OUTPUT.PUT_LINE to display the values of these variables. I also included a conditional statement to determine if the course is considered heavy based on the number of credits.
*/

-- Declare
-- v_course VARCHAR2(100):= 'Database Management Systems';
-- v_credits NUMBER := 4;
-- v_semester_start DATE := TO_DATE('01-SEP-24', 'DD-MON-RR');
-- v_heavy_course BOOLEAN;

-- Begin

-- dbms_output.put_line('Course: ' || v_course);
-- dbms_output.put_line('Credits: ' || v_credits);
-- dbms_output.put_line('Semester Start: ' || v_semester_start);
-- if v_credits >= 3 then
--     v_heavy_course := TRUE;
--     dbms_output.put_line('Heavy Course: TRUE');
-- else
--     v_heavy_course := FALSE;
--     dbms_output.put_line('Heavy Course: FALSE');
-- end if;

-- end;
-- /

-- ===========================================
-- TASK B2: Variables using %TYPE and DBMS_OUTPUT
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I declared variables using %TYPE to ensure they have the same data type as the corresponding columns in the courses table. I then used a SELECT INTO statement to retrieve the course details for a specific course_id and store them in the declared variables. Finally, I used DBMS_OUTPUT.PUT_LINE to display the store values and included a conditional statement to check if the maximum number of students is less than or equal to 25, indicating that there are limited seats available.
*/

-- Declare
-- v_course_name courses.course_name%TYPE;
-- v_instructor courses.instructor%TYPE;
-- v_credits courses.credits%TYPE;
-- v_max_students courses.max_students%TYPE;

-- Begin
-- SELECT course_name, instructor, credits, max_students
-- INTO v_course_name, v_instructor, v_credits, v_max_students
-- FROM courses
-- WHERE course_id = 110;

-- dbms_output.put_line('Course Name: ' || v_course_name);
-- dbms_output.put_line('Instructor: ' || v_instructor);
-- dbms_output.put_line('Credits: ' || v_credits);
-- dbms_output.put_line('Max Students: ' || v_max_students);

-- if v_max_students <= 25 then
-- dbms_output.put_line('Limited seats available!');
-- end if;

-- end;
-- /

-- ===========================================
-- TASK B3: Variables using %ROWTYPE and DBMS_OUTPUT
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
