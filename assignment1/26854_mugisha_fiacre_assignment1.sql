
 ============================================================

-- A1: First name, last name, email of students with GPA >= 3.5,
-- ordered from highest to lowest GPA.
SELECT first_name, last_name, email
FROM STUDENTS
WHERE gpa >= 3.5
ORDER BY gpa DESC;


-- A2: 4-credit courses in the Computer Science department,
-- showing course name, course code, and instructor.
SELECT course_name, course_code, instructor
FROM COURSES
WHERE department = 'Computer Science'
  AND credits = 4;


-- A3: Every student's name and a CASE-derived 'standing' column:
-- Honors (GPA >= 3.7), Good (3.0 <= GPA < 3.7), Probation (< 3.0).
SELECT first_name || ' ' || last_name AS student_name,
       gpa,
       CASE
           WHEN gpa >= 3.7 THEN 'Honors'
           WHEN gpa >= 3.0 THEN 'Good'
           ELSE 'Probation'
       END AS standing
FROM STUDENTS
ORDER BY gpa DESC;


-- A4: Students whose email is on the email.com domain and who
-- enrolled on/after 1-JAN-2024 (using STUDENTS.enrollment_date,
-- not ENROLLMENTS), sorted by enrollment date.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date
FROM STUDENTS
WHERE LOWER(email) LIKE '%@email.com'
  AND enrollment_date >= DATE '2024-01-01'
ORDER BY enrollment_date;



 ============================================================

-- B1: Department name and average employee salary (2 dp),
-- ordered by average salary descending.
-- Joined to DEPARTMENTS so the name is the canonical department name.
SELECT d.department_name,
       ROUND(AVG(e.salary), 2) AS avg_salary
FROM DEPARTMENTS d
JOIN EMPLOYEES e ON e.department = d.department_name
GROUP BY d.department_name
ORDER BY avg_salary DESC;


-- B2: Each course's name and enrollment count, including courses
-- with zero enrollments (LEFT JOIN so unmatched courses survive),
-- ordered by enrollment count descending.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM COURSES c
LEFT JOIN ENROLLMENTS e ON e.course_id = c.course_id
GROUP BY c.course_name
ORDER BY enrollment_count DESC;


-- B3: Courses with more than 5 enrollments, using HAVING to filter
-- on the aggregate.
SELECT c.course_name,
       COUNT(e.enrollment_id) AS enrollment_count
FROM COURSES c
JOIN ENROLLMENTS e ON e.course_id = c.course_id
GROUP BY c.course_name
HAVING COUNT(e.enrollment_id) > 5;


-- B4: Each student's full name and average score (1 dp), limited to
-- students with at least one non-NULL score. WHERE filters out NULL
-- scores before aggregation, so every remaining group has >=1 row.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       ROUND(AVG(e.score), 1) AS avg_score
FROM STUDENTS s
JOIN ENROLLMENTS e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.first_name, s.last_name;


-- B5: Highest, lowest, and average GPA across all students, each in
-- its own labeled column, in a single query.
SELECT MAX(gpa) AS highest_gpa,
       MIN(gpa) AS lowest_gpa,
       ROUND(AVG(gpa), 2) AS average_gpa
FROM STUDENTS;



 ============================================================

-- C1: Every enrollment as student full name, course name, and grade,
-- using an inner join across STUDENTS, ENROLLMENTS, and COURSES.
SELECT s.first_name || ' ' || s.last_name AS student_name,
       c.course_name,
       e.grade
FROM ENROLLMENTS e
JOIN STUDENTS s ON s.student_id = e.student_id
JOIN COURSES c ON c.course_id = e.course_id;


-- C2: Every course with its department's budget, matching
-- COURSES.department to DEPARTMENTS.department_name. LEFT JOIN so
-- courses survive even with no matching department budget.
SELECT c.course_name,
       d.budget
FROM COURSES c
LEFT JOIN DEPARTMENTS d ON d.department_name = c.department;


