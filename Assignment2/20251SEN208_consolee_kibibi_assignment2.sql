-- ===========================================
-- TASK A1(a): Department Summary
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Lists every department with its employee count and total salary bill.
-- Also shows the average salary and number of courses offered.
-- A LEFT JOIN keeps departments that have no employees.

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

-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Groups employees by department and sums their salaries.
-- HAVING keeps only departments whose salary bill exceeds budget.
-- Also shows how much over budget each one is.

SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Declares variables for a course name, credits and start date.
-- Uses a Boolean to flag whether the course is heavy.
-- The Boolean is converted to text before printing.

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    v_heavy_course := v_credits >= 3;

    IF v_heavy_course THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' ||
                         TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Gets the details of course 110 using SELECT INTO.
-- Variables are declared with %TYPE to match the table columns.
-- Prints a warning if the course has limited seats.

DECLARE
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    SELECT course_name,
           instructor,
           credits,
           max_students
    INTO v_course_name,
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

-- ===========================================
-- TASK B3: %ROWTYPE Employee Record
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Uses %ROWTYPE to fetch the full record of employee 22.
-- Prints name, department, salary and hire year.
-- Also calculates the complete years of service.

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
        'Employee: ' || v_employee.first_name || ' ' ||
        v_employee.last_name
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

-- ===========================================
-- TASK C1: Employee Salary and Commission
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches employee 1 and classifies them with IF/ELSIF/ELSE.
-- The class depends on commission and salary.
-- Also calculates the total potential earnings.

DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;
    v_commission employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT first_name,
           last_name,
           salary,
           commission_pct
    INTO v_first_name,
         v_last_name,
         v_salary,
         v_commission
    FROM employees
    WHERE employee_id = 1;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Commission: ' || NVL(TO_CHAR(v_commission), '0')
    );

    IF v_commission IS NULL OR v_commission = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No commission');
    ELSIF v_salary >= 1000000 THEN
        DBMS_OUTPUT.PUT_LINE('High salary employee');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Commission-based employee');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' ||
        TO_CHAR(v_total_earnings, '999,999')
    );
END;
/

-- ===========================================
-- TASK C2: Course Enrollment Availability
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches course 103 and counts its enrolled students.
-- IF/ELSIF/ELSE compares enrollment with the maximum.
-- Reports whether the course is full, limited or open.

DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled_students NUMBER;
BEGIN
    SELECT course_name,
           max_students
    INTO v_course_name,
         v_max_students
    FROM courses
    WHERE course_id = 103;

    SELECT COUNT(*)
    INTO v_enrolled_students
    FROM enrollments
    WHERE course_id = 103;

    DBMS_OUTPUT.PUT_LINE(
        'Course: ' || v_course_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Maximum Students: ' || v_max_students
    );

    DBMS_OUTPUT.PUT_LINE(
        'Enrolled Students: ' || v_enrolled_students
    );

    IF v_enrolled_students >= v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Course is full');
    ELSIF v_enrolled_students >= v_max_students * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Limited availability');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Seats available');
    END IF;
END;
/

-- ===========================================
-- TASK C3: Student Age and Enrollment Check
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches student 1020 and calculates their age.
-- IF/ELSIF/ELSE classifies the student by age.
-- A separate IF checks for enrollment in 2023.

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_age NUMBER;
    v_enrolled_2023 NUMBER;
BEGIN
    SELECT first_name,
           last_name,
           date_of_birth
    INTO v_first_name,
         v_last_name,
         v_date_of_birth
    FROM students
    WHERE student_id = 1020;

    v_age :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    SELECT COUNT(*)
    INTO v_enrolled_2023
    FROM enrollments
    WHERE student_id = 1020
      AND EXTRACT(YEAR FROM enrollment_date) = 2023;

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Age: ' || v_age
    );

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Student is a minor');
    ELSIF v_age < 25 THEN
        DBMS_OUTPUT.PUT_LINE('Student is a young adult');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Student is an adult');
    END IF;

    IF v_enrolled_2023 > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Student enrolled in 2023'
        );
    END IF;
END;
/

-- ===========================================
-- TASK D1: Searched CASE Grade Evaluation
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches the score and stored grade of enrollment 5.
-- A searched CASE derives the grade from the score.
-- The calculated grade is compared with the stored one.

DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_calculated_grade VARCHAR2(1);
BEGIN
    SELECT score,
           grade
    INTO v_score,
         v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    v_calculated_grade :=
        CASE
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Score: ' || v_score
    );

    DBMS_OUTPUT.PUT_LINE(
        'Stored Grade: ' || v_stored_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Calculated Grade: ' || v_calculated_grade
    );

    IF v_calculated_grade = v_stored_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade matches stored grade');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade does not match stored grade');
    END IF;
