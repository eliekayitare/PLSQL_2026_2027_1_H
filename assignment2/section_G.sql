-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION G: SQL

-- ===========================================
-- TASK G1. COMPUTER SCIENCE SALARY REPORT IN PLAIN SQL
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Write one SQL query returning the same E2 totals: employee count, salary total, average,
--          high/low-earner counts, highest-paid name and salary.
-- Expected output: Supplied output agrees with E2: 16, RWF 1,147,000, RWF 71,687.5, 5, 4, Amy Professor, RWF
--          102,000.

-- Purpose: SQL/PLSQL solution for G1. Computer Science salary report in plain SQL.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
WITH cs_employees AS (
    SELECT employee_id,
           first_name,
           last_name,
           salary
    FROM employees
    WHERE department = 'Computer Science'
),
cs_totals AS (
    SELECT COUNT(*) AS total_employees,
           NVL(SUM(salary), 0) AS total_salary_bill,
           NVL(ROUND(AVG(salary), 2), 0) AS average_salary,
           NVL(SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END), 0) AS high_earners,
           NVL(SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END), 0) AS low_earners
    FROM cs_employees
),
cs_highest AS (
    SELECT first_name || ' ' || last_name AS highest_paid_name,
           salary AS highest_paid_salary
    FROM cs_employees
    WHERE salary = (SELECT MAX(salary) FROM cs_employees)
    ORDER BY last_name, first_name, employee_id
    FETCH FIRST 1 ROW ONLY
)
SELECT t.total_employees,
       t.total_salary_bill,
       t.average_salary,
       t.high_earners,
       t.low_earners,
       h.highest_paid_name,
       h.highest_paid_salary
FROM cs_totals t
LEFT JOIN cs_highest h ON 1 = 1;
