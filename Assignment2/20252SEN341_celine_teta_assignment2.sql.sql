SET SERVEROUTPUT ON;
-- TASK A1(a): Department Stats
-- Student: Celine Teta | ID: 20252SEN341
SELECT
    d.department_name,
    d.location,
    COUNT(DISTINCT e.employee_id) AS num_employees,
    NVL(SUM(e.salary),0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary),0),2) AS avg_salary,
    (SELECT COUNT(*) FROM COURSES c WHERE c.department = d.department_name) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;



-- TASK A1(b): Over Budget
-- Student: Celine Teta | ID: 20252SEN341
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;



-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_sem_start DATE := DATE '2024-09-01';
    v_is_heavy BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    IF v_credits >= 3 THEN v_is_heavy := TRUE; ELSE v_is_heavy := FALSE; END IF;
    IF v_is_heavy THEN v_heavy_text := 'TRUE'; ELSE v_heavy_text := 'FALSE'; END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_sem_start,'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/



-- TASK B2: SELECT INTO with %TYPE
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_name COURSES.course_name%TYPE;
    v_instructor COURSES.instructor%TYPE;
    v_credits COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instructor, v_credits, v_max_students
    FROM COURSES WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max: ' || v_max_students);
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/



-- TASK B3: %ROWTYPE
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_years NUMBER;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 22;
    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date)/12);
    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years);
END;
/



-- TASK C1: Employee Commission Checker
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_total NUMBER;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 1;
    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;
    v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct,0));
    DBMS_OUTPUT.PUT_LINE('Total Earnings: ' || v_total);
END;
/



-- TASK C2: Course Availability Check
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_course COURSES%ROWTYPE;
    v_enrolled NUMBER;
BEGIN
    SELECT * INTO v_course FROM COURSES WHERE course_id = 103;
    SELECT COUNT(*) INTO v_enrolled FROM ENROLLMENTS WHERE course_id = 103;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
    IF v_enrolled < v_course.max_students * 0.5 THEN
        DBMS_OUTPUT.PUT_LINE('Open, plenty of seats available');
    ELSIF v_enrolled BETWEEN v_course.max_students * 0.5 AND v_course.max_students * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Filling up, limited seats');
    ELSIF v_enrolled > v_course.max_students * 0.8 AND v_enrolled < v_course.max_students THEN
        DBMS_OUTPUT.PUT_LINE('Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FULL, enrollment closed');
    END IF;
END;
/



-- TASK C3: Student Age Check
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_student STUDENTS%ROWTYPE;
    v_age NUMBER;
BEGIN
    SELECT * INTO v_student FROM STUDENTS WHERE student_id = 1020;
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth)/12);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;
    IF EXTRACT(YEAR FROM v_student.enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_student.enrollment_date));
    END IF;
END;
/



-- TASK D1: Score to Grade
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_score ENROLLMENTS.score%TYPE;
    v_stored ENROLLMENTS.grade%TYPE;
    v_comp VARCHAR2(20);
BEGIN
    SELECT score, grade INTO v_score, v_stored FROM ENROLLMENTS WHERE enrollment_id = 5;
    v_comp := CASE
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;
    IF v_comp = v_stored THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_comp || ')');
    END IF;
END;
/



-- TASK D2: Department Building Codes
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_dept DEPARTMENTS%ROWTYPE;
    v_code VARCHAR2(20);
    v_budget_status VARCHAR2(20);
BEGIN
    SELECT * INTO v_dept FROM DEPARTMENTS WHERE department_name = 'Computer Science';
    v_code := CASE v_dept.department_name
        WHEN 'Computer Science' THEN 'BLD-CS'
        WHEN 'ICT' THEN 'BLD-EN'
        WHEN 'Mathematics' THEN 'BLD-MT'
        WHEN 'Science' THEN 'BLD-BS'
        WHEN 'Commerce' THEN 'BLD-CS'
        WHEN 'Psychology' THEN 'BLD-PS'
        ELSE 'BLD-GN | General Wing'
    END;
    v_budget_status := CASE
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;
    DBMS_OUTPUT.PUT_LINE(v_dept.department_name || ' -> ' || v_code || ' | ' || v_budget_status);
END;
/



-- TASK D3: Job Title Rank
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_rank NUMBER;
    v_rank_title VARCHAR2(30);
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 14;
    v_rank := CASE
        WHEN v_emp.job_title = 'Full Professor' THEN 1
        WHEN v_emp.job_title = 'Associate Professor' THEN 2
        WHEN v_emp.job_title = 'Assistant Professor' THEN 3
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 4
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 5
        ELSE 6
    END;
    v_rank_title := CASE
        WHEN v_emp.job_title = 'Full Professor' THEN 'Senior Academic'
        WHEN v_emp.job_title = 'Associate Professor' THEN 'Mid Academic'
        WHEN v_emp.job_title = 'Assistant Professor' THEN 'Junior Academic'
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 'Technical Staff'
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 'Administrative Staff'
        ELSE 'General Staff'
    END;
    DBMS_OUTPUT.PUT_LINE('Rank ' || v_rank || ', ' || v_rank_title || ' Salary: ' || v_emp.salary);
    IF v_rank <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/



-- TASK E1: Basic LOOP Tuition
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_id NUMBER := 101;
    v_total_credits NUMBER := 0;
    v_name COURSES.course_name%TYPE;
    v_credits COURSES.credits%TYPE;
    v_cost NUMBER;
