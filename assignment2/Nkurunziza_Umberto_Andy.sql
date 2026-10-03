-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2: Complete SQL and PL/SQL solutions in section order.
-- Each task includes its question and expected-output notes before the executable block.
-- Run one query or PL/SQL block at a time; comments are kept between blocks, not inside code.


-- TASK 2 | SECTION A: SQL RECAP

-- ===========================================
-- TASK A1(A) DEPARTMENT SUMMARY
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: For every department show its name, location, employee count, salary total, average salary (2
--          decimals), and course count. Keep departments with no employees/courses; use LEFT JOIN for
--          employees and a correlated course-count subquery; sort by total salary descending.
-- Expected output: Screenshot figures: Computer Science 16 / RWF 1,147,000 / 71,687.50 / 10 courses; Business 9 /
--          517,000 / 57,444.44 / 1; Engineering 6 / 438,900 / 73,150 / 0; Psychology 5 / 335,000 / 67,000 /
--          1; Mathematics 4 / 330,000 / 82,500 / 2; English 0 / 0 / 0 / 1. Output columns include
--          department, location, employee_count, total_salary_bill, average_salary and course_count.

-- Purpose: SQL/PLSQL solution for A1(a) Department summary.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id) AS employee_count,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
       (
           SELECT COUNT(*)
           FROM courses c
           WHERE c.department = d.department_name
       ) AS course_count
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_id,
         d.department_name,
         d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(B) DEPARTMENTS OVER BUDGET
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Using GROUP BY and HAVING, list departments whose salary bill exceeds budget and show the
--          over-budget amount.
-- Expected output: Columns: DEPARTMENT_NAME, BUDGET, TOTAL_SALARY_BILL, AMOUNT_OVER_BUDGET. Supplied screenshot:
--          Computer Science, 750,000, 1,147,000, 397,000.

-- Purpose: SQL/PLSQL solution for A1(b) Departments over budget.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SELECT d.department_name,
       d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
     ON e.department = d.department_name
GROUP BY d.department_id,
         d.department_name,
         d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;

-- TASK 2 | SECTION B: PL/SQL BASICS

-- ===========================================
-- TASK B1. DECLARE VARIABLES AND PRINT THEIR VALUES
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Declare a course name, NUMBER(1) credits, date DATE '2024-09-01', and BOOLEAN (credits >= 3);
--          print all four, converting Boolean to text.
-- Expected output: Expected DBMS_OUTPUT: Course: Database Management Systems; Credits: 4; Semester Start:
--          01-SEP-24; Heavy Course: TRUE.

-- Purpose: SQL/PLSQL solution for B1. Declare variables and print their values.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits     NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
BEGIN
    v_heavy_course := v_credits >= 3;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-RR'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' ||
        CASE WHEN v_heavy_course THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2. FETCH COURSE 110 WITH `%TYPE` VARIABLES
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use SELECT INTO and %TYPE variables to fetch course 110's name, instructor, credits and
--          max_students. Print the details and a limited-seats message when capacity <= 25.
-- Expected output: If present: Machine Learning, Dr. Thomas, 4 credits, capacity 20, then Limited seats available!
--          Supplied screenshot instead says No course found with course_id 110.

-- Purpose: SQL/PLSQL solution for B2. Fetch course 110 with `%TYPE` variables.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No course found with course_id 110.');
END;
/

-- ===========================================
-- TASK B3. FETCH EMPLOYEE 22 WITH `%ROWTYPE`
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee_id 22 into employees%ROWTYPE; print name, department, salary, hire year and
--          complete years worked.
-- Expected output: Supplied output: Amy Professor; Computer Science; RWF 102,000; hire year 2014; 12 complete years
--          (the tenure value changes over time).

-- Purpose: SQL/PLSQL solution for B3. Fetch employee 22 with `%ROWTYPE`.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_employee.salary, 'FM$999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Hire year: ' || EXTRACT(YEAR FROM v_employee.hire_date));

    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Complete years worked: ' || v_years_worked);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 22.');
END;
/

-- TASK 2 | SECTION C: CONDITIONAL LOGIC

