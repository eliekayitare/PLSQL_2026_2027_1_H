

SET SERVEROUTPUT ON;

-- SECTION A: SQL RECAP


-- TASK A1(a): Department Summary
-- Logic:
-- Show every department, count its employees, calculate salary
-- information, and count its courses using a correlated subquery.
-- LEFT JOIN keeps departments even when they have no employees.


SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,

    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name

GROUP BY
    d.department_name,
    d.location

ORDER BY total_salary_bill DESC;



-- TASK A1(b): Departments Over Budget
-- Logic:
-- Group employees by department and keep only departments
-- where the total salary bill is greater than the budget.

SELECT
    d.department_name,
    d.budget,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(SUM(e.salary), 0) - d.budget AS amount_over_budge
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;



-- ============================================================
-- SECTION B: VARIABLES, %TYPE, %ROWTYPE AND DBMS_OUTPUT
-- ============================================================



-- TASK B1: Variables and DBMS_OUTPUT
-- Logic:
-- Create four variables, give them values, determine whether
-- the course is a heavy course, and print the values.


DECLARE
    v_course_name   VARCHAR2(100) := '&Enter_Course_Name';
    v_credits       NUMBER(1)     := &Enter_Credits;
    -- Enter date in YYYY-MM-DD format, e.g., 2026-09-28
    v_semester_start DATE         := TO_DATE('&Enter_Start_Date', 'YYYY-MM-DD'); 
    v_heavy_course  BOOLEAN;
BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
    ELSE
        v_heavy_course := FALSE;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY') );

    IF v_heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;
END;
/



-- TASK B2: %TYPE and SELECT INTO
-- Logic:
-- Fetch course 110 from COURSES using variables whose data types
-- come directly from the table columns.

SET SERVEROUTPUT ON;
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    SELECT
        course_name,
        instructor,
        credits,
        max_students
    INTO
        v_course_name,
        v_instructor,
        v_credits,
        v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- TASK B3: %ROWTYPE
-- Logic:
-- Fetch the complete employee record for employee 22 into one
-- %ROWTYPE variable, then display selected information and
-- calculate the complete years worked.


DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
    
    DBMS_OUTPUT.PUT_LINE('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE( 'Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999') );
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date) );
    DBMS_OUTPUT.PUT_LINE( 'Complete Years Worked: ' || v_years_worked );
END;
/

-- SECTION C: IF / ELSIF / ELSE


-- TASK C1: Employee Commission Checker
-- Logic:
-- Fetch employee 1, check commission and salary conditions,
-- then calculate total potential earnings.

DECLARE
    v_first_name     employees.first_name%TYPE;
    v_last_name      employees.last_name%TYPE;
    v_salary         employees.salary%TYPE;
    v_commission_pct employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN

    SELECT
        first_name,
        last_name,
        salary,
        commission_pct
    INTO
        v_first_name,
        v_last_name,
        v_salary,
        v_commission_pct
    FROM employees
    WHERE employee_id = 1;
    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
      DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE( 'Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'Standard employee profile');
    END IF;
    
    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name );
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' ||TO_CHAR(v_total_earnings, '999,999.99') );
END;
/

-- TASK C2: Course Availability Check
-- Logic:
-- Fetch course 103, count its enrollments, then use IF/ELSIF
-- to determine how full the course is.

DECLARE
    v_course_name  courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
    v_status       VARCHAR2(100);
BEGIN
    SELECT
        course_name,
        max_students
    INTO
        v_course_name,
        v_max_students
    FROM courses
    WHERE course_id = 103;
    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/

-- TASK C3: Student Age Check
-- Logic:
-- Fetch student 1020, calculate age using MONTHS_BETWEEN,
-- classify the student using IF/ELSIF/ELSE, then check the
-- enrollment year separately.

DECLARE
    v_first_name     students.first_name%TYPE;
    v_last_name      students.last_name%TYPE;
    v_date_of_birth  students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age  NUMBER;
BEGIN
    SELECT
        first_name,
        last_name,
        date_of_birth,
        enrollment_date
    INTO
        v_first_name,
        v_last_name,
        v_date_of_birth,
        v_enrollment_date
    FROM students
    WHERE student_id = 1020;

    v_age :=TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);
    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required' );
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'Mature student, eligible for the evening program' );
    END IF;
    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)' );
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'Joined in ' || EXTRACT(YEAR FROM v_enrollment_date));
    END IF;
