-- =========================================
-- TASK A1(a): SQL Recap - department summary
-- Student: Chrissie | ID: 20251SEN068
-- =========================================
--I used a LEFT JOIN so that departments with no employees still appear. I used a correlated
-- subquery for the courses so the employee rows could not multiply the course count. NVL gives 0
-- instead of NULL for empty departments.
SELECT department_name, location, COUNT(employee_id) AS number_of_employees,                    
NVL(SUM(salary), 0) AS total_salary_bill,NVL(ROUND(AVG(salary),2), 0) AS average_salary,       
(SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) as number_of_courses  
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department                                      
GROUP BY department_name, location                                                             
ORDER BY total_salary_bill DESC;                                                               
-- A1(b)
-- I used GROUP BY with HAVING because the total salary only exists after grouping,
-- and WHERE cannot filter on a total.
SELECT department_name, budget, SUM(salary) AS total_salary_bill,SUM(salary) - budget AS amount_over_budget  
FROM departments d JOIN employees e                                                                           
ON e.department = d.department_name
GROUP BY department_name, budget                                                                              
HAVING SUM(salary) > budget;

-- ====================================
-- TASK B1:Variables and DBMS_OUTPUT
-- Student: Chrissie | ID: 20251SEN068
--=====================================
-- I set the values with := because the task only asks me to declare and print them, so no query
-- is needed. I used an IF to turn the BOOLEAN into text because PUT_LINE cannot print a BOOLEAN.

SET SERVEROUTPUT ON;                                                                        
DECLARE                                                                                     
v_course_name VARCHAR2(100):='Database Management Systems';                                
v_credits NUMBER(1):= 4;                                                                   
v_start_date DATE:= DATE'2024-09-01';                                                       
v_heavy_course BOOLEAN;                                                                      
v_heavy_text VARCHAR2(5);                                                                   

begin                                                                                      
v_heavy_course := (v_credits >= 3);                                                         

IF v_heavy_course THEN                                                                      
v_heavy_text := 'TRUE';
ELSE v_heavy_text := 'FALSE';                                                               
END IF;                                                                                     
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);                                         
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));            
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
end;                                                                                        
/

