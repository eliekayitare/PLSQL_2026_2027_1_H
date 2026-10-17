SET SERVEROUTPUT ON;

/*
===========================================
TASK A1: Students with Average Score of 85 or Above
Student: Mugisha Adore Christian | ID: 28859
===========================================
SELECT shows the output columns.
|| combines first_name and last_name into one name.
COUNT(e.score) counts only non-null scores.
ROUND(AVG(e.score), 1) limits the average to one decimal place.
MAX(e.score) gets the highest score for each student.
RANK() OVER (ORDER BY AVG(e.score) DESC) ranks students by average score.
JOIN links students to enrollments using student_id.
WHERE e.score IS NOT NULL removes missing marks before calculation.
GROUP BY groups the rows by student.
HAVING AVG(e.score) >= 85 keeps only students above the required average.
ORDER BY score_rank arranges the final result from strongest to weakest.
*/
SELECT s.first_name || ' ' || s.last_name AS full_name,
COUNT(e.score) AS graded_courses,
ROUND(AVG(e.score), 1) AS average_score,
MAX(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;

/*
===========================================
TASK A2: Course Fill Rate Using a Numeric FOR Loop
Student: Mugisha Adore Christian | ID: 28859
===========================================
FOR i IN 101..115 loops through the required course ID range.
SELECT ... INTO stores the course details in variables.
COUNT(*) counts the number of students already enrolled.
IF checks for zero or missing capacity before dividing.
NVL(v_max_students, 0) avoids division by zero.
ROUND(...) keeps the fill rate to one decimal place.
CASE assigns the demand label: Low, Moderate, or High.
IF / ELSIF / ELSE updates the category counters.
DBMS_OUTPUT.PUT_LINE prints the final course result.
|| joins the text and variable values into one output line.
*/

DECLARE
v_course_code courses.course_code%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_fill_rate NUMBER;
v_label VARCHAR2(30);
v_low_count NUMBER := 0;
v_moderate_count NUMBER := 0;
v_high_count NUMBER := 0;
BEGIN
FOR i IN 101..115 LOOP
    SELECT course_code, credits, max_students
    INTO v_course_code, v_credits, v_max_students
    FROM courses
    WHERE course_id = i;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = i;

    IF NVL(v_max_students, 0) = 0 THEN
        v_fill_rate := 0;
    ELSE
        v_fill_rate := ROUND(v_enrolled / v_max_students * 100, 1);
    END IF;

    v_label := CASE
                    WHEN v_fill_rate < 20 THEN 'Low Demand'
                    WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                    ELSE 'High Demand'
                END;

    IF v_label = 'Low Demand' THEN
        v_low_count := v_low_count + 1;
    ELSIF v_label = 'Moderate Demand' THEN
        v_moderate_count := v_moderate_count + 1;
    ELSE
        v_high_count := v_high_count + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credits ||
                            ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' ||
                            TO_CHAR(v_fill_rate, '990.0') || '% | ' || v_label);
END LOOP;
DBMS_OUTPUT.PUT_LINE('Low Demand courses: ' || v_low_count);
DBMS_OUTPUT.PUT_LINE('Moderate Demand courses: ' || v_moderate_count);
DBMS_OUTPUT.PUT_LINE('High Demand courses: ' || v_high_count);
END;
/

-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- One UPDATE changes all graded enrollments belonging to Mathematics courses.
-- COMMIT would make the changes permanent; ROLLBACK restores the original data.
-- UPDATE changes the status only when a score exists and the course department
-- is Mathematics.
-- SQL%FOUND is TRUE when the UPDATE affects at least one row.
-- SQL%ROWCOUNT reports the number of rows changed by the UPDATE.
DECLARE
BEGIN
UPDATE enrollments
SET status = 'Completed'
WHERE score IS NOT NULL
AND course_id IN (
SELECT course_id
FROM courses
WHERE UPPER(department) = 'MATHEMATICS'
);

