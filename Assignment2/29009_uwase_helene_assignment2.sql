SET SERVEROUTPUT ON;
-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Uwase Helene | ID: 29009
-- ===========================================
-- A correlated subquery counts courses separately, avoiding row multiplication from joining both employees and courses to the same department.

SELECT d.department_name, d.location, COUNT(e.employee_id) AS employee_count,  NVL(SUM(e.salary), 0) AS total_salary_bill,  NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,     
(SELECT COUNT(*)
FROM courses c
WHERE c.department = d.department_name) AS course_count
FROM departments d
LEFT JOIN employees e
ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY NVL(SUM(e.salary), 0) DESC;

-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Uwase Helene | ID: 29009
-- ===========================================

-- Display departments whose total employee salaries exceed their budgets
SELECT d.department_name, d.budget,  SUM(e.salary) AS total_salary_bill, SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d -- Retrieve department information and assign alias 'd'
JOIN employees e
ON e.department = d.department_name -- Match employees to their respective departments
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget -- Display only departments whose total salary bill exceeds their budget
ORDER BY amount_over_budget DESC;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Uwase Helene | ID: 29009
-- ===========================================
DECLARE
-- The course name and credits are based on a course in the supplied schema.
v_course_name VARCHAR2(100) := 'Database Management Systems';
v_credits     NUMBER(1) := 4;
v_start_date  DATE := DATE '2024-09-01';
v_heavy       BOOLEAN;
v_heavy_text  VARCHAR2(5);
BEGIN
-- A Boolean must be converted to text before DBMS_OUTPUT can display it.
v_heavy := v_credits >= 3;
IF v_heavy THEN
v_heavy_text := 'TRUE';
ELSE
v_heavy_text := 'FALSE';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Uwase Helene | ID: 29009
-- ===========================================
-- We first start by declaring variables
DECLARE
v_course_name courses.course_name%TYPE;
v_instructor  courses.instructor%TYPE;
v_credits     courses.credits%TYPE;
v_capacity    courses.max_students%TYPE;
BEGIN
-- %TYPE keeps each variable aligned with its table column definition.
SELECT course_name, instructor, credits, max_students
INTO v_course_name, v_instructor, v_credits, v_capacity
FROM courses
WHERE course_id = 110;

DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_capacity);

IF v_capacity <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Limited seats available!');
END IF;
END;
/

-- ===========================================
-- TASK B3: Employee Row with %ROWTYPE
-- Student: Uwase Helene | ID: 29009
-- ===========================================
-- The variables are first declared
DECLARE
v_employee employees%ROWTYPE;
v_years    NUMBER;
BEGIN
-- %ROWTYPE stores all columns returned for the employee in one record.
SELECT *
INTO v_employee
FROM employees
WHERE employee_id = 22;

v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_employee.salary, 'FM999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
    DBMS_OUTPUT.PUT_LINE('Complete Years of Service: ' || v_years);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Uwase Helene | ID: 29009
-- ===========================================
-- The variables are first declared
DECLARE
v_salary     employees.salary%TYPE;
v_commission employees.commission_pct%TYPE;
v_earnings   NUMBER(12,2);
BEGIN
-- Fetch the specified employee's salary and commission rate.
SELECT salary, commission_pct
INTO v_salary, v_commission
FROM employees
WHERE employee_id = 1;

IF v_commission IS NOT NULL AND v_salary > 80000 THEN
DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_commission IS NULL AND v_salary > 90000 THEN
DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE
DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;