-- ====================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Chrissie | ID: 20251SEN068
-- ====================================
-- I used %TYPE so each variable takes its data type from the column and I do not have to guess it.
-- I used SELECT INTO with WHERE course_id = 110 to get exactly one row.
SET SERVEROUTPUT ON;                                                                     
DECLARE                                                                                  
v_course_name courses.course_name%TYPE;                                                  
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
BEGIN                                                                                    
SELECT course_name, instructor, credits, max_students                                   
INTO v_course_name, v_instructor, v_credits,v_max_students FROM courses                  
WHERE course_id = 110;
IF v_max_students <= 25 THEN DBMS_OUTPUT.PUT_LINE('Limited seats available!');           
END IF; -- END IF closes the IF statement
DBMS_OUTPUT.PUT_LINE('course: ' || v_course_name);                                       
DBMS_OUTPUT.PUT_LINE('instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('max_students: ' || v_max_students);
end;                                                                                     
/
-- =====================================
-- TASK B3: %ROWTYPE
-- Student: Chrissie  | ID: 20251SEN068
-- =====================================
-- I used %ROWTYPE because I needed many columns of the same row, so one variable holds all of them.
-- I used TRUNC so only complete years are counted.
SET SERVEROUTPUT ON;                                                                   
DECLARE                                                                                
v_emp employees%ROWTYPE;                                                              
v_years NUMBER;                                                                               
BEGIN                                                                               
SELECT * INTO v_emp                                                                    
FROM employees                                                                         
WHERE employee_id = 22;                                                               
v_years:= TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date)/ 12);                         
DBMS_OUTPUT.PUT_LINE('Full name: ' || v_emp.first_name || ' ' || v_emp.last_name);     
DBMS_OUTPUT.PUT_LINE('department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('salary: ' || v_emp.salary);
DBMS_OUTPUT.PUT_LINE('hire year: ' || EXTRACT(YEAR FROM v_emp.hire_date));             
DBMS_OUTPUT.PUT_LINE('years of working: ' || v_years);
END;                                                                                   
/

-- ====================================
--TASK C1: Employee Commission Checker
-- Student: Chrissie | ID: 20251SEN068
-- ====================================
-- I used IF/ELSIF/ELSE because there are four possible messages and only one should print.
-- I used IS NULL because a comparison with NULL is never true. NVL makes a missing commission count as 0.
SET SERVEROUTPUT ON;
declare
v_emp employees%ROWTYPE;                                                               
v_earnings NUMBER;                                                                    
BEGIN
SELECT * INTO v_emp                                                                    
FROM employees
WHERE employee_id = 1;                                                                 
IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000
THEN DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000
THEN DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000                             
THEN DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE DBMS_OUTPUT.PUT_LINE('Standard employee profile');                                 
END IF;
v_earnings:= v_emp.salary+(v_emp.salary*NVL(v_emp.commission_pct, 0));                  
DBMS_OUTPUT.PUT_LINE('total potential earnings: ' || v_earnings);
END;
/

--======================================
-- TASK C2: Course Availability Check
-- Student: Chrissie | ID: 20251SEN068
-- =====================================
-- I used a second SELECT INTO with COUNT(*) because the number of students is in ENROLLMENTS,
-- not in COURSES. I used IF/ELSIF from the lowest limit up so each status has its own range.
SET SERVEROUTPUT ON;
DECLARE
v_course courses%ROWTYPE;                                                                  
v_enrolled NUMBER;                                                                         
v_status VARCHAR2(50);                                                                     
begin
select * into v_course FROM courses where course_id = 103;
SELECT COUNT (*) into v_enrolled FROM enrollments                                          
where course_id = 103;                                                                    
IF v_enrolled < v_course.max_students * 0.5 then                                           
v_status:=('Open, plenty of seats available');
ELSIF v_enrolled between v_course.max_students * 0.5 and v_course.max_students * 0.8 then 
v_status:= 'Filling up, limited seats';
elsif v_enrolled < v_course.max_students then                                              

v_status:= 'Almost full, enroll soon';                                                     
elsif v_enrolled >= v_course.max_students then 
v_status:= 'FULL, enrollment closed';
end if;
dbms_output.put_line('course name: ' || v_course.course_name);
dbms_output.put_line('maximum capacity: ' || v_course.max_students);
dbms_output.put_line('current enrollment: ' || v_enrolled);
dbms_output.put_line('availability status: ' || v_status);
end;
/

-- ====================================
-- TASK C3: Student Age Check
-- Student: Chrissie | ID: 20251SEN068
-- ====================================
-- I used TRUNC(MONTHS_BETWEEN / 12) to get whole years. I used EXTRACT(YEAR ...) for the cohort check
-- because it compares a number, which is safer than comparing a date to text.

SET SERVEROUTPUT ON;
declare
v_student students%ROWTYPE;                                                               
v_age NUMBER;                                                                             
begin
SELECT * INTO v_student FROM students                                                      
WHERE student_id = 1020; 
v_age:=TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);                       
if v_age < 18 then
dbms_output.put_line('Minor student, parental consent required');
elsif v_age between 18 and 25 then
dbms_output.put_line('Traditional student age');
else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;
if EXTRACT(year from v_student.enrollment_date)= 2023 then                                     
dbms_output.put_line('First-year cohort (2023)');
else dbms_output.put_line ('Joined in ' || extract(year from v_student.enrollment_date)); 
end if;
dbms_output.put_line('age in whole years: ' || v_age);                                    
end;
/                                                                                         

-- ====================================
-- TASK D1: Score to Grade Conversion
-- Student: Chrissie | ID: 20251SEN068
-- ====================================
-- I used a searched CASE because each grade depends on a range. I tested NULL first because
-- a comparison with NULL is never true. Going from 90 down means no gaps between ranges.

SET SERVEROUTPUT ON;
Declare
v_score enrollments.score%TYPE;                               
v_stored enrollments.grade%TYPE;                              
v_computed VARCHAR2(20);                                                                           
BEGIN
SELECT score, grade
INTO v_score, v_stored FROM enrollments                       
WHERE enrollment_id = 5;                                      

