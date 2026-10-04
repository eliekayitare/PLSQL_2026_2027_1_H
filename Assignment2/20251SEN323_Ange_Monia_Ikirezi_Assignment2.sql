-- Turn on output so DBMS_OUTPUT.PUT_LINE shows results
-- ============================================
-- TASK A1(a): SQL Recap for Department Summary
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Departments with no employees or no courses must still appear with 0 that is why
-- I used COALESCE and also LEFT JOIN.
Select d.department_name, d.location, COUNT(e.department) AS num_employees, COALESCE(SUM(e.salary), 0) AS total_salary_bill,
COALESCE(ROUND(AVG(e.salary),2),0)AS avg_salary, (select count(*)from courses c WHERE 
c.department = d.department_name) AS num_courses
FROM departments d LEFT JOIN employees e 
ON e.department = d.department_name GROUP BY d.department_name, d.location 
ORDER BY total_salary_bill DESC;
-- ============================================
-- TASK A1(b): SQL Recap for Departments Over Budget
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Using GROUP BY and HAVING, listing only the departments whose total
-- salary bill is greater than their budget. Displaying department name, budget,
-- total salary bill and the amount over budget.
SELECT d.department_name, d.budget, SUM(e.salary) AS total_salary_bill, SUM(e.salary)- d.budget AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e
  ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget -- HAVING keeps only departments over budget
ORDER BY amount_over_budget DESC;
--SECTION B:
-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Declare and set four variables (course name, credits, date,
-- BOOLEAN), then print all four in a formatted way.
-- BOOLEAN is TRUE if credits >= 3. Convert it to text before printing.
SET SERVEROUTPUT ON;

DECLARE
    v_course_name   VARCHAR2(100):= 'Database Management Systems';
    v_credits NUMBER(1):= 4;
    v_start_date DATE:= DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
v_heavy_course:= (v_credits >= 3);
if v_heavy_course THEN
v_heavy_text:= 'TRUE';
ELSE v_heavy_text:= 'FALSE';
END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || v_heavy_text);
        
END;
/
-- ============================================
-- TASK B2: %TYPE and SELECT INTO
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Using SELECT INTO and %TYPE variables, fetch the course name,
-- instructor, credits and max_students of course_id 110 and print them.
-- If the course has 25 or fewer seats, also print 'Limited seats available!'.
SET SERVEROUTPUT ON;

DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor COURSES.instructor%TYPE;
    v_credits COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
      INTO v_course_name, v_instructor, v_credits, v_max_students
      FROM COURSES
     WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
-- ============================================
-- TASK B3: %ROWTYPE and Years of Service
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Declare an employees%ROWTYPE variable and fetch the full row of
-- employee_id 22 (Amy), displaying her full name, department, salary and hire year
-- (use EXTRACT), Then calculate and print her complete years at the university.

SET SERVEROUTPUT ON;

DECLARE
    v_emp    employees%ROWTYPE;
    v_years  NUMBER;
BEGIN
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 22;

    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: '     || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: '  || EXTRACT(YEAR FROM v_emp.hire_date));
    DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years);
END;
/
--Section c:
-- ============================================
-- TASK C1: Employee Commission Checker
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch employee_id 1 (John Manager). Using IF/ELSIF/ELSE print
-- exactly ONE of four messages based on commission_pct and salary.
-- Also print total potential earnings: salary + (salary * NVL(commission_pct, 0)).
SET SERVEROUTPUT ON;

DECLARE
    v_emp     employees%ROWTYPE;
    v_total   NUMBER;
BEGIN
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 1;

    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));

    DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || v_total);
END;
/
-- ============================================
-- TASK C2: Course Availability Check
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch course_id 103 (PL/SQL Programming) and count its students in
-- ENROLLMENTS. Use IF/ELSIF to decide availability (Open / Filling up /
-- Almost full / FULL). Print course name, maximum capacity, current
-- enrollment and availability status.

