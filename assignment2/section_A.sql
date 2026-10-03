-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION A: SQL RECAP
-- Run one query at a time; comments are kept between blocks, not inside code.

-- ===========================================
-- TASK A1(A) DEPARTMENT SUMMARY
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: For every department show its name, location, employee count, salary total, average salary (2
--          decimals), and course count. Keep departments with no employees/courses; use LEFT JOIN for
--          employees and a correlated course-count subquery; sort by total salary descending.
-- Expected output: Screenshot figures: Computer Science 16 / RWF 1,147,000 / 71,687.50 / 10 courses; Business 9 /
--          517,000 / 57,444.44 / 1; Engineering 6 / 438,900 / 73,150 / 0; Psychology 5 / 335,000 / 67,000 /
--          1; Mathematics 4 / 330,000 / 82,500 / 2; English 0 / 0 / 0 / 1. Output columns include
--          department, location, employee_count, total_salary_bill, average_salary and course_count.

-- Purpose: SQL/PLSQL solution for A1(a) Department summary.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id) AS employee_count,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
       (
           SELECT COUNT(*)
           FROM courses c
           WHERE c.department = d.department_name
       ) AS course_count
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_id,
         d.department_name,
         d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(B) DEPARTMENTS OVER BUDGET
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Using GROUP BY and HAVING, list departments whose salary bill exceeds budget and show the
--          over-budget amount.
-- Expected output: Columns: DEPARTMENT_NAME, BUDGET, TOTAL_SALARY_BILL, AMOUNT_OVER_BUDGET. Supplied screenshot:
--          Computer Science, 750,000, 1,147,000, 397,000.

-- Purpose: SQL/PLSQL solution for A1(b) Departments over budget.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SELECT d.department_name,
       d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
     ON e.department = d.department_name
GROUP BY d.department_id,
         d.department_name,
         d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;
