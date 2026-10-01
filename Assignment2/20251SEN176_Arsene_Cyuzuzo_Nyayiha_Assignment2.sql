-- TASK A1(a)
-- Show employee and salary statistics for every department.
-- Use a correlated subquery to count courses without multiplying employee rows.
-- Student: Arsene Nyayiha | ID: 20251SEN176

SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS employee_count,
    NVL(SUM(e.salary), 0) AS total_salary,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.location
ORDER BY total_salary DESC;



-- TASK A1(b)
-- Show departments whose total employee salary exceeds their budget.
-- Student: Arsene Nyayiha | ID: 20251SEN176

SELECT
    d.department_name,
    d.budget,
    NVL(SUM(e.salary), 0) AS total_salary,
    NVL(SUM(e.salary), 0) - d.budget AS excess_amount
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING NVL(SUM(e.salary), 0) > d.budget
ORDER BY excess_amount DESC;



-- TASK B1
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_course_name VARCHAR2(100) := 'Database Development';
    v_credits     NUMBER(1)     := 3;
    v_start_date  DATE          := DATE '2024-09-01';
    v_is_major    BOOLEAN       := v_credits >= 3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Course name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Start date: ' || TO_CHAR(v_start_date, 'DD-MON-YYYY')
    );

    IF v_is_major THEN
        DBMS_OUTPUT.PUT_LINE('At least 3 credits: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('At least 3 credits: FALSE');
    END IF;
END;
/











-- TASK B2
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Warning: This course has limited capacity.');
    END IF;
END;
/

-- TASK B3
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_employee       employees%ROWTYPE;
    v_service_years  NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    v_service_years := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
    );

    DBMS_OUTPUT.PUT_LINE(
        'Employee name: ' ||
        v_employee.first_name || ' ' || v_employee.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
    DBMS_OUTPUT.PUT_LINE(
        'Hire year: ' || TO_CHAR(v_employee.hire_date, 'YYYY')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Completed years of service: ' || v_service_years
    );
END;
/












-- TASK C1
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_employee          employees%ROWTYPE;
    v_potential_earnings NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 1;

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

    v_potential_earnings :=
        v_employee.salary
        + (v_employee.salary * NVL(v_employee.commission_pct, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Total potential earnings: ' || v_potential_earnings
    );
END;
/

-- TASK C2
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_course_name        courses.course_name%TYPE;
    v_max_students       courses.max_students%TYPE;
    v_enrolled           NUMBER;
    v_availability       VARCHAR2(50);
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
        v_availability := 'Open, plenty of seats available';

    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_availability := 'Filling up, limited seats';

    ELSIF v_enrolled < v_max_students THEN
        v_availability := 'Almost full, enroll soon';

    ELSE
        v_availability := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_availability);
END;
/

-- TASK C3
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_student          students%ROWTYPE;
    v_age              NUMBER;
    v_enrollment_year  VARCHAR2(4);
BEGIN
    SELECT *
    INTO v_student
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12
    );

    v_enrollment_year := TO_CHAR(v_student.enrollment_date, 'YYYY');

    DBMS_OUTPUT.PUT_LINE(
        'Student name: ' ||
        v_student.first_name || ' ' || v_student.last_name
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

    IF v_enrollment_year = '2023' THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enrollment_year);
    END IF;
END;
/






-- TASK D1: Inspect enrollment 5

SELECT
    enrollment_id,
    score,
    grade
FROM enrollments
WHERE enrollment_id = 5;





-- TASK D1
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_score           enrollments.score%TYPE;
    v_stored_grade    enrollments.grade%TYPE;
    v_computed_grade  VARCHAR2(20);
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
    DBMS_OUTPUT.PUT_LINE('Stored grade: ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed_grade);

    IF v_stored_grade = v_computed_grade THEN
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
-- TASK D2
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_department   departments%ROWTYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT *
    INTO v_department
    FROM departments
    WHERE department_name = 'Computer Science';

    -- Simple CASE: compare one value with department names.
    CASE v_department.department_name
        WHEN 'Computer Science' THEN
            v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics' THEN
            v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business' THEN
            v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering' THEN
            v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology' THEN
            v_building_code := 'BLD-PS | Humanities Wing';
        ELSE
            v_building_code := 'BLD-GN | General Wing';
    END CASE;

    -- CASE expression: assign a status based on the budget.
    v_budget_status :=
        CASE
            WHEN v_department.budget > 600000 THEN 'Well Funded'
            WHEN v_department.budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department.department_name
    );
    DBMS_OUTPUT.PUT_LINE('Building code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: ' || v_department.budget);
    DBMS_OUTPUT.PUT_LINE('Budget status: ' || v_budget_status);