IF SQL%FOUND THEN
DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
ELSE
DBMS_OUTPUT.PUT_LINE('No enrollments updated');
END IF;

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- Run once with (1050, 999), then change v_course_id to 105 and run again.
-- SQL%ISOPEN is always FALSE for an implicit cursor because Oracle closes it
-- automatically when the INSERT, UPDATE, DELETE or SELECT statement finishes.
-- DELETE searches for one student-course combination using both variables.
-- SQL%NOTFOUND is TRUE when the DELETE does not remove any enrollment.
-- ROLLBACK keeps this cursor-attribute demonstration from changing the data.
DECLARE
v_student_id enrollments.student_id%TYPE := 1050;
v_course_id enrollments.course_id%TYPE := 999;
BEGIN
DELETE FROM enrollments
WHERE student_id = v_student_id
AND course_id = v_course_id;

IF SQL%NOTFOUND THEN
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
' in course ' || v_course_id);
ELSE
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
END IF;

ROLLBACK;
END;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND (Second Run)
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- This second block tests student 1050 and course 105 independently.
-- The second execution uses a valid course ID to demonstrate the result for
-- a different student-course combination.
DECLARE
v_student_id enrollments.student_id%TYPE := 1050;
v_course_id enrollments.course_id%TYPE := 105;
BEGIN
DELETE FROM enrollments
WHERE student_id = v_student_id
AND course_id = v_course_id;

IF SQL%NOTFOUND THEN
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
' in course ' || v_course_id);
ELSE
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
END IF;

ROLLBACK;
END;
/

-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- %ROWTYPE creates a record matching the cursor's selected columns.
-- The total and average GPA are calculated as rows are fetched.
-- The cursor selects the September 2024 cohort and orders students by GPA.
-- OPEN starts the cursor, FETCH copies one row into the record, and CLOSE
-- releases the cursor after all rows have been processed.
-- NVL treats a missing GPA as zero when calculating the cohort total.
DECLARE
CURSOR c_cohort IS
SELECT student_id,
first_name || ' ' || last_name AS full_name,
email,
gpa
FROM students
WHERE enrollment_date = DATE '2024-09-01'
ORDER BY gpa DESC NULLS LAST;

v_student c_cohort%ROWTYPE;
v_count NUMBER := 0;
v_gpa_total NUMBER := 0;
BEGIN
OPEN c_cohort;
LOOP
FETCH c_cohort INTO v_student;
EXIT WHEN c_cohort%NOTFOUND;

v_count := v_count + 1;
v_gpa_total := v_gpa_total + NVL(v_student.gpa, 0);

DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name || ' (' ||
v_student.student_id || ') | ' || v_student.email || ' | GPA ' ||
TO_CHAR(v_student.gpa, '0.0'));
END LOOP;
CLOSE c_cohort;

DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
IF v_count > 0 THEN
DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' ||
TO_CHAR(ROUND(v_gpa_total / v_count, 2), '0.00'));
ELSE
DBMS_OUTPUT.PUT_LINE('Cohort average GPA: N/A');
END IF;
EXCEPTION
WHEN OTHERS THEN
IF c_cohort%ISOPEN THEN
CLOSE c_cohort;
END IF;
RAISE;
END;
/

-- ===========================================
-- TASK C2: Cursor Attributes
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- %ROWCOUNT counts rows fetched so far. Since the loop stops after five rows,
-- it is not the total number of employees in the table.
-- %ISOPEN is checked before OPEN, after OPEN, and after CLOSE.
-- The loop fetches employees in descending salary order and stops at five rows.
-- The exception handler closes the cursor before re-raising any error.
DECLARE
CURSOR c_employees IS
SELECT employee_id, first_name, last_name, salary
FROM employees
ORDER BY salary DESC NULLS LAST;