END;
/

-- ===========================================
-- TASK D2: Department CASE Statements
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches the Computer Science department record.
-- A simple CASE assigns the building code.
-- A CASE expression sets the budget status.

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(10);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT department_name,
           budget
    INTO v_department_name,
         v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'CS-BLDG'
            WHEN 'Physics' THEN 'PHY-BLDG'
            WHEN 'History' THEN 'HIS-BLDG'
            ELSE 'OTHER'
        END;

    v_budget_status :=
        CASE
            WHEN v_budget >= 10000000 THEN 'High Budget'
            WHEN v_budget >= 5000000 THEN 'Medium Budget'
            ELSE 'Low Budget'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Building Code: ' || v_building_code
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget: RWF ' || TO_CHAR(v_budget, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' || v_budget_status
    );
END;
/

-- ===========================================
-- TASK D3: Employee Rank and Promotion
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Fetches employee 14 (Nina, Assistant Professor).
-- A searched CASE assigns the employee's rank.
-- IF conditions check promotion eligibility.

DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank VARCHAR2(30);
BEGIN
    SELECT first_name,
           last_name,
           job_title,
           salary
    INTO v_first_name,
         v_last_name,
         v_job_title,
         v_salary
    FROM employees
    WHERE employee_id = 14;

    v_rank :=
        CASE
            WHEN v_job_title LIKE '%Professor%' THEN 'Professor Rank'
            WHEN v_job_title LIKE '%Associate%' THEN 'Associate Rank'
            WHEN v_job_title LIKE '%Assistant%' THEN 'Assistant Rank'
            ELSE 'Other Staff'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank: ' || v_rank
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_salary, '999,999')
    );

    IF v_job_title = 'Assistant Professor'
       AND v_salary >= 800000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Promotion eligible'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Not currently eligible for promotion'
        );
    END IF;
END;
/


-- ===========================================
-- TASK E1: Basic LOOP - Course Credits
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- A basic LOOP goes through courses starting at 101.
-- Cost is calculated at RWF 150,000 per credit.
-- The loop exits once 15 credits are reached.

DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_cost NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_cost := v_total_cost + (v_credits * 150000);

        DBMS_OUTPUT.PUT_LINE(
            'Course ID: ' || v_course_id ||
            ' | Course: ' || v_course_name ||
            ' | Credits: ' || v_credits
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total Credits: ' || v_total_credits
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Cost: RWF ' ||
        TO_CHAR(v_total_cost, '999,999,999')
    );
END;
/

-- ===========================================
-- TASK E2: WHILE LOOP - Computer Science Report
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- A WHILE LOOP goes through Computer Science employees.
-- Calculates total salary and counts high and low earners.
-- Also identifies the highest-paid employee.

DECLARE
    v_employee_id employees.employee_id%TYPE;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;

    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_highest_employee VARCHAR2(100);

    v_count NUMBER;
    v_position NUMBER := 1;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM employees
    WHERE department = 'Computer Science';

    WHILE v_position <= v_count LOOP

        SELECT employee_id,
               first_name,
               last_name,
               salary
        INTO v_employee_id,
             v_first_name,
             v_last_name,
             v_salary
        FROM (
            SELECT employee_id,
                   first_name,
                   last_name,
                   salary,
                   ROW_NUMBER() OVER (ORDER BY employee_id) AS rn
            FROM employees
            WHERE department = 'Computer Science'
        )
        WHERE rn = v_position;

        v_total_salary := v_total_salary + v_salary;

        IF v_salary >= 1000000 THEN
            v_high_earners := v_high_earners + 1;
        ELSE
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_employee :=
                v_first_name || ' ' || v_last_name;
        END IF;

        v_position := v_position + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Department: Computer Science'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary: RWF ' ||
        TO_CHAR(v_total_salary, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'High Earners: ' || v_high_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Low Earners: ' || v_low_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid Employee: ' || v_highest_employee
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, '999,999,999')
    );
END;
/

-- ===========================================
-- TASK E3: Numeric FOR LOOP - Student Report
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- A numeric FOR LOOP goes through students 1001 to 1010.
-- Shows each student's GPA and enrollment count.
-- CASE statements rate performance and course load.

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(30);

    v_total_students NUMBER := 0;
    v_total_enrollments NUMBER := 0;