-- ===========================================
-- TASK C1. EMPLOYEE COMMISSION CHECKER
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee 1 and use IF/ELSIF/ELSE for the commission/salary message; print salary plus
--          commission earnings.
-- Expected output: Supplied output: High-value manager with commission; Total potential earnings: $89,250.00.

-- Purpose: SQL/PLSQL solution for C1. Employee commission checker.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee_id employees.employee_id%TYPE := 1;
    v_salary employees.salary%TYPE;
    v_commission_pct employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission_pct
    FROM employees
    WHERE employee_id = v_employee_id;

    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || TO_CHAR(v_total_earnings, 'FM$999,999,990.00'));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 1.');
END;
/

-- ===========================================
-- TASK C2. COURSE AVAILABILITY CHECK
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch course 103 and count enrollments. Compare count with 50%, 80% and full capacity
--          thresholds; print course, capacity, count and status.
-- Expected output: Status is one of Open, plenty of seats available / Filling up, limited seats / Almost full,
--          enroll soon / FULL, enrollment closed. Supplied screenshot says No course found with course_id
--          103.

-- Purpose: SQL/PLSQL solution for C2. Course availability check.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_course_id courses.course_id%TYPE := 103;
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(50);
BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = v_course_id;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = v_course_id;

    IF v_enrolled >= v_max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSIF v_enrolled >= v_max_students * 0.5 THEN
        v_status := 'Filling up, limited seats';
    ELSE
        v_status := 'Open, plenty of seats available';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No course found with course_id 103.');
END;
/

-- ===========================================
-- TASK C3. STUDENT AGE CHECK
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch student 1020; calculate whole-year age; print the age category and a separate 2023 cohort
--          or Joined in [year] message.
-- Expected output: For sample Tom Clark data: age category is based on current age; enrollment date 2024 gives
--          Joined in 2024. Supplied screenshot says student_id 1020 was not found.

-- Purpose: SQL/PLSQL solution for C3. Student age check.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_student_id students.student_id%TYPE := 1020;
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age NUMBER;
BEGIN
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = v_student_id;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enrollment_date));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No student found with student_id 1020.');
END;
/

-- TASK 2 | SECTION D: CASE STATEMENTS

-- ===========================================
-- TASK D1. SCORE TO GRADE CONVERSION
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch score and stored grade of enrollment 5; searched CASE converts score to A/B/C/D/F or Not
--          yet graded; compare and print the requested match message.
-- Expected output: If sample enrollment 5 exists with score 90.5 and grade A: Grade match: YES. Supplied screenshot
--          says No enrollment found with enrollment_id 5.

-- Purpose: SQL/PLSQL solution for D1. Score to grade conversion.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_enrollment_id enrollments.enrollment_id%TYPE := 5;
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = v_enrollment_id;

    v_computed_grade := CASE
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;

    IF v_score IS NOT NULL AND v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') ||
                             ', computed ' || v_computed_grade || ')');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found with enrollment_id 5.');
END;
/

-- ===========================================
-- TASK D2. DEPARTMENT BUILDING CODES AND BUDGET STATUS
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch Computer Science department. Simple CASE maps its name to a building code; CASE expression
--          assigns budget status.
-- Expected output: Supplied output: Computer Science; Building A - Floor 3; BLD-CS | ICT Wing; Well Funded.

-- Purpose: SQL/PLSQL solution for D2. Department building codes and budget status.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_department_name departments.department_name%TYPE := 'Computer Science';
    v_location departments.location%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT department_name, location, budget
    INTO v_department_name, v_location, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code := CASE v_department_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
        WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    END;

    v_budget_status := CASE
        WHEN v_budget > 600000 THEN 'Well Funded'
        WHEN v_budget >= 400000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Location: ' || v_location);
    DBMS_OUTPUT.PUT_LINE('Building code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget status: ' || v_budget_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Computer Science department was not found.');
END;
/

-- ===========================================
-- TASK D3. JOB TITLE RANK AND PROMOTION ELIGIBILITY
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee 14; searched CASE maps job title to rank number/title, print details, then test
--          promotion eligibility (rank <= 2 and salary < 100,000).
-- Expected output: Supplied output: Nina Professor; Assistant Professor; rank 3 Junior Academic; salary $88,000;
--          Not eligible for promotion yet.

-- Purpose: SQL/PLSQL solution for D3. Job title rank and promotion eligibility.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee_id employees.employee_id%TYPE := 14;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank_number NUMBER;
    v_rank_title VARCHAR2(30);
BEGIN
    SELECT first_name, last_name, job_title, salary
    INTO v_first_name, v_last_name, v_job_title, v_salary
    FROM employees
    WHERE employee_id = v_employee_id;

    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';
        WHEN INSTR(v_job_title, 'Developer') > 0 OR INSTR(v_job_title, 'Engineer') > 0 THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';
        WHEN INSTR(v_job_title, 'Admin') > 0 OR INSTR(v_job_title, 'Coordinator') > 0 THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Job title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_salary, 'FM$999,999,990.00'));

    IF v_rank_number <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 14.');