v_computed := CASE                                            
WHEN v_score IS NULL THEN 'Not yet graded'                           
WHEN v_score >= 90 THEN 'A'                                  
WHEN v_score >= 80 THEN 'B'
WHEN v_score >= 70 THEN 'C'
WHEN v_score >= 60 THEN 'D'
ELSE 'F'                                                      
END;                                                         

IF v_computed = v_stored THEN                                 
DBMS_OUTPUT.PUT_LINE('Grade match: YES');                   
ELSE
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')'); 
END IF;                                                       
END;
/

-- ======================================
-- TASK D2: Department Building Codes
-- Student: Chrissie | ID: 20251SEN068
-- ======================================
-- I used a simple CASE for the building code because I am matching one value (department_name)
-- against exact names. I used a searched CASE for the budget because it depends on ranges.

SET SERVEROUTPUT ON;
DECLARE
v_dept departments%ROWTYPE;                                       
v_building VARCHAR2(50);                                          
BEGIN
SELECT * INTO v_dept                                             
FROM departments
WHERE department_name = 'Computer Science';
v_building := CASE v_dept.department_name                         
WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
ELSE 'BLD-GN | General Wing'                                     
END;                                                              
dbms_output.put_line('Department: ' || v_dept.department_name);
dbms_output.put_line('Building: ' || v_building);                
dbms_output.put_line('Budget status: ' ||
CASE                                                              
WHEN v_dept.budget > 600000 THEN 'Well Funded'
WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END);

END;
/

-- ======================================
-- TASK D3: Job Title Rank
-- Student: Chrissie | ID: 20251SEN068
-- ======================================
-- I used a searched CASE with LIKE because some titles only need to contain a word.
-- I used a CASE statement with END CASE because each rank sets two variables.
SET SERVEROUTPUT ON;
DECLARE
v_emp employees%ROWTYPE;                                             
v_rank NUMBER;                                                      
v_rank_title VARCHAR2(30);                                           
BEGIN
SELECT * INTO v_emp
FROM employees
WHERE employee_id = 14;

CASE                                                                
WHEN v_emp.job_title = 'Full Professor' 
THEN v_rank := 1; v_rank_title:= 'Senior Academic';
WHEN v_emp.job_title = 'Associate Professor'
THEN v_rank := 2; v_rank_title:= 'Mid Academic';
WHEN v_emp.job_title = 'Assistant Professor'
THEN v_rank:= 3; v_rank_title:= 'Junior Academic';
WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'
THEN v_rank:= 4; v_rank_title:= 'Technical Staff';
WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%'
THEN v_rank:= 5; v_rank_title:= 'Administrative Staff';
ELSE v_rank:= 6; v_rank_title:= 'General Staff';                                       
END CASE;                                                            

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);  
DBMS_OUTPUT.PUT_LINE('job title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('rank number: ' || v_rank);
DBMS_OUTPUT.PUT_LINE('rank title: ' || v_rank_title);                         
DBMS_OUTPUT.PUT_LINE('salary: ' || v_emp.salary);

IF v_rank <= 2 AND v_emp.salary < 100000 THEN                         
DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');          
END IF;                                                              
END;                                                                  
/

-- ==============================================
-- TASK E1: Basic loop - Tuition Fee Calculator
-- Student: Chrissie | ID: 20251SEN068
-- ===============================================
-- I used a basic LOOP because the number of courses is not known in advance. EXIT WHEN stops it
-- once the credits reach 15, and I add 1 to the course id each time so it moves to the next course.
SET SERVEROUTPUT ON;
DECLARE
c_fee                   CONSTANT NUMBER := 150000;
v_course_id             courses.course_id%TYPE := 101;                                
v_course_name           courses.course_name%TYPE;
v_credits               courses.credits%TYPE;
v_total_credits         NUMBER := 0;                                                 
v_total_fee             NUMBER := 0;                                                
BEGIN
LOOP                                                                                   
SELECT course_name, credits                                                          
INTO v_course_name, v_credits                                                         
FROM courses
WHERE course_id = v_course_id;
v_total_credits := v_total_credits + v_credits;
v_total_fee := v_total_credits * c_fee;
dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' || v_total_credits || ' credits | RWF ' ||
TO_CHAR(v_total_fee, 'FM999,999,999'));                                                
v_course_id:= v_course_id + 1;                                                         
EXIT WHEN v_total_credits >= 15;                                                       
END LOOP;                                                                              
DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' || TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999.00'));
END;
/