BEGIN
    FOR v_student_id IN 1001..1010 LOOP

        BEGIN
            SELECT first_name,
                   last_name,
                   gpa
            INTO v_first_name,
                 v_last_name,
                 v_gpa
            FROM students
            WHERE student_id = v_student_id;

            SELECT COUNT(*)
            INTO v_enrollment_count
            FROM enrollments
            WHERE student_id = v_student_id;

            v_performance :=
                CASE
                    WHEN v_gpa >= 3.7 THEN 'Excellent'
                    WHEN v_gpa >= 3.0 THEN 'Good'
                    WHEN v_gpa >= 2.0 THEN 'Satisfactory'
                    ELSE 'Needs Improvement'
                END;

            v_course_load :=
                CASE
                    WHEN v_enrollment_count >= 4 THEN 'Heavy'
                    WHEN v_enrollment_count >= 2 THEN 'Normal'
                    ELSE 'Light'
                END;

            DBMS_OUTPUT.PUT_LINE(
                'Student ID: ' || v_student_id ||
                ' | Name: ' || v_first_name || ' ' || v_last_name ||
                ' | GPA: ' || v_gpa ||
                ' | Enrollments: ' || v_enrollment_count ||
                ' | Performance: ' || v_performance ||
                ' | Course Load: ' || v_course_load
            );

            v_total_students := v_total_students + 1;
            v_total_enrollments :=
                v_total_enrollments + v_enrollment_count;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE(
                    'Student ID ' || v_student_id ||
                    ' was not found.'
                );
        END;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total Students Processed: ' || v_total_students
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Enrollments: ' || v_total_enrollments
    );
END;
/

-- ===========================================
-- TASK F1: Combined Employee Analysis
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Uses %ROWTYPE to fetch employee 5.
-- Calculates years of service, pay grade and raise advice.
-- A FOR LOOP then lists colleagues in the same department.

DECLARE
    v_employee employees%ROWTYPE;
    v_years_service NUMBER;
    v_service_class VARCHAR2(30);
    v_pay_grade VARCHAR2(20);
    v_raise_recommendation VARCHAR2(50);
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_service :=
        TRUNC(
            MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
        );

    IF v_years_service >= 10 THEN
        v_service_class := 'Long Service';
    ELSIF v_years_service >= 5 THEN
        v_service_class := 'Experienced';
    ELSE
        v_service_class := 'Recent Employee';
    END IF;

    v_pay_grade :=
        CASE
            WHEN v_employee.salary >= 1500000 THEN 'Grade A'
            WHEN v_employee.salary >= 1000000 THEN 'Grade B'
            WHEN v_employee.salary >= 500000 THEN 'Grade C'
            ELSE 'Grade D'
        END;

    IF v_employee.salary < 1000000
       AND v_years_service >= 5 THEN
        v_raise_recommendation := 'Raise recommended';
    ELSE
        v_raise_recommendation := 'No raise recommended';
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== EMPLOYEE REPORT =====');

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Employee ID: ' || v_employee.employee_id
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Years of Service: ' || v_years_service
    );

    DBMS_OUTPUT.PUT_LINE(
        'Service Classification: ' || v_service_class
    );

    DBMS_OUTPUT.PUT_LINE(
        'Pay Grade: ' || v_pay_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Raise Recommendation: ' ||
        v_raise_recommendation
    );

    DBMS_OUTPUT.PUT_LINE('----- COLLEAGUES -----');

    FOR colleague IN (
        SELECT employee_id,
               first_name,
               last_name,
               job_title,
               salary
        FROM employees
        WHERE department = v_employee.department
          AND employee_id <> v_employee.employee_id
        ORDER BY employee_id
    ) LOOP

        DBMS_OUTPUT.PUT_LINE(
            'ID: ' || colleague.employee_id ||
            ' | Name: ' ||
            colleague.first_name || ' ' ||
            colleague.last_name ||
            ' | Job: ' || colleague.job_title ||
            ' | Salary: RWF ' ||
            TO_CHAR(colleague.salary, '999,999,999')
        );

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('===== END REPORT =====');
END;
/

-- ===========================================
-- TASK G1: SQL Comparison with E2
-- Student: KIBIBI Consolee | ID: 20251SEN208
-- ===========================================
-- Plain SQL version of the E2 Computer Science summary.
-- Returns total salary, high and low earners, and top salary.
-- Can be compared directly with the E2 output.

SELECT
    'Computer Science' AS department,
    NVL(SUM(salary), 0) AS total_salary,
    SUM(
        CASE
            WHEN salary >= 1000000 THEN 1
            ELSE 0
        END
    ) AS high_earners,
    SUM(
        CASE
            WHEN salary < 1000000 THEN 1
            ELSE 0
        END
    ) AS low_earners,
    MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';