END;
/

-- SECTION D: CASE STATEMENTS AND EXPRESSIONS

-- TASK D1: Score to Grade Conversion
-- Logic:
-- Fetch enrollment 5, convert the score to a grade using a
-- searched CASE, then compare it with the stored grade.


DECLARE
    v_score        enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN

    SELECT
        score,grade INTO v_score,v_stored_grade FROM enrollments WHERE enrollment_id = 5;
    v_computed_grade :=
        CASE
            WHEN v_score IS NULL THEN 'Not yet graded'
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;

    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

    IF NVL(v_stored_grade, 'NULL') = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') ||', computed ' ||
            v_computed_grade || ')');
    END IF;
END;
/


-- TASK D2: Department Building Codes
-- Logic:
-- Fetch Computer Science, use a SIMPLE CASE to assign its
-- building code, and a CASE expression to classify its budget.

SET SERVEROUTPUT ON;

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget          departments.budget%TYPE;
    v_building_code   VARCHAR2(100);
    v_budget_status   VARCHAR2(50);

BEGIN

    -- Get the Computer Science department
    SELECT department_name, budget
    INTO v_department_name, v_budget
    FROM departments
    WHERE department_name = 'Computer Science' AND ROWNUM = 1;

    -- Assign building code
    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
            WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    -- Classify the department budget
    v_budget_status :=
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    -- Display the result
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);

END;
/

-- TASK D3: Job Title Rank
-- Logic:
-- Fetch employee 14, use searched CASE to assign a rank and
-- rank title, then use IF to determine promotion eligibility.

DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name  employees.last_name%TYPE;
    v_job_title  employees.job_title%TYPE;
    v_salary     employees.salary%TYPE;
    v_rank       NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN

    SELECT first_name, last_name,job_title,salary INTO v_first_name,v_last_name,v_job_title,v_salary
    FROM employees WHERE employee_id = 14;
    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN
            v_rank := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank := 3;
            v_rank_title := 'Junior Academic';
        WHEN v_job_title LIKE '%Developer%'
          OR v_job_title LIKE '%Engineer%' THEN
            v_rank := 4;
            v_rank_title := 'Technical Staff';
        WHEN v_job_title LIKE '%Admin%'
          OR v_job_title LIKE '%Coordinator%' THEN
            v_rank := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name );
    DBMS_OUTPUT.PUT_LINE( 'Job Title: ' || v_job_title );
    DBMS_OUTPUT.PUT_LINE( 'Rank Number: ' || v_rank );
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title );
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, '999,999'));

    IF v_rank <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

-- SECTION E: LOOPS

-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Logic:
-- Start with course 101 and add courses in order. Keep adding
-- credits and tuition until the total reaches at least 15 credits.