v_earnings := v_salary + (v_salary * NVL(v_commission, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' ||   TO_CHAR(v_earnings, 'FM999,999,990.00'));
                    
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_course_name courses.course_name%TYPE;
v_capacity    courses.max_students%TYPE;
v_enrolled    NUMBER;
v_status      VARCHAR2(60);
BEGIN
-- Count enrollment records for course 103, including records not yet graded.
SELECT course_name, max_students
INTO v_course_name, v_capacity
FROM courses
WHERE course_id = 103;

SELECT COUNT(*)
INTO v_enrolled
FROM enrollments
WHERE course_id = 103;

IF v_enrolled < v_capacity * 0.5 THEN
v_status := 'Open, plenty of seats available';
ELSIF v_enrolled <= v_capacity * 0.8 THEN
v_status := 'Filling up, limited seats';
ELSIF v_enrolled < v_capacity THEN
v_status := 'Almost full, enroll soon';
ELSE
v_status := 'FULL, enrollment closed';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_capacity);
DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_first_name students.first_name%TYPE;
v_last_name  students.last_name%TYPE;
v_dob        students.date_of_birth%TYPE;
v_enrolled   students.enrollment_date%TYPE;
v_age        NUMBER;
v_year       NUMBER;
BEGIN
-- Fetch the student's personal and enrollment dates.
SELECT first_name, last_name, date_of_birth, enrollment_date
INTO v_first_name, v_last_name, v_dob, v_enrolled
FROM students
WHERE student_id = 1020;

v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
v_year := EXTRACT(YEAR FROM v_enrolled);

DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

IF v_age < 18 THEN
DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
ELSIF v_age <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Traditional student age');
ELSE
DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
END IF;

-- Enrollment cohort is checked separately from the age classification.
IF v_year = 2023 THEN
DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
ELSE
DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion (Searched CASE)
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_score       enrollments.score%TYPE;
v_stored_grade enrollments.grade%TYPE;
v_computed     VARCHAR2(20);
BEGIN
SELECT score, grade
INTO v_score, v_stored_grade
FROM enrollments
WHERE enrollment_id = 5;

-- The searched CASE checks each score range in order.
v_computed := CASE
WHEN v_score IS NULL THEN 'Not yet graded'
WHEN v_score >= 90 THEN 'A'
WHEN v_score >= 80 THEN 'B'
WHEN v_score >= 70 THEN 'C'
WHEN v_score >= 60 THEN 'D'
ELSE 'F'
END;

DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'NULL'));
DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed);

IF v_stored_grade = v_computed OR
(v_stored_grade IS NULL AND v_computed = 'Not yet graded') THEN
DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || ', computed ' || v_computed || ')');

END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_department departments%ROWTYPE;
v_building   VARCHAR2(40);
v_budget_status VARCHAR2(30);
BEGIN
-- Fetch the Computer Science department row.
SELECT *
INTO v_department
FROM departments
WHERE department_name = 'Computer Science';

-- A simple CASE matches one department name to its building code.
CASE v_department.department_name
WHEN 'Computer Science' THEN v_building := 'BLD-CS | ICT Wing';
WHEN 'Mathematics'      THEN v_building := 'BLD-MT | Science Wing';
WHEN 'Business'         THEN v_building := 'BLD-BS | Commerce Wing';
WHEN 'Engineering'      THEN v_building := 'BLD-EN | Technical Wing';
WHEN 'Psychology'       THEN v_building := 'BLD-PS | Humanities Wing';
ELSE   v_building := 'BLD-GN | General Wing';
END CASE;

-- CASE expression classifies the department's budget.
v_budget_status := CASE
WHEN v_department.budget > 600000 THEN 'Well Funded'
WHEN v_department.budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END;
DBMS_OUTPUT.PUT_LINE('Department: ' || v_department.department_name);
DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building);
DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_department.budget, 'FM999,999,990'));
DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_employee employees%ROWTYPE;
v_rank      NUMBER;
v_rank_title VARCHAR2(30);
BEGIN
-- Fetch employee 14, identified in the supplied data as Nina.
SELECT *
INTO v_employee
FROM employees
WHERE employee_id = 14;

-- Searched CASE handles exact academic titles and title keywords.
CASE
WHEN v_employee.job_title = 'Full Professor' THEN
v_rank := 1; v_rank_title := 'Senior Academic';
WHEN v_employee.job_title = 'Associate Professor' THEN
v_rank := 2; v_rank_title := 'Mid Academic';
WHEN v_employee.job_title = 'Assistant Professor' THEN
v_rank := 3; v_rank_title := 'Junior Academic';
WHEN INSTR(v_employee.job_title, 'Developer') > 0
OR INSTR(v_employee.job_title, 'Engineer') > 0 THEN
v_rank := 4; v_rank_title := 'Technical Staff';
WHEN INSTR(v_employee.job_title, 'Admin') > 0
OR INSTR(v_employee.job_title, 'Coordinator') > 0 THEN
v_rank := 5; v_rank_title := 'Administrative Staff';
ELSE
v_rank := 6; v_rank_title := 'General Staff';
END CASE;

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank);
DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_employee.salary, 'FM999,999,990'));