SET SERVEROUTPUT ON;

DECLARE
    v_course_name   COURSES.course_name%TYPE;
    v_max_students  COURSES.max_students%TYPE;
    v_enrolled      NUMBER;
    v_status        VARCHAR2(50);
BEGIN
    SELECT course_name, max_students
      INTO v_course_name, v_max_students
      FROM COURSES
     WHERE course_id = 103;

    SELECT COUNT(*)
      INTO v_enrolled
      FROM ENROLLMENTS
     WHERE course_id = 103;

    IF v_enrolled >= v_max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSIF v_enrolled >= v_max_students * 0.5 THEN
        v_status := 'Filling up, limited seats';
    ELSE
        v_status := 'Open, plenty of seats available';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: '           || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: '           || v_status);
END;
/
-- ============================================
-- TASK C3: Student Age Check
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch student_id 1020 (Tom Clark) and calculate his age in whole
-- years with TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12). Use
-- IF/ELSIF/ELSE for the age group (under 18 / 18 to 25 / over 25). In a
-- SEPARATE IF, add a note about his enrollment year (2023 or another year).
SET SERVEROUTPUT ON;

DECLARE
    v_student  students%ROWTYPE;
    v_age      NUMBER;
    v_year     NUMBER;
BEGIN
    SELECT *
      INTO v_student
      FROM students
     WHERE student_id = 1020;

    v_age  := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);
    v_year := EXTRACT(YEAR FROM v_student.enrollment_date);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_student.first_name || ' ' || v_student.last_name);
    DBMS_OUTPUT.PUT_LINE('Age: '     || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    IF v_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
    END IF;
END;
/
--section D:
-- ============================================
-- TASK D1: Score to Grade Conversion
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch the score and stored grade of enrollment_id 5. Use a
-- SEARCHED CASE to convert the score to a letter grade (A/B/C/D/F, or
-- 'Not yet graded' if NULL). Compare with the stored grade and print
-- 'Grade match: YES' or 'Grade match: NO (stored X, computed Y)'
SET SERVEROUTPUT ON;

DECLARE
    v_score ENROLLMENTS.score%TYPE;
    v_stored ENROLLMENTS.grade%TYPE;
    v_computed  VARCHAR2(20);
BEGIN
    SELECT score, grade
      INTO v_score, v_stored
      FROM ENROLLMENTS
     WHERE enrollment_id = 5;

    v_computed := CASE
                      WHEN v_score IS NULL THEN 'Not yet graded'
                      WHEN v_score >= 90   THEN 'A'
                      WHEN v_score >= 80   THEN 'B'
                      WHEN v_score >= 70   THEN 'C'
                      WHEN v_score >= 60   THEN 'D'
                      ELSE 'F'
                  END;

    DBMS_OUTPUT.PUT_LINE('Score: '          || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored grade: '   || NVL(v_stored, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);

    IF v_stored = v_computed THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                             ', computed ' || v_computed || ')');
    END IF;
END;
/
- ============================================
-- TASK D2: Department Building Codes
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch the Computer Science row from DEPARTMENTS. Use a SIMPLE CASE
-- on department_name to assign a building code. Then use a CASE expression
-- INSIDE PUT_LINE to print the budget status (above 600,000 Well Funded,
-- 400,000 to 600,000 Adequately Funded, below 400,000 Underfunded).
SET SERVEROUTPUT ON;

DECLARE
    v_dept departments%ROWTYPE;
    v_building  VARCHAR2(50);
BEGIN
    SELECT *
      INTO v_dept
      FROM departments
     WHERE department_name = 'Computer Science' AND ROWNUM = 1;

    v_building := CASE v_dept.department_name
                      WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
                      WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
                      WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
                      WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
                      WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
                      ELSE 'BLD-GN | General Wing'
                  END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget: ' || v_dept.budget);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
        CASE
            WHEN v_dept.budget > 600000  THEN 'Well Funded'
            WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
            ELSE  'Underfunded'
        END);
