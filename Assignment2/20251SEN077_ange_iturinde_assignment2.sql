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
-- ==================================================================================
-- TASK E1:Basic Loop(tuition calculator)
--student: ITURINDE Ange | ID:20251SEN077
-- =====================================================================================
--I used a basic loop because i don't know how many courses i will need.EXIT WHEN stops it once credits reach 15. I add 1 to the course id 
--at the end of each round to move to the next course. The feeis a CONSTANT so the number is written in only one place.
--Note:this works because course ids 101-115 have no gaps.
DECLARE
c_fee CONSTANT NUMBER := 150000;
v_id courses.course_id%TYPE := 101;
v_name courses.course_name%TYPE;
v_credits courses.credits%TYPE;
v_tot_cred NUMBER := 0;
v_tot_fee NUMBER := 0;
BEGIN
Loop 
SELECT course_name, credits INTO v_name, v_credits
FROM courses WHERE course_id = v_id;

v_tot_cred := v_tot_cred + v_credits;
v_tot_fee := v_tot_cred * c_fee;

DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
v_tot_cred || ' credits | RWF ' || TO_CHAR(v_tot_fee, 'FM999,999,999'));

EXIT WHEN v_tot_cred >=15;
v_id := v_id + 1;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Final total: ' || v_tot_cred || ' credits | RWF ' ||
TO_CHAR(v_tot_fee, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
TO_CHAR(v_tot_fee / v_tot_cred, 'FM999,999,999'));
END;
/
-- ======================================================================================
--TASK E2:WHILE loop(department salary report)
--student: ITURINDE Ange | ID:20251SEN077
-- =====================================================================================
--I used an explicit cursor to get the CS employees. I FETCH once before the loop, then WHILE c_cs%FOUND keeps going while a
--row was found, and I FETCH again as the last line inside the loop. Inside, I update the totals and the highest salary. I calculate
-- the average after the loop. My totals must match A1(a) and G1.
DECLARE
CURSOR c_cs IS 
SELECT first_name || ' ' || last_name AS emp_name, salary
FROM employees WHERE department = 'Computer Science';

v_name  VARCHAR2(100);
v_salary employees.salary%TYPE;
v_count NUMBER := 0;
v_total NUMBER := 0;
v_high NUMBER := 0;
v_low NUMBER := 0;
v_top_name VARCHAR2(100);
v_top_sal NUMBER := 0;
BEGIN 
OPEN c_cs;
FETCH c_cs INTO v_name, v_salary;
WHILE c_cs%FOUND LOOP
v_count := v_count + 1;
v_total := v_total + v_salary;
IF v_salary > 75000 THEN v_high := v_high + 1; END IF;
IF v_salary < 65000 THEN v_low := v_low + 1; END IF;
IF v_salary > v_top_sal THEN 
v_top_sal := v_salary;
v_top_name := v_name;
END IF;
FETCH c_cs INTO v_name, v_salary;
END LOOP;
CLOSE c_cs;

DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total / v_count, 'FM999,999,990.00'));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('===========================================================');
END;
/
-- ===================================================================================
--TASK E3:Numeric FOR loop (academic performance table)
--student: ITURINDE Ange | ID:20251SEN077
-- ======================================================================================
--I knew the range (1001 to 1010), so a numeric FOR loop was the best choice because it counts for me. COUNT(*)
--gives the number of enrollments per student. Two CASES create the labels(i start from the highest GPA down). An IF/ELSIF 
--adds 1 to the right counter so i can print the summary at the end.
DECLARE
v_first students.first_name%TYPE;
v_last  students.last_name%TYPE;
v_gpa   students.gpa%TYPE;
v_enr   NUMBER;
v_perf  VARCHAR2(20);
v_load VARCHAR2(20);
v_printed NUMBER := 0;
n_summa  NUMBER := 0; n_magna NUMBER :=0; n_cum NUMBER := 0;
n_sat NUMBER := 0; n_prob NUMBER := 0;
BEGIN
FOR i IN 1001 .. 1010 LOOP
SELECT first_name, last_name, gpa INTO v_first, v_last, v_gpa
FROM students WHERE student_id = i;

SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

v_perf := CASE WHEN v_gpa >=3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation' END;
v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
WHEN v_enr <= 3 THEN 'Normal Load'
ELSE 'Full Load' END;