END;
/


-- TASK D3
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_employee    employees%ROWTYPE;
    v_rank_number NUMBER;
    v_rank_title  VARCHAR2(30);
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

        WHEN v_employee.job_title LIKE '%Developer%'
          OR v_employee.job_title LIKE '%Engineer%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';

        WHEN v_employee.job_title LIKE '%Admin%'
          OR v_employee.job_title LIKE '%Coordinator%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE(
        'Employee name: ' ||
        v_employee.first_name || ' ' || v_employee.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Job title: ' || v_employee.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);

    IF v_rank_number <= 2 AND v_employee.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/


-- TASK E1
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_course_id      courses.course_id%TYPE := 101;
    v_course_name    courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;
    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
    v_tuition_rate   CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        -- Fetch the next course in course_id order.
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        -- Add this course's credits and tuition.
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition
                           + (v_credits * v_tuition_rate);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ')' ||
            ' | Total: ' || v_total_credits || ' credits' ||
            ' | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999')
        );

        -- Stop once we have at least 15 credits.
        EXIT WHEN v_total_credits >= 15;

        -- Otherwise, move to the next course.
        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE(
        'Final total credits: ' || v_total_credits
    );
    DBMS_OUTPUT.PUT_LINE(
        'Final total tuition: RWF ' ||
        TO_CHAR(v_total_tuition, 'FM999,999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Average cost per credit: RWF ' ||
        TO_CHAR(
            v_total_tuition / v_total_credits,
            'FM999,999,999'
        )
    );
END;
/

-- TASK E2: Inspect Computer Science employees

SELECT
    employee_id,
    first_name,
    last_name,
    salary
FROM employees
WHERE department = 'Computer Science'
ORDER BY employee_id;

-- TASK E2
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_employees IS
        SELECT first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    v_employee        c_employees%ROWTYPE;
    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;
    v_highest_salary  NUMBER := 0;
    v_highest_name    VARCHAR2(101);
    v_average_salary  NUMBER := 0;
BEGIN
    OPEN c_employees;
    FETCH c_employees INTO v_employee;

    WHILE c_employees%FOUND LOOP
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_employee.salary;

        IF v_employee.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_employee.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_employee.salary > v_highest_salary THEN
            v_highest_salary := v_employee.salary;
            v_highest_name :=
                v_employee.first_name || ' ' || v_employee.last_name;
        END IF;

        FETCH c_employees INTO v_employee;
    END LOOP;

    CLOSE c_employees;

    IF v_total_employees > 0 THEN
        v_average_salary := v_total_salary / v_total_employees;
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        '===== Computer Science Salary Report ====='
    );
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, 'FM999,999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(v_average_salary, 'FM999,999,999.00')
    );
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' || v_highest_name ||
        ' - RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        '=========================================='
    );
END;
/









-- TASK E3: Inspect students and enrollment counts

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa,
    COUNT(e.enrollment_id) AS enrollment_count
FROM students s
LEFT JOIN enrollments e
    ON e.student_id = s.student_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa
ORDER BY s.student_id;




-- TASK E3
-- Student: Arsene Nyayiha | ID: 20251SEN176

SET SERVEROUTPUT ON;

DECLARE
    v_first_name       students.first_name%TYPE;
    v_last_name        students.last_name%TYPE;
    v_gpa              students.gpa%TYPE;
    v_enrollments      NUMBER;
    v_performance      VARCHAR2(30);
    v_course_load      VARCHAR2(20);

    v_students_printed NUMBER := 0;
    v_summa_count      NUMBER := 0;
    v_magna_count      NUMBER := 0;
    v_cum_count        NUMBER := 0;
    v_satisfactory     NUMBER := 0;
    v_probation        NUMBER := 0;