v_employee c_employees%ROWTYPE;
BEGIN
IF c_employees%ISOPEN THEN
DBMS_OUTPUT.PUT_LINE('Cursor open before OPEN: TRUE');
ELSE
DBMS_OUTPUT.PUT_LINE('Cursor open before OPEN: FALSE');
END IF;
OPEN c_employees;
DBMS_OUTPUT.PUT_LINE('Cursor open after OPEN: ' ||
CASE WHEN c_employees%ISOPEN THEN 'TRUE' ELSE 'FALSE' END);

LOOP
FETCH c_employees INTO v_employee;
EXIT WHEN c_employees%NOTFOUND;
DBMS_OUTPUT.PUT_LINE(c_employees%ROWCOUNT || '. ' ||
v_employee.first_name || ' ' || v_employee.last_name ||
' | Salary: ' || TO_CHAR(v_employee.salary, 'FM999,999,990.00'));
EXIT WHEN c_employees%ROWCOUNT >= 5;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || LEAST(c_employees%ROWCOUNT, 5));
CLOSE c_employees;
DBMS_OUTPUT.PUT_LINE('Cursor open after CLOSE: ' ||
CASE WHEN c_employees%ISOPEN THEN 'TRUE' ELSE 'FALSE' END);
EXCEPTION
WHEN OTHERS THEN
IF c_employees%ISOPEN THEN
CLOSE c_employees;
END IF;
RAISE;
END;
/

-- ===========================================
-- TASK D1: Course Roster with a Parameterized Cursor
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- The cursor parameter lets the same query produce a roster for each course.
-- c_roster receives a course ID and returns enrolled students ordered by score.
-- The outer cursor processes courses 101, 103, and 110.
-- Counters separate all enrolled students from students with graded scores.
-- The average is calculated only from non-null scores.
DECLARE
CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
e.score,
e.grade
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY e.score DESC NULLS LAST;

v_course_name courses.course_name%TYPE;
v_students NUMBER;
v_graded NUMBER;
v_total NUMBER;
BEGIN
FOR c IN (SELECT course_id, course_name
FROM courses
WHERE course_id IN (101, 103, 110)
ORDER BY course_id) LOOP
DBMS_OUTPUT.PUT_LINE('Course: ' || c.course_name);
v_students := 0;
v_graded := 0;
v_total := 0;

FOR r IN c_roster(c.course_id) LOOP
v_students := v_students + 1;
IF r.score IS NULL THEN
DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Not graded');
ELSE
v_graded := v_graded + 1;
v_total := v_total + r.score;
DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Score: ' ||
r.score || ' | Grade: ' || NVL(r.grade, 'N/A'));
END IF;
END LOOP;

IF v_students = 0 THEN
DBMS_OUTPUT.PUT_LINE('No students enrolled');
ELSE
DBMS_OUTPUT.PUT_LINE('Students: ' || v_students ||
' | Graded: ' || v_graded);
IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('Average graded score: ' ||
TO_CHAR(ROUND(v_total / v_graded, 2), '990.00'));
ELSE
DBMS_OUTPUT.PUT_LINE('Average graded score: N/A');
END IF;
END IF;
END LOOP;
END;
/

-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- The inner parameterized cursor selects staff earning more than their
-- department's average salary. Counts are accumulated while printing rows.
-- c_departments visits every department in department name order.
-- AVG and COUNT calculate each department's salary benchmark and staff total.
-- c_staff receives the department and average salary, then returns only
-- employees whose salary is above that department average.
-- v_listed_total counts all employees printed across every department.
DECLARE
CURSOR c_departments IS
SELECT department_name
FROM departments
ORDER BY department_name;

CURSOR c_staff(p_department employees.department%TYPE,
p_min_salary employees.salary%TYPE) IS
SELECT employee_id, first_name, last_name, salary
FROM employees
WHERE department = p_department
AND salary > p_min_salary
ORDER BY salary DESC;

v_average employees.salary%TYPE;
v_staff_count NUMBER;
v_department_listed NUMBER;
v_listed_total NUMBER := 0;
BEGIN
FOR d IN c_departments LOOP
SELECT AVG(salary), COUNT(*)
INTO v_average, v_staff_count
FROM employees
WHERE department = d.department_name;

DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);
v_department_listed := 0;
IF v_staff_count = 0 THEN
DBMS_OUTPUT.PUT_LINE('No staff with salary data in this department');
ELSE
FOR e IN c_staff(d.department_name, v_average) LOOP
v_department_listed := v_department_listed + 1;
v_listed_total := v_listed_total + 1;
DBMS_OUTPUT.PUT_LINE(e.first_name || ' ' || e.last_name ||
' | Salary: ' || e.salary || ' | Above average by: ' ||
TO_CHAR(ROUND(e.salary - v_average, 2), 'FM999,999,990.00'));
END LOOP;
IF v_department_listed = 0 THEN
DBMS_OUTPUT.PUT_LINE('No staff above the department average');
END IF;
END IF;
END LOOP;
DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_listed_total);
END;
/

-- ===========================================
-- TASK E1: One SYS_REFCURSOR, Three Reports
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- Each report query returns the same four columns so a common FETCH loop works.
-- Change v_report and run separately for HONOURS, PROBATION, NEW_INTAKE and
-- an invalid value such as OTHER.
-- HONOURS selects students with GPA 3.7 or higher, while PROBATION selects
-- students below 3.0.
-- NEW_INTAKE selects students enrolled on or after 2024-09-01.
-- The common FETCH loop prints each selected report row and its row count.
-- An unsupported report value prints a message without opening a cursor.
DECLARE
v_report VARCHAR2(20) := 'HONOURS';
v_cursor SYS_REFCURSOR;
v_student_id students.student_id%TYPE;
v_full_name VARCHAR2(200);
v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
v_count NUMBER := 0;
BEGIN
IF v_report = 'HONOURS' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
ELSIF v_report = 'PROBATION' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM students
WHERE gpa < 3.0
ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM students
WHERE enrollment_date >= DATE '2024-09-01'
ORDER BY enrollment_date DESC;
ELSE
DBMS_OUTPUT.PUT_LINE('Unknown report type');
END IF;

IF v_report IN ('HONOURS', 'PROBATION', 'NEW_INTAKE') THEN
LOOP
FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;
EXIT WHEN v_cursor%NOTFOUND;
v_count := v_count + 1;
DBMS_OUTPUT.PUT_LINE(v_student_id || ' | ' || v_full_name ||
' | GPA: ' || v_gpa || ' | Enrolled: ' ||
TO_CHAR(v_enrollment_date, 'YYYY-MM-DD'));
END LOOP;
DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
CLOSE v_cursor;
END IF;
EXCEPTION
WHEN OTHERS THEN
IF v_cursor%ISOPEN THEN
CLOSE v_cursor;
END IF;
RAISE;
END;
/


-- ===========================================
-- TASK F1: Score Curve Using FOR UPDATE and WHERE CURRENT OF
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- FOR UPDATE locks selected rows while they are being processed, preventing
-- conflicting updates. ROLLBACK releases the locks and undoes these changes;
-- COMMIT would make the changes permanent and release the locks.
DECLARE
CURSOR c_curve IS
SELECT student_id, score, grade
FROM enrollments
WHERE course_id = 101
AND score IS NOT NULL
AND score < 80
FOR UPDATE OF score, grade;

v_new_score enrollments.score%TYPE;
v_new_grade enrollments.grade%TYPE;
v_count NUMBER := 0;
BEGIN
FOR r IN c_curve LOOP
v_new_score := LEAST(r.score + 3, 100);
v_new_grade := CASE
WHEN v_new_score >= 90 THEN 'A'
WHEN v_new_score >= 80 THEN 'B'
WHEN v_new_score >= 70 THEN 'C'
WHEN v_new_score >= 60 THEN 'D'
ELSE 'F'
END;

UPDATE enrollments
SET score = v_new_score,
grade = v_new_grade
WHERE CURRENT OF c_curve;