-- ================================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Chrissie  | ID: 20251SEN068
-- ================================================
-- I used a cursor with a WHILE loop because the task asks to loop while rows are found. I fetch
-- once before the loop and again at the end of each pass, otherwise the loop would never end.
SET SERVEROUTPUT ON;
DECLARE                                                                   
CURSOR c_emp IS                                                           
SELECT e.first_name, e.last_name, e.salary FROM employees e
WHERE  e.department = 'Computer Science';
v_emp           c_emp%ROWTYPE;                                            
v_count         NUMBER := 0;                                            
v_total         employees.salary%TYPE := 0;                               
v_high          NUMBER := 0;                                              
v_low           NUMBER := 0;                                              
v_max_salary    employees.salary%TYPE := 0;                              
v_max_name      VARCHAR2(100); 
BEGIN
OPEN c_emp;                                                               
FETCH c_emp INTO v_emp;                                                   
WHILE c_emp%FOUND LOOP                                                    
v_count := v_count +1;                                                    
v_total := v_total + v_emp.salary;
IF v_emp.salary > 75000 THEN v_high := v_high +1;
ELSIF  v_emp.salary < 65000 THEN v_low := v_low + 1; 
END IF;
IF v_emp.salary > v_max_salary THEN
v_max_salary := v_emp.salary;
v_max_name := v_emp.first_name || ' ' || v_emp.last_name;
end if;
FETCH c_emp INTO v_emp;                                                 
END LOOP;                                                               
CLOSE c_emp;                                                            
dbms_output.put_line('===== Computer Science Salary Report =====');      
dbms_output.put_line('Total Employees: ' || v_count);
dbms_output.put_line('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
dbms_output.put_line('Average Salary: RWF ' ||  TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high);
dbms_output.put_line('Low Earners (<65k): ' || v_low);
dbms_output.put_line('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_salary, 'FM999,999,999'));
dbms_output.put_line('==========================================');
end;
/

-- ===============================================
-- TASK E3: FOR LOOP - Academic Performance Table
-- Student: Chrissie  | ID: 20251SEN068
-- ================================================
-- I used a numeric FOR loop because the student IDs are a fixed range, 1001 to 1010. I put an
-- inner block with NO_DATA_FOUND so one missing student does not stop the whole loop.

SET SERVEROUTPUT ON
DECLARE                                                      
v_student students%ROWTYPE;                                  
v_enrolls NUMBER;                                             
v_performance VARCHAR2(20);                                  
v_load VARCHAR2(20);                                          
v_printed NUMBER := 0;                                        
v_summa NUMBER:= 0; v_magna NUMBER := 0;
v_satis NUMBER :=0; v_prob NUMBER := 0; v_cum NUMBER := 0;
BEGIN
FOR v_id IN 1001..1010 LOOP                                  
begin
SELECT * INTO v_student                                      
FROM students                                                
WHERE student_id = v_id;

SELECT COUNT (*) INTO v_enrolls                             
FROM enrollments
WHERE student_id = v_id;

v_performance := CASE                                        
WHEN v_student.gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_student.gpa >=3.7 THEN 'Magna Cum Laude'
WHEN v_student.gpa >=3.5 THEN 'Cum Laude'
WHEN v_student.gpa >=3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;

v_load := CASE                                              
WHEN v_enrolls <= 1 THEN 'Under-enrolled'
WHEN v_enrolls <= 3 THEN 'Normal Load'
ELSE 'Full Load'
END;

CASE v_performance                                          
WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
WHEN 'Cum Laude' THEN v_cum := v_cum + 1;
WHEN 'Satisfactory' THEN v_satis := v_satis + 1;
ELSE v_prob := v_prob + 1;
END CASE;

v_printed := v_printed + 1;
dbms_output.put_line('ID:' || v_id || ' | ' ||
v_student.first_name || ' ' || v_student.last_name || 
' | GPA:' || TO_CHAR(v_student.gpa, 'FM0.0') ||            
' | ' || v_performance || ' | ' || v_load);
EXCEPTION WHEN NO_DATA_FOUND THEN NULL;                   
END;
END LOOP;

dbms_output.put_line('Students printed: ' || v_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_magna);
dbms_output.put_line('Cum Laude: ' || v_cum);
dbms_output.put_line('Satisfactory: ' || v_satis);
dbms_output.put_line('Probation: ' || v_prob);
END;
/
-- ======================================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Chrissie | ID: 20251SEN068
-- =======================================================
-- I used %ROWTYPE for the profile, a CASE for the pay grade because it depends on salary ranges,
-- and a FOR loop for the department because I needed to look at every colleague. Tom's own salary is
-- added to the highest-salary check after the loop, since the loop skips him.

SET SERVEROUTPUT ON;
DECLARE
v_emp  employees%ROWTYPE;
v_years  NUMBER;
v_status VARCHAR2(20);
v_grade NUMBER(1);
v_raise VARCHAR2(30);
v_proposed employees.salary%TYPE;
v_colleagues NUMBER := 0;
v_max_sal employees.salary%TYPE := 0;
v_more NUMBER := 0;
BEGIN
-- STEP 1: Profile
SELECT * INTO v_emp
FROM employees
WHERE employee_id = 5;
v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

IF v_years <2 THEN
v_status := 'Probationary';
ELSIF v_years <= 5 THEN
v_status := 'Confirmed';
ELSE
v_status := 'Senior Staff';
END IF;

-- STEP 2: Salary analysis
-- Pay grade ranges (RWF): 1 = below 50000 | 2 = 50000-64999
-- 3 = 65000-79999 | 4 = 80000-94999 | 5 = 95000 and above
v_grade := CASE
WHEN v_emp.salary < 50000 THEN 1
WHEN v_emp.salary < 65000 THEN 2
WHEN v_emp.salary < 80000 THEN 3
WHEN v_emp.salary < 95000 THEN 4
ELSE 5
END;
-- Raise only if service is over 3 years AND salary is below 85000
IF v_years > 3 AND v_emp.salary < 85000 THEN
v_raise := 'Raise recommended';
v_proposed := v_emp.salary * 1.10;
ELSE
v_raise := 'No raise due';
v_proposed:= v_emp.salary;
END IF;
-- STEP 3: Department summary
-- FOR loop reads every colleague in Tom's department, except Tom
FOR r IN (SELECT salary FROM employees
WHERE department = v_emp.department
AND employee_id <> v_emp.employee_id) LOOP
v_colleagues := v_colleagues + 1;
IF r.salary > v_max_sal THEN
v_max_sal := r.salary;
end if;
if r.salary> v_emp.salary THEN
v_more := v_more + 1;
END IF;
END LOOP;
-- The department's highest salary should include Tom too
IF v_emp.salary > v_max_sal THEN
v_max_sal := v_emp.salary;
END IF;
--STEP 4: Report (to_char adds thousands separators)
dbms_output.put_line('======================================');
dbms_output.put_line( 'EMPLOYEE PROFILE REPORT');
dbms_output.put_line('AUCA Staff Records System');
dbms_output.put_line('======================================');
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || 
' (ID: ' || v_emp.employee_id || ')');
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Hire Date: ' || to_char(v_emp.hire_date, 'DD-MON-YY') || 
' | Years of Service: ' || to_char(v_years, 'FM9990.0'));
dbms_output.put_line('Service Status: ' || v_status);
dbms_output.put_line('---------------------------------------');
dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') || 
' | Pay Grade: ' || v_grade);
dbms_output.put_line('Raise Status: ' || v_raise);
dbms_output.put_line('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
dbms_output.put_line('---------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_more);
dbms_output.put_line('========================================');
END;
/

-- ===========================================
-- TASK G1: One SQL query for the E2 figures
-- Student: Chrissie | id: 20251SEN068
-- ===========================================
-- I used one query with COUNT(CASE ...) to count high and low earners, and KEEP (DENSE_RANK FIRST)
-- to get the name of the top earner without a subquery. It gives the E2 figures without a loop.
SELECT COUNT(*) AS total_employees,
SUM(salary) AS total_salary_bill, ROUND(AVG(salary), 2) AS average_salary,
COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
MAX(first_name || ' ' || last_name)
KEEP(DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
MAX(salary) AS highest_salary FROM employees
WHERE department = 'Computer Science';