END;
/
-- ============================================
-- TASK D3: Job Title Rank
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Fetch employee_id 14 (Nina). Use a SEARCHED CASE on job_title to
-- assign a rank number and rank title (Full / Associate / Assistant Professor,
-- titles containing Developer or Engineer, Admin or Coordinator, anything
-- else).Displaying name, job title, rank number, rank title and salary. Then use
-- an IF: 'Promotion eligible' if rank is 2 or better AND salary is below
-- 100,000, otherwise 'Not eligible for promotion yet'.
SET SERVEROUTPUT ON;
DECLARE
    v_emp         employees%ROWTYPE;
    v_rank_num    NUMBER;
    v_rank_title  VARCHAR2(30);
BEGIN
    SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

    -- asked: searched CASE for the rank number
    v_rank_num := CASE
        WHEN v_emp.job_title = 'Full Professor' THEN 1
        WHEN v_emp.job_title = 'Associate Professor' THEN 2
        WHEN v_emp.job_title = 'Assistant Professor' THEN 3
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 4
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 5
        ELSE 6
    END;

    -- asked: the same CASE logic for the rank title
    v_rank_title := CASE
        WHEN v_emp.job_title = 'Full Professor' THEN 'Senior Academic'
        WHEN v_emp.job_title = 'Associate Professor' THEN 'Mid Academic'
        WHEN v_emp.job_title = 'Assistant Professor' THEN 'Junior Academic'
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 'Technical Staff'
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 'Administrative Staff'
        ELSE 'General Staff'
    END;

    DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: '       || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: '     || v_emp.salary);

    -- asked: promotion rule (rank 2 or better AND salary below 100,000)
    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/
    
--Section E:
-- ============================================
-- TASK E1: Basic LOOP for Tuition Fee Calculator
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Tuition is RWF 150,000 per credit. Using a basic LOOP (LOOP ...
-- EXIT WHEN ... END LOOP), add courses one at a time in course_id order from
-- 101, fetching name and credits. Keep running totals of credits and tuition
-- and exit at 15 credits or more. Print a line per iteration, then after the
-- loop print the final total and the average cost per credit.
SET SERVEROUTPUT ON;

DECLARE
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    v_course_id      COURSES.course_id%TYPE := 101;
    v_course_name    COURSES.course_name%TYPE;
    v_credits        COURSES.credits%TYPE;
    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits
          INTO v_course_name, v_credits
          FROM COURSES
         WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ')' ||
                             ' | Total: ' || v_total_credits || ' credits' ||
                             ' | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final total tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                         TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
END;
/
-- ============================================
-- TASK E2: WHILE Loop for Department Salary Report
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Using a WHILE loop, process every Computer Science employee (use a
-- collection or an explicit cursor). For each one, add to the total salary,
-- count high earners (above 75,000) and low earners (below 65,000), and track
-- the highest-paid employee. Print the report layout after the loop. The
-- totals must agree with the Computer Science row of A1(a).
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT first_name, last_name, salary
          FROM employees
         WHERE department = 'Computer Science'
         ORDER BY employee_id;

    v_first       employees.first_name%TYPE;
    v_last        employees.last_name%TYPE;
    v_salary      employees.salary%TYPE;

    v_count       NUMBER := 0;
    v_total       NUMBER := 0;
    v_high        NUMBER := 0;
    v_low         NUMBER := 0;
    v_max_salary  NUMBER := NULL;
    v_max_name    VARCHAR2(100);
    v_avg         NUMBER := 0;