v_count := v_count + 1;
DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score ||
' (' || r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
END LOOP;

DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
ROLLBACK;
END;
/

-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: Mugisha Adore Christian | ID: 28859
-- ===========================================
-- The outer cursor uses OPEN/FETCH/CLOSE. The parameterized inner cursor is
-- processed with a cursor FOR loop. All score statistics are calculated while
-- reading enrollment rows rather than with an aggregate query.
DECLARE
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor, max_students
FROM courses
WHERE UPPER(department) = 'COMPUTER SCIENCE'
ORDER BY course_code;

CURSOR c_enrollments(p_course_id courses.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
e.score
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY s.last_name, s.first_name;

v_course c_courses%ROWTYPE;
v_enrolled NUMBER;
v_graded NUMBER;
v_below_count NUMBER;
v_total_score NUMBER;
v_min_score NUMBER;
v_max_score NUMBER;
v_average NUMBER;
v_course_label VARCHAR2(30);
v_course_count NUMBER := 0;
v_best_course_code courses.course_code%TYPE;
v_best_average NUMBER := -1;
v_below_total NUMBER := 0;
BEGIN
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;

v_course_count := v_course_count + 1;
v_enrolled := 0;
v_graded := 0;
v_below_count := 0;
v_total_score := 0;
v_min_score := NULL;
v_max_score := NULL;
v_average := NULL;


FOR r IN c_enrollments(v_course.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_total_score := v_total_score + r.score;
IF v_min_score IS NULL OR r.score < v_min_score THEN
v_min_score := r.score;
END IF;
IF v_max_score IS NULL OR r.score > v_max_score THEN
v_max_score := r.score;
END IF;
END IF;
END LOOP;

IF v_graded > 0 THEN
v_average := v_total_score / v_graded;
v_course_label := CASE
WHEN v_average >= 85 THEN 'Strong'
WHEN v_average >= 75 THEN 'Satisfactory'
ELSE 'Needs Attention'
END;

IF v_average > v_best_average THEN
v_best_average := v_average;
v_best_course_code := v_course.course_code;
END IF;
ELSE
v_course_label := 'No results yet';
END IF;

DBMS_OUTPUT.PUT_LINE('===========================================');
DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || '/' || v_course.max_students);
DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);
DBMS_OUTPUT.PUT_LINE('Minimum: ' || NVL(TO_CHAR(v_min_score), 'N/A') ||
' | Maximum: ' || NVL(TO_CHAR(v_max_score), 'N/A') ||
' | Average: ' || NVL(TO_CHAR(ROUND(v_average, 2)), 'N/A'));
DBMS_OUTPUT.PUT_LINE('Performance: ' || v_course_label);

IF v_average IS NOT NULL THEN
FOR r IN c_enrollments(v_course.course_id) LOOP
IF r.score IS NOT NULL AND r.score < v_average THEN
DBMS_OUTPUT.PUT_LINE('Below average: ' || r.full_name ||
' (' || r.score || ')');
v_below_count := v_below_count + 1;
END IF;
END LOOP;
END IF;

v_below_total := v_below_total + v_below_count;
DBMS_OUTPUT.PUT_LINE('Below-average students: ' || v_below_count);
END LOOP;
CLOSE c_courses;

DBMS_OUTPUT.PUT_LINE('===========================================');
DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_course_count);
IF v_best_average >= 0 THEN
DBMS_OUTPUT.PUT_LINE('Highest average course: ' || v_best_course_code ||
' (' || ROUND(v_best_average, 2) || ')');
ELSE
DBMS_OUTPUT.PUT_LINE('Highest average course: None graded');
END IF;
DBMS_OUTPUT.PUT_LINE('Total below-average students found: ' || v_below_total);
EXCEPTION
WHEN OTHERS THEN
IF c_courses%ISOPEN THEN
CLOSE c_courses;
END IF;
RAISE;
END;
/