IF v_perf = 'Summa Cum Laude' THEN n_summa := n_summa + 1;
ELSIF v_perf = 'Magna Cum Laude' THEN n_magna := n_magna + 1;
ELSIF v_perf = 'Cum Laude' THEN n_cum := n_cum + 1;
ELSIF v_perf = 'Satisfactory' THEN  n_sat := n_sat + 1;
ELSE n_prob := n_prob + 1;
END IF;
v_printed := v_printed + 1;
DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last || ' | GPA:' || v_gpa ||
' | ' || v_perf || ' | ' || v_load);
END LOOP;

DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || n_cum);
DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || n_sat);
DBMS_OUTPUT.PUT_LINE('Probation: ' || n_prob);
END;
/
-- ====================================================================================
--TASK F1: Employee profile report
--student: ITURINDE Ange | ID:20251SEN077
-- ======================================================================================
--Step 1: %ROWTYPE for Tom's row; years of service from MONTHS_BETWEEN / 12 (not truncated, so i can show one decimal); IF / ELSIF/ ELSE for the 
--service status.
--step 2: a CASE for the pay grade and an IF with AND for the the raise rule (more than 3 years AND salary under 85000 -> + 10%).
--step 3: a FOR loop over his department  to count colleagues(not Tom),find the highest salary and count who earns more.
-- step 4: print the report, using TO_CHAR for thousands separators. My pay grade ranges (chosen by me):
--under 50000 = 1 | 50000-64,999= 2 | 65000-79,999 = 3 | 80000-94,999 = 4 | 95000 and above = 5
DECLARE
v_emp employees%ROWTYPE;
v_years NUMBER;
v_status VARCHAR2(20);
v_grade NUMBER;
v_raise VARCHAR2(20);
v_proposed VARCHAR2(20);
v_colleagues NUMBER := 0;
v_max_sal NUMBER := 0;
v_earn_more NUMBER := 0;
BEGIN 
--step 1: profile
SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

IF v_years < 2 THEN v_status := 'Probationary';
ELSIF v_years <= 5 THEN v_status := 'Confirmed';
ELSE v_status := 'Senior Staff';
END IF;
--step 2: salary analysis
v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
WHEN v_emp.salary < 65000 THEN 2
WHEN v_emp.salary < 80000 THEN 3
WHEN v_emp.salary < 95000 THEN 4
ELSE 5 END;

IF v_years > 3 AND v_emp.salary < 85000 THEN v_raise := 'Raise recommended';
v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999,999');
ELSE v_raise := 'No raise due';
v_proposed := 'N/A';
END IF;
-- step 3: department summary
FOR r IN (SELECT employee_id, salary FROM employees
WHERE department = v_emp.department) LOOP 
IF r.salary > v_max_sal THEN v_max_sal := r.salary; END IF;
IF r.employee_id <> v_emp.employee_id THEN v_colleagues := v_colleagues + 1;
IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
END IF;
END LOOP;
--Step 4:Report
DBMS_OUTPUT.PUT_LINE('============================================================');
DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('=============================================================');
DBMS_OUTPUT.PUT_LINE(' Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
DBMS_OUTPUT.PUT_LINE('Service Status: ' ||v_status);
DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') || ' | 
Pay Grade: ' || v_grade);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept.Colleagues: ' || v_colleagues);
DBMS_OUTPUT.PUT_LINE('Dept.Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
DBMS_OUTPUT.PUT_LINE('==========================================================');
END;
/

-- ====================================================
--TASK G1:Same figures as E2 
--student : ITURINDE Ange | ID:20251SEN077
-- =====================================================
--COUNT , SUM  and AVG give the totals in one pass.
--COUNT(CASE WHEN ... THEN 1 END ) counts only the rows that match a condition, which gives me the high and low earners.
-- to get the name of the highest-paid person I used KEEP (DENSE_RANK LAST ORDER BY salary),
--which picks the name from the row with the top salary.
SELECT COUNT(*) AS total_employees,
SUM(salary) AS total_salary_bill,
ROUND(AVG(salary),2) AS average_salary,
COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
MAX(first_name || ' ' || last_name) KEEP(DENSE_RANK LAST ORDER BY salary) AS highest_paid_name,
MAX(salary) AS highest_paid_salary
FROM employees
WHERE department = 'Computer Science';


