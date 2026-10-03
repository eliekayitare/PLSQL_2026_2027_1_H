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