BEGIN
    OPEN c_emp;
    FETCH c_emp INTO v_first, v_last, v_salary;

    WHILE c_emp%FOUND LOOP
        v_count := v_count + 1;
        v_total := v_total + v_salary;

        IF v_salary > 75000 THEN
            v_high := v_high + 1;
        ELSIF v_salary < 65000 THEN
            v_low := v_low + 1;
        END IF;

        IF v_max_salary IS NULL OR v_salary > v_max_salary THEN
            v_max_salary := v_salary;
            v_max_name   := v_first || ' ' || v_last;
        END IF;

        FETCH c_emp INTO v_first, v_last, v_salary;
    END LOOP;

    CLOSE c_emp;

    IF v_count > 0 THEN
        v_avg := ROUND(v_total / v_count, 2);
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: '   || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999,990'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '    || TO_CHAR(v_avg,   'FM999,999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '   || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '    || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' ||
                         TO_CHAR(v_max_salary, 'FM999,999,999,990'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
-- ============================================
-- TASK E3: FOR Loop for Academic Performance Table
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Using a numeric FOR loop over student IDs 1001 to 1010, fetch each
-- student's name and GPA and count their enrollments. Use one CASE for the
-- performance label (GPA ranges) and a second CASE for the course load
-- (enrollment ranges). Print one formatted row per student, then the number
-- of students printed and the count per performance label.

SET SERVEROUTPUT ON;

DECLARE
    v_name         VARCHAR2(100);
    v_gpa          students.gpa%TYPE;
    v_enrolled     NUMBER;
    v_label        VARCHAR2(20);
    v_load         VARCHAR2(20);

    -- asked: summary counters (students printed and count per performance label)
    v_printed      NUMBER := 0;
    v_summa        NUMBER := 0;
    v_magna        NUMBER := 0;
    v_cum          NUMBER := 0;
    v_satisfactory NUMBER := 0;
    v_probation    NUMBER := 0;
BEGIN
    FOR v_id IN 1001 .. 1010 LOOP                    -- asked: numeric FOR loop, IDs 1001 to 1010
        BEGIN
            -- asked: fetch the student's name and GPA
            SELECT first_name || ' ' || last_name, gpa
              INTO v_name, v_gpa
              FROM students
             WHERE student_id = v_id;

            -- asked: count the student's enrollments
            SELECT COUNT(*)
              INTO v_enrolled
              FROM enrollments
             WHERE student_id = v_id;

            -- asked: first CASE, performance label from GPA
            v_label := CASE
                           WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'    -- 3.9 and above
                           WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'    -- 3.7 to 3.89
                           WHEN v_gpa >= 3.5 THEN 'Cum Laude'          -- 3.5 to 3.69
                           WHEN v_gpa >= 3.0 THEN 'Satisfactory'       -- 3.0 to 3.49
                           ELSE 'Probation'                            -- below 3.0
                       END;

            -- asked: second CASE, course load from number of enrollments
            v_load := CASE
                          WHEN v_enrolled >= 4 THEN 'Full Load'        -- 4 or more
                          WHEN v_enrolled >= 2 THEN 'Normal Load'      -- 2 to 3
                          ELSE 'Under-enrolled'                        -- 0 to 1
                      END;

            -- asked: one formatted row per student (RPAD lines the columns up)
            DBMS_OUTPUT.PUT_LINE('ID:' || v_id ||
                                 ' | ' || RPAD(v_name, 15) ||
                                 ' | GPA:' || TO_CHAR(v_gpa, 'FM0.99') ||
                                 ' | ' || RPAD(v_label, 18) ||
                                 ' | ' || v_load);

            v_printed := v_printed + 1;

            -- asked: count per performance label
            IF    v_label = 'Summa Cum Laude' THEN v_summa := v_summa + 1;
            ELSIF v_label = 'Magna Cum Laude' THEN v_magna := v_magna + 1;
            ELSIF v_label = 'Cum Laude'       THEN v_cum  := v_cum + 1;
            ELSIF v_label = 'Satisfactory'    THEN v_satisfactory := v_satisfactory + 1;
            ELSE v_probation  := v_probation + 1;
            END IF;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;   -- this ID has no student, so skip it and continue
        END;
    END LOOP;

    -- number of students printed and the count per performance label
    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/
--section F:
-- ============================================
-- TASK F1: Employee Profile Report
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- One anonymous block that builds an employee profile report for
-- employee_id 5 (Tom Engineer) in four steps:
--   Step 1 Profile: %ROWTYPE row, years of service, IF/ELSIF/ELSE classification
--   Step 2 Salary Analysis: CASE pay grade 1 to 5, raise rule
--   Step 3 Department Summary: FOR loop over Tom's department
--   Step 4 Report: print the layout with formatted salaries
--
-- Pay grade ranges I designed (RWF), as required by Step 2:
--   Grade 1: below 40,000
--   Grade 2: 40,000 to 59,999
--   Grade 3: 60,000 to 79,999
--   Grade 4: 80,000 to 99,999
--   Grade 5: 100,000 and above

SET SERVEROUTPUT ON;

DECLARE
    c_emp_id          CONSTANT NUMBER := 5;

    v_emp             employees%ROWTYPE;

    -- Step 1
    v_years           NUMBER;
    v_service_status  VARCHAR2(20);

    -- Step 2
    -- Pay grade ranges (RWF):
    --   Grade 1: below 40,000
    --   Grade 2: 40,000 to 59,999
    --   Grade 3: 60,000 to 79,999
    --   Grade 4: 80,000 to 99,999
    --   Grade 5: 100,000 and above
    v_pay_grade       NUMBER;
    v_raise_status    VARCHAR2(30);
    v_proposed        VARCHAR2(30);

    -- Step 3
    v_colleagues      NUMBER := 0;
    v_dept_max        NUMBER;
    v_earn_more       NUMBER := 0;
BEGIN
    ---------------------------------------------------------------
    -- Step 1: Profile
    ---------------------------------------------------------------
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = c_emp_id;

    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    ---------------------------------------------------------------
    -- Step 2: Salary analysis
    ---------------------------------------------------------------
    v_pay_grade := CASE
                       WHEN v_emp.salary < 40000  THEN 1
                       WHEN v_emp.salary < 60000  THEN 2
                       WHEN v_emp.salary < 80000  THEN 3
                       WHEN v_emp.salary < 100000 THEN 4
                       ELSE 5
                   END;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed     := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999,990');
    ELSE
        v_raise_status := 'No raise due';
        v_proposed     := 'N/A';
    END IF;

    ---------------------------------------------------------------
    -- Step 3: Department summary
    ---------------------------------------------------------------
    v_dept_max := v_emp.salary;   -- Tom is part of his department

    FOR r IN (SELECT employee_id, salary
                FROM employees
               WHERE department = v_emp.department) LOOP

        IF r.salary > v_dept_max THEN
            v_dept_max := r.salary;
        END IF;

        IF r.employee_id <> c_emp_id THEN
            v_colleagues := v_colleagues + 1;

            IF r.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;
            END IF;
        END IF;
    END LOOP;

    ---------------------------------------------------------------
    -- Step 4: Report
    ---------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('   AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                         ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: '  || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                         ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,990') ||
                         ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: ' || v_proposed);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/
--Section G:
-- ============================================
-- TASK G1: Plain SQL Version of the E2 Report
-- Student: Ange Monia Ikirezi | ID: 20251SEN323
-- ============================================
-- Writing one plain SQL query (no PL/SQL) that returns the same
-- figures as the E2 report: total employees, total salary bill, average
-- salary, number of high earners, number of low earners, and the name and
-- salary of the highest-paid Computer Science employee. Put this output and
-- the E2 output side by side in the PDF report and comment on which approach
-- you would use in practice, and why.


SELECT COUNT(*) AS total_employees,
SUM(salary) AS total_salary_bill,
ROUND(AVG(salary), 2) AS avg_salary,
COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
MAX(first_name || ' ' || last_name)
KEEP (DENSE_RANK FIRST ORDER BY salary DESC, employee_id) AS highest_paid_name,
MAX(salary) AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';