IF v_rank <= 2 AND v_employee.salary < 100000 THEN
DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE
DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_course_id   courses.course_id%TYPE := 101;
v_course_name courses.course_name%TYPE;
v_credits      courses.credits%TYPE;
v_total_credits NUMBER := 0;
v_total_tuition NUMBER := 0;
c_cost_per_credit CONSTANT NUMBER := 150000;
BEGIN
-- Each iteration adds the next course ID until at least 15 credits are reached.
LOOP
SELECT course_name, credits
INTO v_course_name, v_credits
FROM courses
WHERE course_id = v_course_id;
v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_tuition + (v_credits * c_cost_per_credit);

DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits ||  ') | Total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,990'));
v_course_id := v_course_id + 1;
EXIT WHEN v_total_credits >= 15;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
DBMS_OUTPUT.PUT_LINE('Final Tuition: RWF ' ||  TO_CHAR(v_total_tuition, 'FM999,999,990'));                     
DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,990'));                     
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
CURSOR c_cs_employees IS
SELECT employee_id, first_name, last_name, salary
FROM employees
WHERE department = 'Computer Science'
ORDER BY employee_id;

v_employee_id employees.employee_id%TYPE;
v_first_name  employees.first_name%TYPE;
v_last_name   employees.last_name%TYPE;
v_salary      employees.salary%TYPE;
v_count       NUMBER := 0;
v_total_salary NUMBER := 0;
v_high_count  NUMBER := 0;
v_low_count   NUMBER := 0;
v_highest_salary employees.salary%TYPE := -1;
v_highest_name VARCHAR2(101);
BEGIN
-- Explicit cursor plus WHILE ensures each Computer Science employee is processed.
OPEN c_cs_employees;
FETCH c_cs_employees INTO v_employee_id, v_first_name, v_last_name, v_salary;
WHILE c_cs_employees%FOUND 
LOOP
v_count := v_count + 1;
v_total_salary := v_total_salary + NVL(v_salary, 0);
IF v_salary > 75000 THEN v_high_count := v_high_count + 1;
END IF;
IF v_salary < 65000 THEN
v_low_count := v_low_count + 1;
END IF;
IF v_salary > v_highest_salary THEN
v_highest_salary := v_salary;
v_highest_name := v_first_name || ' ' || v_last_name;
END IF;

FETCH c_cs_employees INTO v_employee_id, v_first_name, v_last_name, v_salary;
END LOOP;
CLOSE c_cs_employees;
DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, 'FM999,999,990'));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total_salary / NULLIF(v_count, 0), 'FM999,999,990.00'));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_count);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_count);
DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,990'));
DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Uwase Helene | ID: 29009
-- ===========================================
--The variables are first declared
DECLARE
v_first_name students.first_name%TYPE;
v_last_name  students.last_name%TYPE;
v_gpa        students.gpa%TYPE;
v_enrollment_count NUMBER;
v_performance VARCHAR2(30);
v_load        VARCHAR2(20);
v_printed     NUMBER := 0;
v_summa       NUMBER := 0;
v_magna       NUMBER := 0;
v_cum         NUMBER := 0;
v_satisfactory NUMBER := 0;
v_probation   NUMBER := 0;
BEGIN
-- Numeric FOR loop visits every student ID from 1001 through 1010.
FOR i IN 1001..1010 LOOP
SELECT first_name, last_name, gpa INTO v_first_name, v_last_name, v_gpa
FROM students
WHERE student_id = i;

SELECT COUNT(*)
INTO v_enrollment_count
FROM enrollments
WHERE student_id = i;

v_performance := CASE
WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;
v_load := CASE
WHEN v_enrollment_count <= 1 THEN 'Under-enrolled'
WHEN v_enrollment_count <= 3 THEN 'Normal Load'
ELSE 'Full Load'
END;

DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' || v_performance || ' | ' || v_load);
           