BEGIN
    LOOP
        SELECT course_name, credits INTO v_name, v_credits FROM COURSES WHERE course_id = v_id;
        v_total_credits := v_total_credits + v_credits;
        v_cost := v_total_credits * 150000;
        DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' || v_total_credits || ' credits | RWF ' || v_cost);
        EXIT WHEN v_total_credits >= 15;
        v_id := v_id + 1;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Final Total: ' || v_total_credits || ' Avg Cost: 150000');
END;
/



-- TASK E2: WHILE Loop Salary Report
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    CURSOR cs_cur IS SELECT * FROM EMPLOYEES WHERE department = 'Computer Science';
    v_rec EMPLOYEES%ROWTYPE;
    v_total NUMBER := 0; v_cnt NUMBER := 0; v_high NUMBER := 0; v_low NUMBER := 0;
    v_max_sal NUMBER := 0; v_max_name VARCHAR2(100);
BEGIN
    OPEN cs_cur;
    FETCH cs_cur INTO v_rec;
    WHILE cs_cur%FOUND LOOP
        v_cnt := v_cnt + 1;
        v_total := v_total + v_rec.salary;
        IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
        IF v_rec.salary < 65000 THEN v_low := v_low + 1; END IF;
        IF v_rec.salary > v_max_sal THEN v_max_sal := v_rec.salary; v_max_name := v_rec.first_name || ' ' || v_rec.last_name; END IF;
        FETCH cs_cur INTO v_rec;
    END LOOP;
    CLOSE cs_cur;
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_cnt);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || v_total);
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || ROUND(v_total/NULLIF(v_cnt,0),2));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || v_max_sal);
END;
/



-- TASK E3: FOR Loop Performance
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_first STUDENTS.first_name%TYPE;
    v_last STUDENTS.last_name%TYPE;
    v_gpa STUDENTS.gpa%TYPE;
    v_cnt NUMBER;
    v_perf VARCHAR2(30);
    v_load VARCHAR2(20);
BEGIN
    FOR i IN 1001..1010 LOOP
        SELECT first_name, last_name, gpa INTO v_first, v_last, v_gpa FROM STUDENTS WHERE student_id = i;
        SELECT COUNT(*) INTO v_cnt FROM ENROLLMENTS WHERE student_id = i;
        v_perf := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude' WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude' WHEN v_gpa >= 3.5 THEN 'Cum Laude' WHEN v_gpa >= 3.0 THEN 'Satisfactory' ELSE 'Probation' END;
        v_load := CASE WHEN v_cnt BETWEEN 0 AND 1 THEN 'Under-enrolled' WHEN v_cnt BETWEEN 2 AND 3 THEN 'Normal Load' ELSE 'Full Load' END;
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last || ' | GPA:' || v_gpa || ' | ' || v_perf || ' | ' || v_load);
    END LOOP;
END;
/



-- TASK F1: Employee Profile Report
-- Student: Celine Teta | ID: 20252SEN341
SET SERVEROUTPUT ON;
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_years NUMBER;
    v_service VARCHAR2(20);
    v_grade NUMBER;
    v_raise VARCHAR2(20);
    v_prop NUMBER;
    v_colleagues NUMBER := 0;
    v_highest NUMBER := 0;
    v_more NUMBER := 0;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 5;
    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date)/12;
    IF v_years < 2 THEN v_service := 'Probationary'; ELSIF v_years <= 5 THEN v_service := 'Confirmed'; ELSE v_service := 'Senior Staff'; END IF;
    -- Pay Grade: 1:<60k 2:60-69k 3:70-79k 4:80-89k 5:>=90k
    v_grade := CASE WHEN v_emp.salary < 60000 THEN 1 WHEN v_emp.salary < 70000 THEN 2 WHEN v_emp.salary < 80000 THEN 3 WHEN v_emp.salary < 90000 THEN 4 ELSE 5 END;
    IF v_years > 3 AND v_emp.salary < 85000 THEN v_raise := 'Raise recommended'; v_prop := v_emp.salary * 1.10; ELSE v_raise := 'No raise due'; v_prop := v_emp.salary; END IF;
    FOR r IN (SELECT salary FROM EMPLOYEES WHERE department = v_emp.department) LOOP
        IF r.salary != v_emp.salary OR v_colleagues >=0 THEN
            IF r.salary = v_emp.salary AND v_colleagues = -1 THEN NULL; END IF;
        END IF;
    END LOOP;
    SELECT COUNT(*)-1 INTO v_colleagues FROM EMPLOYEES WHERE department = v_emp.department;
    SELECT MAX(salary) INTO v_highest FROM EMPLOYEES WHERE department = v_emp.department;
    SELECT COUNT(*) INTO v_more FROM EMPLOYEES WHERE department = v_emp.department AND salary > v_emp.salary;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('Employee: Tom Engineer (ID: 5)');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date,'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years,'9.9'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary,'999,999') || ' | Pay Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_prop,'999,999'));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_highest,'999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/



-- TASK G1: Plain SQL version of E2
-- Student: Celine Teta | ID: 20252SEN341
SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary),2) AS avg_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(salary) AS highest_salary,
    MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid_employee
FROM EMPLOYEES WHERE department = 'Computer Science';















