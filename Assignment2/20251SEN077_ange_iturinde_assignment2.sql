SET SERVEROUTPUT ON
-- =============================================================================
-- TASK A1(a): Department overview 
--student: ITURINDE | ID :20251SEN077
-- ===============================================================================
--what the task asks: show every department with its location, number of employees, total salary, average salary and number of of courses.
--empty departments must show 0, sorted by total salary(highest first).
--My approach:I used a LEFT JOIN so departments with no employees still appear, and NVL to change NULL into 0. For courses i used asubqery instead of 
-- a second join, because joining both tables would repeat rows and give wrong counts.
SELECT d.department_name, d.location, COUNT(e.employee_id) AS num_employees, NVL(SUM(e.salary),0) AS total_salary_bill,
NVL(ROUND(AVG(e.salary),2),0) AS avg_salary,
(SELECT COUNT(*) FROM courses c
WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- =============================================================================
--Task A1(b) what the task asks: list only the departments where the total salary is more than the budget, and show how much over they are.
-- STUDENT: ITURINDE Ange | ID:20251SEN077
-- =============================================================================
--My approach: I grouped by department and used HAVING to filter on the total. I used HAVING (not WHERE) becausewhere cannot check a SUM.
SELECT d.department_name, d.budget, SUM(e.salary) AS total_salary_bill, SUM(e.salary) - d.budget AS amount_over_budget.
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- =========================================================================== 
 --TASK B1: Variables and DBMS_OUTPUT
 --STUDENT: ITURINDE | ID:20251SEN077
 -- =============================================================================
--What the task asks: make 4 variables with(course name, credits, a date and a Boolean) print them nicely.
--approach used:I declared each variable with the type the task gave me. DBMS_OUTPUT cannot print a BOOLEAN, so i used a CASE to turn into the 
--words TRUE or FALSE. TO_CHAR formats the date like 01-SEP-24
DECLARE 
v_course Varchar2(100);
v_credits number(1) :=4;
v_start DATE := DATE '2024-09-01';
v_heavy BOOLEAN;
BEGIN
SELECT course_name INTO v_course FROM courses WHERE course_id = 101;
v_heavy := (v_credits >= 3);
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || 
CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================================================
--TASK B2:SELECT INTO WITH %TYPE
--STUDENT:ITURINDE Ange | ID:20251SEN077
-- ============================================================================
--MY approach:I used %TYPE so each variable automatically has the same datatype as its column. SELECT INTO puts the row into the variables, and 
--a simple IF prints the extra message.
DECLARE
v_name courses.course_name%TYPE;
v_instr courses.instructor%TYPE;
v_cred courses.credits%TYPE;
v_max courses.max_students%TYPE;
BEGIN
SELECT course_name, instructor, credits, max_students
INTO v_name, v_instr, v_cred, v_max
FROM courses 
WHERE course_id =110;

DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_cred);
DBMS_OUTPUT.PUT_LINE('Max students: ' || v_max);
IF v_max <= 25 THEN DBMS_OUTPUT.PUT_LINE('Limited seats available!');
END IF;
END;
/
-- ===========================================================================
--TASK B3:%ROWTYPE
--STUDENT:ITURINDE Ange | ID:20251SEN077
-- ============================================================================
--I used %ROWTYPE so one variable holds the whole row and I can read each column with v_emp.column_name.For years worked I
--Divided MONTHS_BETWEEN by 12 and used TRUNC to keep only complete years. 
DECLARE
v_emp employees%ROWTYPE;
v_years NUMBER;
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id =22;
v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date)/ 12);
DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Hire year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
DBMS_OUTPUT.PUT_LINE('Complete years worked: ' || v_years);
END;
/
-- ===========================================================================
--TASK C1: IF/ ELSIF/ ELSE(Commission checker)
--student:ITURINDE Ange |ID:20251SEN077
-- ============================================================================
--One IF/ ELSEIF/ ELSE chain, so only the first true condition runs and ELSE is the default message. I used is NULL
--and is NOT NULL because "= NULL" does not work. NVL changes a NULL commission to 0, otherwise the earnings would also become NULL.
DECLARE
v_emp employees%ROWTYPE;
v_total NUMBER;
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id = 1;
IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN 
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 90000 THEN 
DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE
DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;
v_total := v_emp.salary +(v_emp.salary * NVL(v_emp.commission_pct,0));
DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_total, 'FM999,999,990.00'));
END;
/
-- ===============================================================================
--TASK C2: Course availability(IF/ ELSIF)
--STUDENT: ITURINDE Ange | ID:20251SEN077
-- ================================================================================
-- I counted enrollemnts with COUNT(*) instead of typing a number. In the IF chain I check FULL first and then go downwards, so
--the ranges never overlap and each number matches only one status.
DECLARE
v_name courses.course_name%TYPE;
v_max  courses.max_students%TYPE;
v_enrolled NUMBER;
v_status  VARCHAR2(60);
BEGIN
SELECT course_name, max_students INTO v_name, v_max
FROM courses WHERE course_id =103;
SELECT COUNT(*)INTO v_enrolled
FROM enrollments WHERE course_id = 103;
IF v_enrolled >= v_max THEN v_status := 'Full, enrollment closed';
ELSIF v_enrolled > v_max * 0.8 THEN 
v_status := 'Almost full, enroll soon';
ELSIF v_enrolled >= v_max * 0.5 THEN 
v_status :='Filling up, limited seats';
ELSE
v_status := 'Open, plenty of seats available';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max);
DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/
-- ==============================================================================
--TASK C3: Student age check
--student: ITURINDE Ange | ID:20251SEN077
-- =============================================================================
--I calculated the age in whole years with TRUNC and MONTHS_BETWEEN. The age group uses IF/ ELSIF/ ELSE. The joining year is
--in a separate IF because both messages must print; if I used ELSIF only one of them would show.
DECLARE
v_first students.first_name%TYPE;
v_last students.last_name%TYPE;
v_dob students.date_of_birth%TYPE;
v_enr students.enrollment_date%TYPE;
v_age NUMBER;
BEGIN
SELECT first_name, last_name, date_of_birth, enrollment_date
INTO v_first, v_last, v_dob, v_enr
FROM students WHERE student_id = 1020;
v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob)/ 12);
DBMS_OUTPUT.PUT_LINE('Student: ' || v_first || ' ' || v_last || ' | Age: ' || v_age);
IF v_age < 18 THEN 
DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
ELSIF v_age <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Traditional student age');
ELSE
DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
END IF;
IF EXTRACT(YEAR FROM v_enr)= 2023 THEN 
DBMS_OUTPUT.PUT_LINE('First-year cohort(2023)');
ELSE
DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enr));
END IF;
END;
/
-- ===================================================================================
--TASK D1: Searched CASE
--student:ITURINDE Ange | ID:20251SEN077
-- ===============================================================================
-- Iused asearched CASE because every grade is a range of scores. CASE checks from top to bottom, so i put
--the NULL check first; a NULL score fails every comparison and would wrongly end up as 'F'.
--Then an IF compares computed grade with the stored one.
DECLARE
v_score enrollments.score%TYPE;
v_stored enrollments.grade%TYPE;
v_computed VARCHAR2(20);
BEGIN
SELECT score, grade INTO v_score, v_stored
FROM enrollments WHERE enrollment_id = 5;
CASE
WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
WHEN  v_score >= 90 THEN v_computed := 'A';
WHEN v_score >= 80 THEN v_computed := 'B';
WHEN v_score >= 70 THEN v_computed := 'C';
WHEN v_score >= 60 THEN v_computed := 'D';
ELSE  v_computed := 'F';
END CASE;
DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL') || ' | Computed: ' || v_computed);
IF v_computed = v_stored THEN DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE 
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
END IF;
END;
/
-- ==================================================================================
--TASK D2: Simple CASE + CASE Expression
--student:ITURINDE Ange | ID:20251SEN077
-- ======================================================================================
--A simple CASE compares one value(department_name) with fixed names, which fits the building codes. For the budget status I
--put a CASE expression right inside PUT_LINE, so i did not need an extra variable.
DECLARE
v_dept departments%ROWTYPE;
v_building VARCHAR2(40);
BEGIN
SELECT * INTO v_dept FROM departments
WHERE department_name = 'Computer Science';