v_printed := v_printed + 1;
CASE v_performance
WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
WHEN 'Cum Laude' THEN v_cum := v_cum + 1;
WHEN 'Satisfactory' THEN v_satisfactory := v_satisfactory + 1;
ELSE v_probation := v_probation + 1;
END CASE;
END LOOP;
DBMS_OUTPUT.PUT_LINE('Students Printed: ' || v_printed);
DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/

-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
--The variables are first declared
DECLARE
v_employee employees%ROWTYPE;
v_years_service NUMBER(6,1);
v_service_status VARCHAR2(20);
v_pay_grade NUMBER;
v_raise_status VARCHAR2(30);
v_proposed_salary NUMBER(12,2);
v_colleagues NUMBER := 0;
v_department_highest employees.salary%TYPE := 0;
v_higher_paid NUMBER := 0;
BEGIN
-- Step 1: Fetch the full employee record and calculate service length.
SELECT *
INTO v_employee
FROM employees
WHERE employee_id = 5;
v_years_service := MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;

IF v_years_service < 2 THEN
v_service_status := 'Probationary';
ELSIF v_years_service <= 5 THEN
v_service_status := 'Confirmed';
ELSE
v_service_status := 'Senior Staff';
END IF;
-- Step 2: Pay grades chosen for this report:
-- Grade 1: salary >= 100,000; Grade 2: 85,000-99,999.99;
-- Grade 3: 70,000-84,999.99; Grade 4: 55,000-69,999.99;
-- Grade 5: salary below 55,000.
v_pay_grade := CASE
WHEN v_employee.salary >= 100000 THEN 1
WHEN v_employee.salary >= 85000 THEN 2
WHEN v_employee.salary >= 70000 THEN 3
WHEN v_employee.salary >= 55000 THEN 4
ELSE 5
END;

IF v_years_service > 3 AND v_employee.salary < 85000 THEN
v_raise_status := 'Raise recommended';
v_proposed_salary := v_employee.salary * 1.10;
ELSE
v_raise_status := 'No raise due';
v_proposed_salary := v_employee.salary;
END IF;
-- Step 3: FOR loop checks all staff in the same department, excluding Tom.
FOR colleague IN (
SELECT employee_id, salary
FROM employees
WHERE department = v_employee.department
ORDER BY employee_id )
LOOP
IF colleague.employee_id <> v_employee.employee_id THEN
v_colleagues := v_colleagues + 1;
IF colleague.salary > v_department_highest THEN
v_department_highest := colleague.salary;
END IF;
IF colleague.salary > v_employee.salary THEN
v_higher_paid := v_higher_paid + 1;
END IF;
END IF;
END LOOP;

-- Step 4: Print the requested employee profile layout.
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')');
DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||  ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM990.0'));
DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' ||  TO_CHAR(v_employee.salary, 'FM999,999,990') || ' | Pay Grade: ' || v_pay_grade);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, 'FM999,999,990'));
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_department_highest, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_higher_paid);
DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: SQL Equivalent of the E2 Report
-- Student: Uwase Helene | ID: 29009
-- ===========================================
-- Scalar subqueries identify the highest-paid employee without changing the one-row aggregate result.
-- G1: Employee salary report for Computer Science

-- Select the employee statistics and the highest-paid employee's details
SELECT
s.total_employees,
s.total_salary_bill,
s.average_salary,
s.high_earners,
s.low_earners,
h.first_name || ' ' || h.last_name AS highest_paid_name,
h.salary AS highest_paid_salary
FROM
-- Calculate employee statistics for the Computer Science department
(
SELECT
COUNT(*) AS total_employees, -- Count all employees in the department
SUM(salary) AS total_salary_bill, -- Calculate the total salary bill
ROUND(AVG(salary), 2) AS average_salary, -- Calculate the average salary
-- Count employees whose salary is greater than 75,000
SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END)
AS high_earners,
-- Count employees whose salary is less than 65,000
SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END)
AS low_earners
FROM employees
WHERE department = 'Computer Science' )
s -- Give the statistics subquery the alias 's'
CROSS JOIN
(
SELECT first_name, last_name, salary
FROM employees
WHERE department = 'Computer Science'
AND salary = (
SELECT MAX(salary)
FROM employees
WHERE department = 'Computer Science' )
AND ROWNUM = 1 ) -- Return only one row if multiple employees share the highest salary
h; -- Give the highest-paid employee subquery the alias 'h'