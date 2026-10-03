-- ===========================================
-- TASK A1: SQL Recap(group by, having, order by, aggregate functions)
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I used SELECT to get department name and location from the departments, then I used COUNT(DISTINCT e.employee_id) to get the number of employees in each department, NVL(SUM(e.salary), 0) to get the total salary bill for each department, and NVL(ROUND(AVG(e.salary), 2), 0) to get the average salary for each department.
*/

-- SELECT d.department_name, d.location,
COUNT(DISTINCT e.employee_id) as number_of_employees,
NVL(SUM(e.salary), 0) as total_salary_bill,
NVL(ROUND(AVG(e.salary), 2), 0) as average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) as course_count
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

/*
This time i used SELECT to get department name and budget from the departments, then I used NVL(SUM(e.salary), 0) to get the total salary bill for each department, and NVL(SUM(e.salary), 0) - d.budget AS amount_over_budget to calculate the amount over budget for each department. I also used HAVING clause to filter out departments that are not over budget.
*/

-- SELECT d.department_name, d.budget,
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

/*
I declared a variable using employees%ROWTYPE so that it can store the complete row of an employee. I used SELECT INTO to fetch employee_id 22 into the variable. I then used DBMS_OUTPUT.PUT_LINE to display the employee's full name, department, salary and hire year. I also calculated the number of complete years the employee has worked at the university using MONTHS_BETWEEN.
*/

declare
v_employee employees%ROWTYPE;
v_years_worked NUMBER;
BEGIN
SELECT *
INTO v_employee
FROM employees
WHERE employee_id = 22;
v_years_worked := TRUNC(
    MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
);

DBMS_OUTPUT.PUT_LINE(
    'Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name
);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
DBMS_OUTPUT.PUT_LINE(
    'Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date)
);
DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I used SELECT INTO to fetch employee_id 1. I then used IF/ELSIF/ELSE to check whether the employee has a commission and whether the salary is above the required salary limits. I also calculated the total potential earnings using salary plus salary multiplied by the commission percentage. NVL is used so that a NULL commission is treated as zero.
*/

declare
    v_employee employees%ROWTYPE;
    v_total_potential_earnings NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 1;

    v_total_potential_earnings :=
        v_employee.salary +
        (v_employee.salary * NVL(v_employee.commission_pct, 0));

    IF v_employee.commission_pct IS NOT NULL
       AND v_employee.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');

    ELSIF v_employee.commission_pct IS NOT NULL
          AND v_employee.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');

    ELSIF v_employee.commission_pct IS NULL
          AND v_employee.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: ' || v_total_potential_earnings
    );
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I fetched course_id 103 from the courses table and used COUNT to find how many students are enrolled in the course. I then used IF/ELSIF/ELSE to compare the current enrollment with the maximum number of students and determine the availability status.
*/

DECLARE
    v_course courses%ROWTYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(100);
BEGIN
    SELECT *
    INTO v_course
    FROM courses
    WHERE course_id = 103;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;

    IF v_enrolled < v_course.max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';

    ELSIF v_enrolled <= v_course.max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';

    ELSIF v_enrolled < v_course.max_students THEN
        v_status := 'Almost full, enroll soon';

    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I fetched student_id 1020 from the students table and calculated the student's age in complete years using MONTHS_BETWEEN. I then used IF/ELSIF/ELSE to determine the student's age category. I used a separate IF statement to check whether the enrollment year was 2023.
*/

DECLARE
    v_student students%ROWTYPE;
    v_age NUMBER;
    v_enrollment_year NUMBER;
BEGIN
    SELECT *
    INTO v_student
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12
    );

    v_enrollment_year := EXTRACT(YEAR FROM v_student.enrollment_date);

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_student.first_name || ' ' || v_student.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );
    END IF;

    IF v_enrollment_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enrollment_year);
    END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I fetched the score and stored grade of enrollment_id 5. I used a searched CASE statement to convert the score into a letter grade according to the required score ranges. I also checked for a NULL score before applying the grade ranges. Finally, I compared the computed grade with the stored grade and printed whether they match.
*/

DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    v_computed_grade :=
        CASE
            WHEN v_score IS NULL THEN 'Not yet graded'
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;

    DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade);
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' ||
            v_stored_grade ||
            ', computed ' ||
            v_computed_grade ||
            ')'
        );
    END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I fetched the Computer Science department from the departments table. I used a simple CASE statement on department_name to assign the required building code. I then used another CASE expression to determine the budget status based on the department budget.
*/

DECLARE
    v_department departments%ROWTYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(50);
BEGIN
    SELECT *
    INTO v_department
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department.department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    v_budget_status :=
        CASE
            WHEN v_department.budget > 600000 THEN 'Well Funded'
            WHEN v_department.budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department.department_name
    );
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: ' || v_department.budget);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
I fetched employee_id 14 from the employees table. I used a searched CASE statement to assign a rank number and rank title according to the employee's job title. I used LIKE to check for job titles containing Developer, Engineer, Admin, or Coordinator. I then used an IF statement to determine whether the employee is eligible for promotion based on the rank and salary.
*/

DECLARE
    v_employee employees%ROWTYPE;
    v_rank_number NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 14;

    CASE
        WHEN v_employee.job_title = 'Full Professor' THEN
        
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_employee.job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_employee.job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';

        WHEN UPPER(v_employee.job_title) LIKE '%DEVELOPER%'
             OR UPPER(v_employee.job_title) LIKE '%ENGINEER%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';

        WHEN UPPER(v_employee.job_title) LIKE '%ADMIN%'
             OR UPPER(v_employee.job_title) LIKE '%COORDINATOR%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name || ' ' ||
        v_employee.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);

    IF v_rank_number <= 2 AND v_employee.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/