CASE v_dept.department_name
WHEN 'Computer Science' THEN v_building := 'BLD-CS | ICT Wing';
WHEN 'Mathematics' THEN v_building := 'BLD-MT | Science Wing';
WHEN 'Business' THEN v_building := 'BLD-BS | Commerce Wing';
WHEN 'Engineering' THEN v_building := 'BLD-EN | Technical Wing';
WHEN 'Psychology' THEN v_building := 'BLD-PS | Humanities Wing';
ELSE                   v_building := 'BLD-GN | General Wing';
END CASE;

DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
DBMS_OUTPUT.PUT_LINE('Budget status: ' || 
CASE WHEN v_dept.budget > 600000 THEN 'Well Funded'
WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded' END);
END;
/
-- =========================================================================================
-- TASK D3: Job title rank
--student: ITURINDE Ange | ID: 20251SEN077
-- =========================================================================================
--Some ranks need an exact title and others only a keyword, so I used a searched CASE with = and LIKE (a simple  CASE cannot do LIKE).
--I test the exact professor titles first, then the keywords. At the end an IF with AND checks rank and salary together.
DECLARE
v_emp  employees%ROWTYPE;
v_rank NUMBER;
v_rank_title VARCHAR2(30);
BEGIN 
SELECT * INTO v_emp FROM employees WHERE employee_id = 14;
CASE 
WHEN v_emp.job_title = ' Full Professor' THEN v_rank := 1; v_rank_title := 'Senior Academic';
WHEN v_emp.job_title = 'Associate Professor' THEN 
v_rank := 2; v_rank_title := 'Mid Academic';
WHEN v_emp.job_title = 'Assistant Professor' THEN
v_rank := 3; v_rank_title := ' Junior Academic';
WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 
v_rank := 4; v_rank_title := 'Technical Staff';
WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 
v_rank := 5; v_rank_title := 'Administrative Staff';
ELSE 
v_rank := 6; v_rank_title := 'General Staff';
END CASE;

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));

IF v_rank <= 2 AND v_emp.salary < 100000 THEN 
DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE
DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
END IF;
END;
/