BEGIN
    FOR v_student_id IN 1001..1010 LOOP

        SELECT first_name, last_name, gpa
        INTO v_first_name, v_last_name, v_gpa
        FROM students
        WHERE student_id = v_student_id;

        SELECT COUNT(*)
        INTO v_enrollments
        FROM enrollments
        WHERE student_id = v_student_id;

        -- Classify academic performance.
        v_performance :=
            CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE 'Probation'
            END;

        -- Classify course load.
        v_course_load :=
            CASE
                WHEN v_enrollments <= 1 THEN 'Under-enrolled'
                WHEN v_enrollments <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
            END;

        -- Count each performance category.
        CASE v_performance
            WHEN 'Summa Cum Laude' THEN
                v_summa_count := v_summa_count + 1;
            WHEN 'Magna Cum Laude' THEN
                v_magna_count := v_magna_count + 1;
            WHEN 'Cum Laude' THEN
                v_cum_count := v_cum_count + 1;
            WHEN 'Satisfactory' THEN
                v_satisfactory := v_satisfactory + 1;
            ELSE
                v_probation := v_probation + 1;
        END CASE;

        v_students_printed := v_students_printed + 1;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || v_student_id ||
            ' | ' || RPAD(v_first_name || ' ' || v_last_name, 18) ||
            ' | GPA:' || v_gpa ||
            ' | ' || RPAD(v_performance, 18) ||
            ' | ' || v_course_load
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_students_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_count);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna_count);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum_count);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/






-- TASK F1
-- Student: Arsene Nyayiha | ID: 20251SEN176
--
-- Pay grade ranges:
-- Grade 1: salary below RWF 50,000
-- Grade 2: RWF 50,000 to below 65,000
-- Grade 3: RWF 65,000 to below 80,000
-- Grade 4: RWF 80,000 to below 100,000
-- Grade 5: RWF 100,000 and above

SET SERVEROUTPUT ON;

DECLARE
    v_employee               employees%ROWTYPE;
    v_years_of_service       NUMBER;
    v_service_status         VARCHAR2(20);
    v_pay_grade              NUMBER;
    v_raise_status           VARCHAR2(30);
    v_proposed_salary        NUMBER;

    v_colleague_count        NUMBER := 0;
    v_highest_salary         NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;

BEGIN
    -- STEP 1: Fetch Tom's full profile.
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_of_service :=
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;

    IF v_years_of_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_of_service <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- STEP 2: Assign a pay grade and check raise eligibility.
    v_pay_grade :=
        CASE
            WHEN v_employee.salary < 50000 THEN 1
            WHEN v_employee.salary < 65000 THEN 2
            WHEN v_employee.salary < 80000 THEN 3
            WHEN v_employee.salary < 100000 THEN 4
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

    -- STEP 3: Process all employees in Tom's department.
    FOR v_colleague IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    ) LOOP

        -- Highest salary includes Tom and all department employees.
        IF v_colleague.salary > v_highest_salary THEN
            v_highest_salary := v_colleague.salary;
        END IF;

        -- Exclude Tom from colleague statistics.
        IF v_colleague.employee_id <> v_employee.employee_id THEN
            v_colleague_count := v_colleague_count + 1;

            IF v_colleague.salary > v_employee.salary THEN
                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;
            END IF;
        END IF;

    END LOOP;

    -- STEP 4: Print the formatted report.
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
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
        TO_CHAR(v_years_of_service, 'FM9990.0')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' || v_service_status
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, 'FM999,999,999') ||
        ' | Pay Grade: ' || v_pay_grade
    );
    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' || v_raise_status
    );
    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );
    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' || v_colleague_count
    );
    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999,999')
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


-- TASK G1
-- Student: Arsene Nyayiha | ID: 20251SEN176
-- Plain SQL equivalent of the E2 Computer Science salary report

SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,

    SUM(
        CASE
            WHEN salary > 75000 THEN 1
            ELSE 0
        END
    ) AS high_earners,

    SUM(
        CASE
            WHEN salary < 65000 THEN 1
            ELSE 0
        END
    ) AS low_earners,

    MAX(first_name || ' ' || last_name)
        KEEP (DENSE_RANK FIRST ORDER BY salary DESC)
        AS highest_paid_employee,

    MAX(salary) AS highest_salary

FROM employees
WHERE department = 'Computer Science';







