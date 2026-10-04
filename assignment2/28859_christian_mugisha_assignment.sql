-- ===========================================
-- TASK A1: SQL Recap(group by, having, order by, aggregate functions)
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
SELECT reads the required department columns. LEFT JOIN keeps departments
with no employees, while COUNT, SUM, and AVG calculate employee totals and
salary statistics. DISTINCT prevents duplicate employee counts, NVL replaces
NULL totals with zero, ROUND formats the average, the subquery counts courses,
GROUP BY enables the aggregates, and ORDER BY sorts the salary totals.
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
SELECT retrieves each department budget. LEFT JOIN includes departments
without employees, SUM totals salaries, NVL changes a NULL total to zero,
and subtraction calculates the budget difference. GROUP BY supports the
aggregate, while HAVING keeps only departments whose salary bill exceeds
their budget.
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
DECLARE begins the PL/SQL declaration section. VARCHAR2, NUMBER, DATE, and
BOOLEAN variables store text, numbers, a date, and the true/false result.
The assignments provide sample values, DBMS_OUTPUT.PUT_LINE displays them,
and IF/ELSE tests whether credits meet the heavy-course threshold.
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
%TYPE copies the courses-column data types so variables remain compatible.
SELECT INTO retrieves one course, WHERE identifies course_id 110, and
DBMS_OUTPUT.PUT_LINE displays the selected values. IF checks max_students
against 25 and prints a message when seats are limited.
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
%ROWTYPE stores every column from one employee row. SELECT * INTO fetches
employee 22, WHERE identifies that row, and MONTHS_BETWEEN divided by 12
calculates service years; TRUNC removes incomplete years. DBMS_OUTPUT displays
the selected fields, while EXTRACT returns the hire year.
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
%ROWTYPE holds employee 1 fetched by SELECT INTO and WHERE. NVL converts a
NULL commission to zero before calculating potential earnings. IF/ELSIF/ELSE
classifies the employee using commission and salary conditions, and
DBMS_OUTPUT.PUT_LINE prints the classification and calculated total.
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
%ROWTYPE stores course 103 fetched by SELECT INTO. COUNT(*) counts its
enrollments into a NUMBER variable. IF/ELSIF/ELSE compares that count with
50%, 80%, and full capacity to assign a status, and DBMS_OUTPUT displays the
course details and result.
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
%ROWTYPE stores student 1020 fetched by SELECT INTO and WHERE. MONTHS_BETWEEN
and division by 12 calculate age, while TRUNC keeps complete years and
EXTRACT obtains the enrollment year. IF/ELSIF/ELSE assigns an age category;
the second IF identifies the 2023 cohort, and DBMS_OUTPUT displays results.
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
%TYPE keeps score and grade variables compatible with their table columns.
SELECT INTO fetches enrollment 5. CASE checks NULL first, then tests score
ranges from highest to lowest to calculate a grade. DBMS_OUTPUT displays both
grades, and IF/ELSE compares them to report whether they match.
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
%ROWTYPE stores the department row selected by SELECT INTO and WHERE. The
simple CASE matches department_name to a building code; the searched CASE
compares budget thresholds to assign funding status. DBMS_OUTPUT prints the
department, code, budget, and status.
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
%ROWTYPE stores employee 14 fetched by SELECT INTO. Searched CASE assigns a
rank and title; UPPER with LIKE makes keyword matching case-insensitive and
OR supports either technical or administrative title. DBMS_OUTPUT displays
the profile, while IF checks rank and salary for promotion eligibility.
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

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
DECLARE stores the fee, course values, and running totals. LOOP repeats
SELECT INTO for the current course; WHERE chooses its ID. Assignments add
credits and tuition, DBMS_OUTPUT shows progress, EXIT WHEN stops at 15 credits,
and incrementing the ID moves to the next course. Final output uses TO_CHAR
to format the totals and average.
*/