END;
/

-- TASK 2 | SECTION E: LOOPS

-- ===========================================
-- TASK E1. BASIC LOOP: TUITION FEE CALCULATOR
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Basic LOOP fetches courses by course_id from 101; add tuition at RWF 150,000 per credit until
--          total credits reach 15; print each addition, final total and average cost per credit.
-- Expected output: Supplied output reaches 17 credits after five courses; total RWF 2,550,000; average RWF 150,000
--          per credit.

-- Purpose: SQL/PLSQL solution for E1. Basic LOOP: tuition fee calculator.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    CURSOR c_courses IS
        SELECT course_name, credits
        FROM courses
        WHERE course_id >= 101
        ORDER BY course_id;

    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    v_added_courses NUMBER := 0;
    c_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course_name, v_credits;
        EXIT WHEN c_courses%NOTFOUND;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);
        v_added_courses := v_added_courses + 1;

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' ||
            v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999,990')
        );

        EXIT WHEN v_total_credits >= 15;
    END LOOP;
    CLOSE c_courses;

    IF v_total_credits > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999,990'));
        DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
            TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999,990'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('No courses were available to calculate tuition.');
    END IF;
END;
/

-- ===========================================
-- TASK E2. WHILE LOOP: COMPUTER SCIENCE SALARY REPORT
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use a WHILE loop to process Computer Science employees; total/count salaries, count salary
--          >75,000 and <65,000, and track highest-paid employee.
-- Expected output: Supplied output: 16 employees; salary bill RWF 1,147,000; average RWF 71,687.50; high earners 5;
--          low earners 4; Amy Professor - RWF 102,000.

-- Purpose: SQL/PLSQL solution for E2. WHILE loop: Computer Science salary report.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    CURSOR c_employees IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    TYPE t_employee_tab IS TABLE OF c_employees%ROWTYPE;
    v_employees t_employee_tab;
    v_total_salary NUMBER := 0;
    v_employee_count NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_salary employees.salary%TYPE := NULL;
    v_highest_name VARCHAR2(101);
    i PLS_INTEGER := 1;