-- C3: Self-join on EMPLOYEES: each employee's name next to their
-- manager's name. NVL substitutes 'No Manager' when manager_id is NULL
-- or there's no matching manager row.
SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
       NVL(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name
FROM EMPLOYEES emp
LEFT JOIN EMPLOYEES mgr ON mgr.employee_id = emp.manager_id;


-- C4: Students with no enrollments at all, using a LEFT JOIN and
-- filtering for the missing side (no subquery per the instructions).
SELECT s.first_name, s.last_name
FROM STUDENTS s
LEFT JOIN ENROLLMENTS e ON e.student_id = s.student_id
WHERE e.enrollment_id IS NULL;


-- C5: Every department with its manager's name (DEPARTMENTS.manager_id
-- -> EMPLOYEES.employee_id) and its employee headcount
-- (EMPLOYEES.department matched by name). One row per department.
SELECT d.department_name,
       NVL(mgr.first_name || ' ' || mgr.last_name, 'No Manager') AS manager_name,
       COUNT(emp.employee_id) AS employee_count
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES mgr ON mgr.employee_id = d.manager_id
LEFT JOIN EMPLOYEES emp ON emp.department = d.department_name
GROUP BY d.department_name, mgr.first_name, mgr.last_name;



 ============================================================

-- D1: Names of students enrolled in "PL/SQL Programming" (CS202),
-- using a subquery (not a join) to resolve the course, then the
-- student ids.
SELECT first_name, last_name
FROM STUDENTS
WHERE student_id IN (
    SELECT student_id
    FROM ENROLLMENTS
    WHERE course_id = (
        SELECT course_id FROM COURSES WHERE course_code = 'CS202'
    )
);


-- D2: Courses whose average enrollment score is above the overall
-- average score, using a correlated subquery per course plus a
-- second subquery for the overall average.
SELECT c.course_name
FROM COURSES c
WHERE (
    SELECT AVG(e.score)
    FROM ENROLLMENTS e
    WHERE e.course_id = c.course_id
) > (
    SELECT AVG(score) FROM ENROLLMENTS
);


-- D3: Employee(s) whose salary equals the max salary in their own
-- department, using a correlated subquery (correlated on department).
SELECT e.first_name, e.last_name, e.department, e.salary
FROM EMPLOYEES e
WHERE e.salary = (
    SELECT MAX(e2.salary)
    FROM EMPLOYEES e2
    WHERE e2.department = e.department
);


-- D4: Courses that have never had a single enrollment, using IN with
-- a subquery over ENROLLMENTS.
SELECT course_name
FROM COURSES
WHERE course_id NOT IN (
    SELECT course_id FROM ENROLLMENTS WHERE course_id IS NOT NULL
);


===============================================================

-- E1: Add advisor_id to STUDENTS, referencing EMPLOYEES(employee_id).
ALTER TABLE STUDENTS ADD advisor_id NUMBER;
ALTER TABLE STUDENTS
    ADD CONSTRAINT fk_students_advisor
    FOREIGN KEY (advisor_id) REFERENCES EMPLOYEES(employee_id);


-- E2: Raise salary by 5% for every employee in the Engineering
-- department.
UPDATE EMPLOYEES
SET salary = salary * 1.05
WHERE department = 'Engineering';


-- E3a: SELECT used to confirm which rows the DELETE below will affect
-- (Active status, grade 'C', score below 73).
SELECT *
FROM ENROLLMENTS
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;

-- E3b: DELETE the rows confirmed above.
DELETE FROM ENROLLMENTS
WHERE status = 'Active'
  AND grade = 'C'
  AND score < 73;


-- E4a: View of students with GPA >= 3.7 (full name, GPA, enrollment
-- date), ordered by GPA descending.
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM STUDENTS
WHERE gpa >= 3.7
ORDER BY gpa DESC;

-- E4b: Check query for the view.
SELECT * FROM honor_roll;



 ==========================================================

-- F1: Rank students by GPA within their enrollment-date cohort
-- (each distinct STUDENTS.enrollment_date treated as one cohort),
-- using RANK() so ties share a rank.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM STUDENTS
ORDER BY enrollment_date, cohort_rank;
SELECT COUNT(*) FROM employees WHERE department = 'English';S