DECLARE
    v_tuition_per_credit NUMBER := 150000;

    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;

    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition
                           + (v_credits * v_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ') | Total: ' ||
            v_total_credits || ' credits | RWF ' ||
            TO_CHAR(
                v_credits * v_tuition_per_credit,
                '999,999,999'
            )
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Final Total: ' || v_total_credits || ' credits'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Tuition: RWF ' ||
        TO_CHAR(v_total_tuition, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Cost per Credit: RWF ' ||
        TO_CHAR(
            v_total_tuition / v_total_credits,
            '999,999,999'
        )
    );
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
MIN and MAX find the ID range for Computer Science. WHILE repeats while the
current ID is in that range; SELECT INTO fetches each matching employee.
The name expression joins first_name and last_name because EMPLOYEES has no
full_name column. Counters and additions build totals, IF tests high/low
salary thresholds and the highest salary, EXCEPTION handles missing IDs, and
DBMS_OUTPUT prints the report. TO_CHAR formats monetary values.
*/

DECLARE
    v_employee_id employees.employee_id%TYPE;
    v_full_name VARCHAR2(201);
    v_salary employees.salary%TYPE;

    v_total_employees NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;

    v_highest_salary employees.salary%TYPE := 0;
    v_highest_name VARCHAR2(201);

    v_current_id employees.employee_id%TYPE;
    v_max_id employees.employee_id%TYPE;
BEGIN
    SELECT MIN(employee_id)
    INTO v_current_id
    FROM employees
    WHERE department = 'Computer Science';

    SELECT MAX(employee_id)
    INTO v_max_id
    FROM employees
    WHERE department = 'Computer Science';

    WHILE v_current_id <= v_max_id LOOP

        BEGIN
            SELECT employee_id, first_name || ' ' || last_name, salary
            INTO v_employee_id, v_full_name, v_salary
            FROM employees
            WHERE employee_id = v_current_id
              AND department = 'Computer Science';

            v_total_employees := v_total_employees + 1;

            v_total_salary := v_total_salary + v_salary;

            IF v_salary > 75000 THEN
                v_high_earners := v_high_earners + 1;
            END IF;

            IF v_salary < 65000 THEN
                v_low_earners := v_low_earners + 1;
            END IF;

            IF v_salary > v_highest_salary THEN
                v_highest_salary := v_salary;
                v_highest_name := v_full_name;
            END IF;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;

        v_current_id := v_current_id + 1;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        '===== Computer Science Salary Report ====='
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Employees: ' || v_total_employees
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(
            v_total_salary / v_total_employees,
            '999,999.00'
        )
    );

    DBMS_OUTPUT.PUT_LINE(
        'High Earners (>75k): ' || v_high_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Low Earners (<65k): ' || v_low_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' || v_highest_name ||
        ' - RWF ' ||
        TO_CHAR(v_highest_salary, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        '=========================================='
    );
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
The FOR range visits student IDs 1001 to 1010 automatically. SELECT INTO
retrieves each student's name and GPA; the name expression joins first_name
and last_name because the table stores them separately. COUNT(*) measures
course load, and CASE assigns performance and enrollment labels. DBMS_OUTPUT
prints each row, counters record category totals, the second CASE updates the
matching counter, and the final output displays the summary.
*/

DECLARE
v_student_name VARCHAR2(201);
v_gpa students.gpa%TYPE;
v_enrollment_count NUMBER;
v_performance_label VARCHAR2(30);
v_course_load VARCHAR2(30);
v_students_printed NUMBER := 0;
v_summa NUMBER := 0;
v_magna NUMBER := 0;
v_cum_laude NUMBER := 0;
v_satisfactory NUMBER := 0;
v_probation NUMBER := 0;
BEGIN
FOR v_student_id IN 1001..1010 LOOP
SELECT first_name || ' ' || last_name, gpa
INTO v_student_name, v_gpa
FROM students
WHERE student_id = v_student_id;

SELECT COUNT(*)
INTO v_enrollment_count
FROM enrollments
WHERE student_id = v_student_id;

v_performance_label :=
    CASE
        WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
        WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
        WHEN v_gpa >= 3.5 THEN 'Cum Laude'
        WHEN v_gpa >= 3.0 THEN 'Satisfactory'
        ELSE 'Probation'
    END;
v_course_load :=
    CASE
        WHEN v_enrollment_count <= 1 THEN 'Under-enrolled'
        WHEN v_enrollment_count <= 3 THEN 'Normal Load'
        ELSE 'Full Load'
    END;
DBMS_OUTPUT.PUT_LINE(
    'ID:' || v_student_id ||
    ' | ' || v_student_name ||
    ' | GPA:' || TO_CHAR(v_gpa, '0.0') ||
    ' | ' || v_performance_label ||
    ' | ' || v_course_load
);
v_students_printed := v_students_printed + 1;

CASE v_performance_label
    WHEN 'Summa Cum Laude' THEN
        v_summa := v_summa + 1;
    WHEN 'Magna Cum Laude' THEN
        v_magna := v_magna + 1;
    WHEN 'Cum Laude' THEN
        v_cum_laude := v_cum_laude + 1;
    WHEN 'Satisfactory' THEN
        v_satisfactory := v_satisfactory + 1;
    WHEN 'Probation' THEN
        v_probation := v_probation + 1;
END CASE;
END LOOP;

    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');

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

-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
%ROWTYPE stores the complete employee row selected by SELECT INTO and WHERE.
MONTHS_BETWEEN and division by 12 calculate service time; IF/ELSIF/ELSE
assigns the service status. CASE maps salary ranges to pay grades, and AND
requires both service and salary conditions before recommending a raise.
FOR with SELECT loops through the department; IF excludes the employee,
counts colleagues, and finds higher salaries. DBMS_OUTPUT.PUT_LINE prints
the report, while TO_CHAR formats dates, salaries, and service years.

The CASE ranges use ordered WHEN tests so each salary receives one grade:
below 60,000 = 1, 60,000-69,999 = 2, 70,000-79,999 = 3,
80,000-89,999 = 4, and 90,000 or more = 5.
*/

DECLARE
    v_employee employees%ROWTYPE;

    v_years_of_service NUMBER;
    v_service_status VARCHAR2(30);

    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;

    v_colleagues NUMBER := 0;
    v_highest_salary employees.salary%TYPE := 0;
    v_colleagues_earning_more NUMBER := 0;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_of_service :=
        MONTHS_BETWEEN(
            SYSDATE,
            v_employee.hire_date
        ) / 12;

    IF v_years_of_service < 2 THEN
        v_service_status := 'Probationary';

    ELSIF v_years_of_service <= 5 THEN
        v_service_status := 'Confirmed';

    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    v_pay_grade :=
        CASE
            WHEN v_employee.salary < 60000 THEN 1
            WHEN v_employee.salary < 70000 THEN 2
            WHEN v_employee.salary < 80000 THEN 3
            WHEN v_employee.salary < 90000 THEN 4
            ELSE 5
        END;
    IF v_years_of_service > 3
       AND v_employee.salary < 85000 THEN

        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;

    ELSE

        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;

    END IF;

    FOR v_colleague IN (
        SELECT employee_id, first_name || ' ' || last_name, salary
        FROM employees
        WHERE department = v_employee.department
    ) LOOP
        IF v_colleague.employee_id <> v_employee.employee_id THEN

            v_colleagues := v_colleagues + 1;

            IF v_colleague.salary > v_highest_salary THEN
                v_highest_salary := v_colleague.salary;
            END IF;

            IF v_colleague.salary > v_employee.salary THEN
                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;
            END IF;

        END IF;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE(
        ' EMPLOYEE PROFILE REPORT'
    );
    DBMS_OUTPUT.PUT_LINE(
        ' AUCA Staff Records System'
    );
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name || ' ' ||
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
        ' | Years of Service: ' ||
        TO_CHAR(v_years_of_service, '0.0')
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
        TO_CHAR(v_highest_salary, '999,999')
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

-- ===========================================
-- TASK G1: SQL - Computer Science Salary Report
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================

/*
SELECT reads Computer Science employees selected by WHERE. COUNT, SUM, and
AVG calculate totals, salary, and average salary; ROUND limits decimal places.
SUM with CASE counts rows above or below each salary threshold. MAX with KEEP
and DENSE_RANK FIRST returns the name tied to the highest salary, while MAX
returns that salary.
*/

SELECT
COUNT(*) AS total_employees,
SUM(e.salary) AS total_salary_bill,
ROUND(AVG(e.salary), 2) AS average_salary,
SUM(
    CASE
        WHEN e.salary > 75000 THEN 1
        ELSE 0
    END
) AS high_earners,
SUM(
    CASE
        WHEN e.salary < 65000 THEN 1
        ELSE 0
    END
) AS low_earners,
MAX(e.first_name || ' ' || e.last_name)
    KEEP (
        DENSE_RANK FIRST
        ORDER BY e.salary DESC
    ) AS highest_paid_employee,
MAX(e.salary) AS highest_paid_salary
FROM employees e
WHERE e.department = 'Computer Science';
