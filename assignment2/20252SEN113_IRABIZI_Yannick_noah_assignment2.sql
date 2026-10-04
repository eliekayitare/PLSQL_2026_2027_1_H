
SET SERVEROUTPUT ON;
SET VERIFY OFF;

-- ============================================================
-- TASK A1(a): Department Summary
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- LEFT JOIN keeps departments with no employees.
-- The correlated subquery counts courses independently so that
-- employee rows do not multiply course rows.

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
ORDER BY
    total_salary_bill DESC;


-- ============================================================
-- TASK A1(b): Departments Over Budget
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- GROUP BY creates one result per department.
-- HAVING filters departments after the salary totals are calculated.

SELECT
    d.department_name,
    d.budget,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(SUM(e.salary), 0) - d.budget AS amount_over_budget
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING NVL(SUM(e.salary), 0) > d.budget
ORDER BY
    amount_over_budget DESC;


-- ============================================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Demonstrates basic PL/SQL variables and BOOLEAN handling.
-- DBMS_OUTPUT cannot print BOOLEAN directly, so it is converted
-- to the text TRUE or FALSE before printing.

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits    NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy      BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    IF v_credits >= 3 THEN
        v_heavy := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-RR')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/


-- ============================================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Each variable uses %TYPE so its data type follows the
-- corresponding COURSES column.

DECLARE
    v_course_id      courses.course_id%TYPE := 102;
    v_course_name    courses.course_name%TYPE;
    v_instructor     courses.instructor%TYPE;
    v_credits        courses.credits%TYPE;
    v_max_students   courses.max_students%TYPE;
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
    WHERE course_id = v_course_id;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- ============================================================
-- TASK B3: %ROWTYPE and Years of Service
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- %ROWTYPE creates a record containing the complete EMPLOYEES row.

DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    v_years_worked :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE(
        'Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name
    );
    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );
    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date)
    );
    DBMS_OUTPUT.PUT_LINE(
        'Complete Years Worked: ' || v_years_worked
    );
END;
/


-- ============================================================
-- TASK C1: Employee Commission Checker
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Uses IF/ELSIF/ELSE exactly according to the four conditions
-- specified in the assignment.

DECLARE
    v_name           employees.first_name%TYPE;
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
        v_name,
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
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission_pct, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_name || ' ' || v_last_name
    );
    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' ||
        TO_CHAR(v_total_earnings, '999,999.99')
    );
END;
/


-- ============================================================
-- TASK C2: Course Availability Check
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Counts enrollments for course 103, then uses IF/ELSIF to
-- classify the remaining capacity.

DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(50);
BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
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


-- ============================================================
-- TASK C3: Student Age Check
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Calculates whole years using the formula required by the task.
-- The enrollment-year check is intentionally a separate IF.

DECLARE
    v_student_id students.student_id%TYPE := 1020;
    v_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age NUMBER;
BEGIN
    SELECT
        first_name,
        last_name,
        date_of_birth,
        enrollment_date
    INTO
        v_name,
        v_last_name,
        v_date_of_birth,
        v_enrollment_date
    FROM students
    WHERE student_id = v_student_id;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_name || ' ' || v_last_name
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

    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Joined in ' || EXTRACT(YEAR FROM v_enrollment_date)
        );
    END IF;
END;
/


-- ============================================================
-- TASK D1: Score to Grade Conversion
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Uses a searched CASE because the grade depends on score ranges.
-- The computed grade is compared with the stored grade.

DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    CASE
        WHEN v_score IS NULL THEN
            v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90 THEN
            v_computed_grade := 'A';
        WHEN v_score >= 80 THEN
            v_computed_grade := 'B';
        WHEN v_score >= 70 THEN
            v_computed_grade := 'C';
        WHEN v_score >= 60 THEN
            v_computed_grade := 'D';
        ELSE
            v_computed_grade := 'F';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE(
        'Stored Grade: ' || NVL(v_stored_grade, 'NULL')
    );
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

    IF NVL(v_stored_grade, 'Not yet graded') = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' ||
            NVL(v_stored_grade, 'NULL') ||
            ', computed ' || v_computed_grade || ')'
        );
    END IF;
END;
/


