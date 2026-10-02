SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ============================================================
-- SECTION G: PLAIN SQL EQUIVALENT OF E2
-- ============================================================
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS avg_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK LAST ORDER BY salary)   AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';