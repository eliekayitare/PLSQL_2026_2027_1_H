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