-- ============================================================
-- TASK D2: Department Building Codes
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Uses a simple CASE on department_name.
-- The budget status is produced with a CASE expression.

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
BEGIN
    SELECT department_name, budget
    INTO v_department_name, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE(
        'Budget: RWF ' || TO_CHAR(v_budget, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' ||
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END
    );
END;
/


-- ============================================================
-- TASK D3: Job Title Rank
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Uses a searched CASE because some categories use LIKE patterns.
-- Promotion eligibility is checked separately with IF.

DECLARE
    v_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT
        first_name,
        last_name,
        job_title,
        salary
    INTO
        v_name,
        v_last_name,
        v_job_title,
        v_salary
    FROM employees
    WHERE employee_id = 14;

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
        WHEN UPPER(v_job_title) LIKE '%DEVELOPER%'
          OR UPPER(v_job_title) LIKE '%ENGINEER%' THEN
            v_rank := 4;
            v_rank_title := 'Technical Staff';
        WHEN UPPER(v_job_title) LIKE '%ADMIN%'
          OR UPPER(v_job_title) LIKE '%COORDINATOR%' THEN
            v_rank := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_name || ' ' || v_last_name
    );
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_salary, '999,999')
    );

    IF v_rank <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/


-- ============================================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Uses the required basic LOOP with EXIT WHEN.
-- Courses are processed in course_id order starting at 101.
-- Tuition is RWF 150,000 per credit.

DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    v_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition :=
            v_total_tuition + (v_credits * v_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ')' ||
            ' | Total: ' || v_total_credits ||
            ' credits | RWF ' ||
            TO_CHAR(v_credits * v_tuition_per_credit, '999,999')
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Final Total Credits: ' || v_total_credits
    );
    DBMS_OUTPUT.PUT_LINE(
        'Final Tuition: RWF ' ||
        TO_CHAR(v_total_tuition, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Average Cost Per Credit: RWF ' ||
        TO_CHAR(
            ROUND(v_total_tuition / v_total_credits, 2),
            '999,999.99'
        )
    );
END;
/


-- ============================================================
-- TASK E2: WHILE LOOP - Department Salary Report
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- An explicit cursor is used with a WHILE loop so employees are
-- fetched one row at a time. The report can be compared directly
-- with Task A1(a).

DECLARE
    CURSOR c_cs_employees IS
        SELECT
            employee_id,
            first_name,
            last_name,
            salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    v_emp_id employees.employee_id%TYPE;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;

    v_total_employees NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_highest_name VARCHAR2(100);
BEGIN
    OPEN c_cs_employees;

    FETCH c_cs_employees
    INTO v_emp_id, v_first_name, v_last_name, v_salary;

    WHILE c_cs_employees%FOUND LOOP
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_salary;

        IF v_salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_total_employees = 1 OR v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_name := v_first_name || ' ' || v_last_name;
        END IF;

        FETCH c_cs_employees
        INTO v_emp_id, v_first_name, v_last_name, v_salary;
    END LOOP;

    CLOSE c_cs_employees;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(
            ROUND(v_total_salary / NULLIF(v_total_employees, 0), 2),
            '999,999.99'
        )
    );
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' || v_highest_name ||
        ' - RWF ' || TO_CHAR(v_highest_salary, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/


-- ============================================================
-- TASK E3: FOR LOOP - Academic Performance Table
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Numeric FOR loop processes student IDs 1001 through 1010.
-- Two CASE statements classify academic performance and course load.

DECLARE
    v_name VARCHAR2(100);
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(20);

    v_students_printed NUMBER := 0;
    v_summa NUMBER := 0;
    v_magna NUMBER := 0;
    v_cum_laude NUMBER := 0;
    v_satisfactory NUMBER := 0;
    v_probation NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'ID | Student Name | GPA | Performance | Course Load'
    );
    DBMS_OUTPUT.PUT_LINE(
        '--------------------------------------------------------'
    );

    FOR v_id IN 1001..1010 LOOP
        SELECT
            first_name || ' ' || last_name,
            gpa
        INTO
            v_name,
            v_gpa
        FROM students
        WHERE student_id = v_id;

        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE student_id = v_id;

        CASE
            WHEN v_gpa >= 3.9 THEN
                v_performance := 'Summa Cum Laude';
                v_summa := v_summa + 1;
            WHEN v_gpa >= 3.7 THEN
                v_performance := 'Magna Cum Laude';
                v_magna := v_magna + 1;
            WHEN v_gpa >= 3.5 THEN
                v_performance := 'Cum Laude';
                v_cum_laude := v_cum_laude + 1;
            WHEN v_gpa >= 3.0 THEN
                v_performance := 'Satisfactory';
                v_satisfactory := v_satisfactory + 1;
            ELSE
                v_performance := 'Probation';
                v_probation := v_probation + 1;
        END CASE;

        CASE
            WHEN v_enrollment_count <= 1 THEN
                v_course_load := 'Under-enrolled';
            WHEN v_enrollment_count <= 3 THEN
                v_course_load := 'Normal Load';
            ELSE
                v_course_load := 'Full Load';
        END CASE;

        v_students_printed := v_students_printed + 1;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || v_id ||
            ' | ' || RPAD(v_name, 18) ||
            ' | GPA:' || TO_CHAR(v_gpa, '0.0') ||
            ' | ' || RPAD(v_performance, 18) ||
            ' | ' || v_course_load
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(
        'Students Printed: ' || v_students_printed
    );
    DBMS_OUTPUT.PUT_LINE(
        'Summa Cum Laude: ' || v_summa
    );
    DBMS_OUTPUT.PUT_LINE(
        'Magna Cum Laude: ' || v_magna
    );
    DBMS_OUTPUT.PUT_LINE(
        'Cum Laude: ' || v_cum_laude
    );
    DBMS_OUTPUT.PUT_LINE(
        'Satisfactory: ' || v_satisfactory
    );
    DBMS_OUTPUT.PUT_LINE(
        'Probation: ' || v_probation
    );