DECLARE
    v_course_id    courses.course_id%TYPE := 101;
    v_course_name  courses.course_name%TYPE;
    v_credits      courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    v_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name,credits INTO v_course_name, v_credits FROM courses
        WHERE course_id = v_course_id;
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * v_tuition_per_credit);
        
        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ')' ||' | Total: ' ||
            v_total_credits ||' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999') );
        EXIT WHEN v_total_credits >= 15;
        v_course_id := v_course_id + 1;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE( 'Final Total Credits: ' || v_total_credits );
    DBMS_OUTPUT.PUT_LINE( 'Final Tuition: RWF ' ||TO_CHAR(v_total_tuition, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost Per Credit: RWF ' || TO_CHAR( v_total_tuition / v_total_credits,'999,999.99' ));
END;
/

-- TASK E2: WHILE LOOP - Computer Science Salary Report
-- Logic:
-- Use an explicit cursor to get Computer Science employees.
-- Fetch one employee at a time using a WHILE loop and calculate
-- salary totals, high earners, low earners and highest salary.

DECLARE
    CURSOR c_cs_employees IS
        SELECT employee_id,first_name,last_name,salary FROM employees
        WHERE department = 'Computer Science' ORDER BY employee_id;
    v_employee_id employees.employee_id%TYPE;
    v_first_name  employees.first_name%TYPE;
    v_last_name   employees.last_name%TYPE;
    v_salary      employees.salary%TYPE;
    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_highest_name   VARCHAR2(100);
BEGIN
    OPEN c_cs_employees;
    FETCH c_cs_employees
    INTO
        v_employee_id, v_first_name, v_last_name, v_salary;
    WHILE c_cs_employees%FOUND LOOP
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_salary;
        IF v_salary > 75000 THEN v_high_earners := v_high_earners + 1;
        END IF;
        IF v_salary < 65000 THEN v_low_earners := v_low_earners + 1;
        END IF;
        IF v_salary > v_highest_salary THEN v_highest_salary := v_salary;
            v_highest_name := v_first_name || ' ' || v_last_name;
        END IF;
        FETCH c_cs_employees INTO v_employee_id,v_first_name,v_last_name,v_salary;
    END LOOP;
    CLOSE c_cs_employees;
    
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' ||TO_CHAR(v_total_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE( 'Average Salary: RWF ' || TO_CHAR( v_total_salary / v_total_employees, '999,999.99' ));
    DBMS_OUTPUT.PUT_LINE( 'High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners );
    DBMS_OUTPUT.PUT_LINE( 'Highest Paid: ' ||v_highest_name ||' - RWF ' ||TO_CHAR(v_highest_salary, '999,999'));
END;
/

-- TASK E3: Numeric FOR Loop - Academic Performance Table
-- Logic:
-- Loop through student IDs 1001 to 1010, fetch each student's
-- GPA, count enrollments, assign a performance label and course
-- load label, then count each performance category.

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name  students.last_name%TYPE;
    v_gpa        students.gpa%TYPE;
    v_enrollments NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(30);
    v_students_printed NUMBER := 0;
    v_summa_count       NUMBER := 0;
    v_magna_count       NUMBER := 0;
    v_cum_count         NUMBER := 0;
    v_satisfactory_count NUMBER := 0;
    v_probation_count   NUMBER := 0;

BEGIN
    FOR v_student_id IN 1001..1010 LOOP
        SELECT
            first_name, last_name, gpa INTO v_first_name, v_last_name,v_gpa FROM students
        WHERE student_id = v_student_id;
        SELECT COUNT(*)INTO v_enrollments FROM enrollments WHERE student_id = v_student_id;
        v_performance :=
            CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE
                    'Probation'
            END;
        v_course_load :=
            CASE
                WHEN v_enrollments <= 1 THEN 'Under-enrolled'
                WHEN v_enrollments <= 3 THEN 'Normal Load'
                ELSE
                    'Full Load'
            END;
        CASE v_performance
            WHEN 'Summa Cum Laude' THEN v_summa_count := v_summa_count + 1;
            WHEN 'Magna Cum Laude' THEN v_magna_count := v_magna_count + 1;
            WHEN 'Cum Laude' THEN v_cum_count := v_cum_count + 1;
            WHEN 'Satisfactory' THEN v_satisfactory_count := v_satisfactory_count + 1;
            WHEN 'Probation' THEN v_probation_count := v_probation_count + 1;
        END CASE;
        v_students_printed :=  v_students_printed + 1;
        DBMS_OUTPUT.PUT_LINE( 'ID:' || v_student_id || ' | ' ||v_first_name || ' ' || v_last_name ||
            ' | GPA:' || v_gpa ||' | ' || v_performance || ' | ' || v_course_load);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE( '------------------------------------------');
    DBMS_OUTPUT.PUT_LINE( 'Students Printed: ' || v_students_printed);
    DBMS_OUTPUT.PUT_LINE( 'Summa Cum Laude: ' || v_summa_count);
    DBMS_OUTPUT.PUT_LINE( 'Magna Cum Laude: ' || v_magna_count);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum_count );
    DBMS_OUTPUT.PUT_LINE( 'Satisfactory: ' || v_satisfactory_count );
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation_count);
END;
/

-- SECTION F: COMBINED CHALLENGE

-- TASK F1: Employee Profile Report
-- Logic:
-- 1. Use %ROWTYPE to get Tom's complete employee record.
-- 2. Calculate years of service and classify it with IF/ELSIF.
-- 3. Use CASE to assign a pay grade.
-- 4. Check whether a raise is recommended.
-- 5. Use a FOR loop to analyze his department.
-- 6. Print the final employee profile report.

-- PAY GRADE RANGES USED:
-- Grade 1: salary >= 100,000
-- Grade 2: salary 85,000 - 99,999
-- Grade 3: salary 70,000 - 84,999
-- Grade 4: salary 55,000 - 69,999
-- Grade 5: salary below 55,000

DECLARE
    v_employee employees%ROWTYPE;
    v_years_service NUMBER;
    v_service_status VARCHAR2(30);
    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(50);
    v_proposed_salary NUMBER;
    v_colleagues NUMBER := 0;
    v_department_highest_salary NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;
BEGIN
    SELECT * INTO v_employee FROM employees WHERE employee_id = 5;
    v_years_service := MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;
    IF v_years_service < 2 THEN v_service_status := 'Probationary';
    ELSIF v_years_service <= 5 THEN v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;
    v_pay_grade :=
        CASE
            WHEN v_employee.salary >= 100000 THEN 1
            WHEN v_employee.salary >= 85000 THEN 2
            WHEN v_employee.salary >= 70000 THEN 3
            WHEN v_employee.salary >= 55000 THEN 4
            ELSE 5
        END;
    IF v_years_service > 3 AND v_employee.salary < 85000 THEN v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    END IF;
    FOR v_emp IN ( SELECT employee_id,salary FROM employees WHERE department = v_employee.department)
    LOOP
        IF v_emp.employee_id <> v_employee.employee_id THEN
            v_colleagues := v_colleagues + 1;
            IF v_emp.salary > v_employee.salary THEN v_colleagues_earning_more := v_colleagues_earning_more + 1;
            END IF;
        END IF;
        IF v_emp.salary > v_department_highest_salary THEN v_department_highest_salary := v_emp.salary;
        END IF;
    END LOOP;

    -- STEP 4: FINAL REPORT

    DBMS_OUTPUT.PUT_LINE('========================================' );
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================' );
    DBMS_OUTPUT.PUT_LINE( 'Employee: ' ||v_employee.first_name || ' ' ||v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' ||v_employee.department);
    DBMS_OUTPUT.PUT_LINE( 'Job Title: ' || v_employee.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' ||TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||' | Years of Service: ' || TO_CHAR(v_years_service, '990.0') );
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status );
    DBMS_OUTPUT.PUT_LINE( '----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' ||TO_CHAR(v_employee.salary, '999,999') ||' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' ||v_raise_status);
    DBMS_OUTPUT.PUT_LINE( 'Proposed Salary: RWF ' ||TO_CHAR(v_proposed_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE( '----------------------------------------');
    DBMS_OUTPUT.PUT_LINE( 'Dept. Colleagues: ' || v_colleagues );
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR( v_department_highest_salary,'999,999' ));
    DBMS_OUTPUT.PUT_LINE( 'Colleagues Earning More: ' || v_colleagues_earning_more);
END;
/

-- SECTION G: PLAIN SQL

-- TASK G1: SQL Comparison with E2
-- Logic:
-- Calculate the same Computer Science salary statistics as E2
-- using one plain SQL query.
--
-- Conditional aggregation calculates the high and low earners.
-- ROW_NUMBER identifies the highest-paid employee.

WITH cs_employees AS
( SELECT first_name || ' ' || last_name AS employee_name, salary
    FROM employees WHERE department = 'Computer Science'),
salary_summary AS ( SELECT  COUNT(*) AS total_employees, SUM(salary) AS total_salary_bill,
        ROUND(AVG(salary), 2) AS average_salary,SUM(
            CASE
                WHEN salary > 75000 THEN 1
                ELSE 0
            END
        ) 
        AS high_earners,
        SUM(
            CASE
                WHEN salary < 65000 THEN 1
                ELSE 0
            END
        ) AS low_earners FROM cs_employees ),
highest_paid AS
( SELECT employee_name, salary, ROW_NUMBER() OVER ( ORDER BY salary DESC, employee_name
        ) AS rn FROM cs_employees )
SELECT
    s.total_employees,
    s.total_salary_bill,
    s.average_salary,
    s.high_earners,
    s.low_earners,
    h.employee_name AS highest_paid_employee,
    h.salary AS highest_paid_salary
FROM salary_summary s
JOIN highest_paid h
    ON h.rn = 1;