BEGIN
    OPEN c_employees;
    FETCH c_employees BULK COLLECT INTO v_employees;
    CLOSE c_employees;

    WHILE i <= v_employees.COUNT LOOP
        v_employee_count := v_employee_count + 1;
        v_total_salary := v_total_salary + NVL(v_employees(i).salary, 0);

        IF v_employees(i).salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
        IF v_employees(i).salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
        IF v_highest_salary IS NULL OR v_employees(i).salary > v_highest_salary THEN
            v_highest_salary := v_employees(i).salary;
            v_highest_name := v_employees(i).first_name || ' ' || v_employees(i).last_name;
        END IF;

        i := i + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_employee_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, 'FM999,999,999,990'));
    IF v_employee_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' ||
            TO_CHAR(ROUND(v_total_salary / v_employee_count, 2), 'FM999,999,999,990.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    IF v_employee_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' ||
            TO_CHAR(v_highest_salary, 'FM999,999,999,990'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest Paid: None');
    END IF;
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3. NUMERIC FOR LOOP: ACADEMIC PERFORMANCE TABLE
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: FOR student IDs 1001-1010, fetch name/GPA and enrollment count; CASE labels performance and
--          course load; print one row each and totals by performance label.
-- Expected output: Expected format: ID:1001 | Alice Johnson | GPA:3.8 | Magna Cum Laude | [load]. Then rows for
--          1002-1010 and count per label. Supplied screenshot only shows ID 1010 not found and 0 printed;
--          it is partial and does not match the full loop output.

-- Purpose: SQL/PLSQL solution for E3. Numeric FOR loop: academic performance table.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(20);
    v_students_printed NUMBER := 0;
    v_summa_count NUMBER := 0;
    v_magna_count NUMBER := 0;
    v_cum_count NUMBER := 0;
    v_satisfactory_count NUMBER := 0;
    v_probation_count NUMBER := 0;
BEGIN
    FOR student_id IN 1001..1010 LOOP
        BEGIN
            SELECT first_name, last_name, gpa
            INTO v_first_name, v_last_name, v_gpa
            FROM students
            WHERE students.student_id = student_id;

            SELECT COUNT(*)
            INTO v_enrollment_count
            FROM enrollments
            WHERE enrollments.student_id = student_id;

            v_performance := CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE 'Probation'
            END;

            v_course_load := CASE
                WHEN v_enrollment_count <= 1 THEN 'Under-enrolled'
                WHEN v_enrollment_count <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
            END;

            DBMS_OUTPUT.PUT_LINE(
                'ID:' || student_id || ' | ' || v_first_name || ' ' || v_last_name ||
                ' | GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' || v_performance ||
                ' | ' || v_course_load
            );
            v_students_printed := v_students_printed + 1;

            CASE v_performance
                WHEN 'Summa Cum Laude' THEN v_summa_count := v_summa_count + 1;
                WHEN 'Magna Cum Laude' THEN v_magna_count := v_magna_count + 1;
                WHEN 'Cum Laude' THEN v_cum_count := v_cum_count + 1;
                WHEN 'Satisfactory' THEN v_satisfactory_count := v_satisfactory_count + 1;
                ELSE v_probation_count := v_probation_count + 1;
            END CASE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('ID:' || student_id || ' | Student not found');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_students_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_count);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna_count);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum_count);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory_count);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation_count);
END;
/

-- TASK 2 | SECTION F: BONUS

-- ===========================================
-- TASK F1: Rank students within enrollment-date cohorts
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use RANK over each distinct enrollment_date cohort, highest GPA first.
-- Expected output: Columns: STUDENT_NAME, ENROLLMENT_DATE, GPA, COHORT_RANK. Tied GPAs share a rank.

-- Purpose: RANK partitions students by enrollment date and sorts each cohort by GPA.
-- ===========================================
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date, gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students
ORDER BY enrollment_date, cohort_rank;

-- TASK 2 | SECTION G: SQL

-- ===========================================
-- TASK G1. COMPUTER SCIENCE SALARY REPORT IN PLAIN SQL
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Write one SQL query returning the same E2 totals: employee count, salary total, average,
--          high/low-earner counts, highest-paid name and salary.
-- Expected output: Supplied output agrees with E2: 16, RWF 1,147,000, RWF 71,687.5, 5, 4, Amy Professor, RWF
--          102,000.

-- Purpose: SQL/PLSQL solution for G1. Computer Science salary report in plain SQL.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
WITH cs_employees AS (
    SELECT employee_id,
           first_name,
           last_name,
           salary
    FROM employees
    WHERE department = 'Computer Science'
),
cs_totals AS (
    SELECT COUNT(*) AS total_employees,
           NVL(SUM(salary), 0) AS total_salary_bill,
           NVL(ROUND(AVG(salary), 2), 0) AS average_salary,
           NVL(SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END), 0) AS high_earners,
           NVL(SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END), 0) AS low_earners
    FROM cs_employees
),
cs_highest AS (
    SELECT first_name || ' ' || last_name AS highest_paid_name,
           salary AS highest_paid_salary
    FROM cs_employees
    WHERE salary = (SELECT MAX(salary) FROM cs_employees)
    ORDER BY last_name, first_name, employee_id
    FETCH FIRST 1 ROW ONLY
)
SELECT t.total_employees,
       t.total_salary_bill,
       t.average_salary,
       t.high_earners,
       t.low_earners,
       h.highest_paid_name,
       h.highest_paid_salary
FROM cs_totals t
LEFT JOIN cs_highest h ON 1 = 1;