END;
/


-- ============================================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Combines:
--   1. %ROWTYPE and IF/ELSIF/ELSE
--   2. CASE for pay grade and IF for raise recommendation
--   3. FOR loop for department analysis
--   4. Formatted DBMS_OUTPUT report
--
-- Pay-grade ranges designed for this task:
--   Grade 1: salary >= 120,000
--   Grade 2: salary 100,000 - 119,999.99
--   Grade 3: salary 85,000 - 99,999.99
--   Grade 4: salary 70,000 - 84,999.99
--   Grade 5: salary < 70,000

DECLARE
    v_employee employees%ROWTYPE;

    v_years_service NUMBER;
    v_service_status VARCHAR2(20);

    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(50);
    v_proposed_salary NUMBER;

    v_colleagues NUMBER := 0;
    v_department_highest_salary NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;
BEGIN

    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_service :=
        ROUND(
            MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12,
            1
        );

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;


    CASE
        WHEN v_employee.salary >= 120000 THEN
            v_pay_grade := 1;
        WHEN v_employee.salary >= 100000 THEN
            v_pay_grade := 2;
        WHEN v_employee.salary >= 85000 THEN
            v_pay_grade := 3;
        WHEN v_employee.salary >= 70000 THEN
            v_pay_grade := 4;
        ELSE
            v_pay_grade := 5;
    END CASE;

    IF v_years_service > 3 AND v_employee.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    END IF;


    FOR dept_emp IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
        ORDER BY employee_id
    ) LOOP
        IF dept_emp.employee_id <> v_employee.employee_id THEN
            v_colleagues := v_colleagues + 1;

            IF dept_emp.salary > v_employee.salary THEN
                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;
            END IF;
        END IF;

        IF dept_emp.salary > v_department_highest_salary THEN
            v_department_highest_salary := dept_emp.salary;
        END IF;
    END LOOP;

    -- Step 4: Required report layout.
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE(
        'EMPLOYEE PROFILE REPORT'
    );
    DBMS_OUTPUT.PUT_LINE(
        'AUCA Staff Records System'
    );
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name ||
        ' (ID: ' || v_employee.employee_id || ')'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );
    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title
    );
    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' ||
        TO_CHAR(v_employee.hire_date, 'DD-MON-RR') ||
        ' | Years of Service: ' || v_years_service
    );
    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' || v_service_status
    );
    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, '999,999') ||
        ' | Pay Grade: ' || v_pay_grade
    );
    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' || v_raise_status
    );
    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' || v_colleagues
    );
    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_department_highest_salary, '999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' ||
        v_colleagues_earning_more
    );
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
END;
/


-- ============================================================
-- TASK G1: SQL Version of the E2 Salary Report
-- Student: IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
-- Plain SQL version of the same Computer Science figures used
-- in E2. No PL/SQL is used here.

SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(first_name || ' ' || last_name)
        KEEP (DENSE_RANK FIRST ORDER BY salary DESC, employee_id)
        AS highest_paid_employee,
    MAX(salary) AS highest_paid_salary
FROM employees
WHERE department = 'Computer Science';
