-- INSY 8311 - Assignment 3: Cursors and Advanced Data Processing
-- Student IDs: 29112 and 20251SEN176


SET SERVEROUTPUT ON;


-- ============================================================
-- SECTION A: RECAP OF PREVIOUS CHAPTERS
-- ============================================================


-- ============================================================
-- TASK A1: Students with Average Score >= 85
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Group graded enrollments by student, calculate average and
-- highest score, rank students by average score, and show only
-- students whose average score is at least 85.
-- ============================================================

SELECT
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS graded_courses,
    ROUND(AVG(e.score), 1) AS average_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (
        ORDER BY AVG(e.score) DESC
    ) AS score_rank
FROM students s
JOIN enrollments e
    ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;


-- ============================================================
-- TASK A2: Course Fill Rate Using Numeric FOR Loop
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- For every course from 101 to 115, fetch course information,
-- count enrollments, calculate fill rate, assign a demand label
-- using CASE, and count each demand category.
-- ============================================================
SET SERVEROUTPUT ON;
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER;
    v_label VARCHAR2(30);
    v_low NUMBER := 0;
    v_moderate NUMBER := 0;
    v_high NUMBER := 0;
BEGIN
    FOR v_course_id IN 101..115 LOOP
        -- One SELECT INTO per course: scalar subquery counts its enrollments.
        SELECT c.course_code, c.credits, c.max_students,
               (SELECT COUNT(*) FROM enrollments e
                WHERE e.course_id = c.course_id)
        INTO v_course_code, v_credits, v_max_students, v_enrolled
        FROM courses c
        WHERE c.course_id = v_course_id;
        v_fill_rate := ROUND((v_enrolled / NULLIF(v_max_students, 0)) * 100, 1);
 v_label :=
            CASE
                WHEN v_fill_rate < 20
                    THEN 'Low Demand'
 WHEN v_fill_rate < 50
                    THEN 'Moderate Demand'
 ELSE
                    'High Demand'
            END;
 IF v_label = 'Low Demand' THEN
 v_low := v_low + 1;
  ELSIF v_label = 'Moderate Demand' THEN
v_moderate := v_moderate + 1;
 ELSE
  v_high := v_high + 1;
 END IF;
 DBMS_OUTPUT.PUT_LINE(
            v_course_code ||
            ' | Credits: ' || v_credits ||
            ' | Enrolled: ' || v_enrolled ||
            ' | Fill Rate: ' || v_fill_rate || '%' ||
            ' | ' || v_label );
    END LOOP;
 DBMS_OUTPUT.PUT_LINE('--------------------------------------------' );
DBMS_OUTPUT.PUT_LINE( 'Low Demand: ' || v_low);
DBMS_OUTPUT.PUT_LINE( 'Moderate Demand: ' || v_moderate );
DBMS_OUTPUT.PUT_LINE( 'High Demand: ' || v_high );

END;
/

-- ============================================================
-- SECTION B: IMPLICIT CURSORS
-- ============================================================


-- ============================================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Update graded enrollments belonging to Mathematics courses.
-- SQL%FOUND checks whether any row was changed and
-- SQL%ROWCOUNT shows the number of updated rows.
-- ROLLBACK restores the original database. COMMIT would save the update.
-- ============================================================

BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM courses
          WHERE department = 'Mathematics');
 IF SQL%FOUND THEN
 
 DBMS_OUTPUT.PUT_LINE( SQL%ROWCOUNT ||' enrollment(s) marked as Completed' );
    ELSE
 DBMS_OUTPUT.PUT_LINE( 'No enrollments updated' );
 END IF;
ROLLBACK;
 DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ============================================================
-- TASK B2: SQL%NOTFOUND
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Try to delete an enrollment. SQL%NOTFOUND identifies when
-- no matching row exists. The changes are rolled back.
-- ============================================================


-- SQL%ISOPEN is always FALSE because implicit cursors are closed
-- automatically after their SQL statement finishes.
-- COMMIT would permanently save the deletion instead of undoing it.
-- Test 1: Non-existing enrollment

DECLARE

    v_student_id students.student_id%TYPE := 1050;
    v_course_id courses.course_id%TYPE := 999;

BEGIN

    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;
IF SQL%NOTFOUND THEN

 DBMS_OUTPUT.PUT_LINE( 'No enrollment found for student ' ||v_student_id ||
            ' in course ' || v_course_id );
    ELSE
DBMS_OUTPUT.PUT_LINE( 'Enrollment removed' );
    END IF;
ROLLBACK;

END;
/


-- Test 2: Existing enrollment

DECLARE
    v_student_id students.student_id%TYPE := 1050;
    v_course_id courses.course_id%TYPE := 105;
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||' in course ' ||v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/


-- ============================================================
-- SECTION C: EXPLICIT CURSORS AND CURSOR ATTRIBUTES
-- ============================================================


-- ============================================================
-- TASK C1: OPEN, FETCH, CLOSE with %ROWTYPE
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Process students enrolled on 01-SEP-2024 using an explicit
-- cursor. %ROWTYPE stores the complete fetched cursor row.
-- ============================================================

DECLARE
    CURSOR c_cohort IS
        SELECT student_id,first_name || ' ' || last_name AS full_name,email,gpa
        FROM students WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
  v_student c_cohort%ROWTYPE;
    v_count NUMBER := 0;
    v_gpa_total NUMBER := 0;
BEGIN
    OPEN c_cohort;
LOOP FETCH c_cohort INTO v_student;
EXIT WHEN c_cohort%NOTFOUND;
v_count :=v_count + 1;
v_gpa_total :=v_gpa_total + v_student.gpa;
DBMS_OUTPUT.PUT_LINE(v_count ||'. ' || v_student.full_name ||' (' || v_student.student_id ||
            ')' ||' | ' || v_student.email || ' | GPA ' || TO_CHAR(v_student.gpa, '0.0') );
    END LOOP;
CLOSE c_cohort;
DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
DBMS_OUTPUT.PUT_LINE( 'Total Students: ' ||v_count);
IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Cohort Average GPA: ' ||
            TO_CHAR(
                v_gpa_total / v_count,
                '0.00'
            )
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Cohort Average GPA: 0'
        );

    END IF;

EXCEPTION
    WHEN OTHERS THEN
        IF c_cohort%ISOPEN THEN CLOSE c_cohort; END IF;
        RAISE;
END;
/


-- ============================================================
-- TASK C2: Cursor Attributes %ISOPEN and %ROWCOUNT
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Open an employee cursor ordered by salary. %ISOPEN shows the
-- cursor state and %ROWCOUNT shows how many rows have been
-- fetched. The loop intentionally stops after five employees.
-- ROWCOUNT is five, not the table size, because only five rows are fetched.
-- ============================================================

DECLARE
    CURSOR c_employees IS
        SELECT
            employee_id,first_name,last_name,salary FROM employees
        ORDER BY salary DESC;
    v_employee c_employees%ROWTYPE;
BEGIN
    IF c_employees%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Before OPEN: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Before OPEN: CLOSED' );
    END IF;
    OPEN c_employees;
    IF c_employees%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('After OPEN: OPEN' );
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'After OPEN: CLOSED' );
    END IF;
    LOOP
        FETCH c_employees
        INTO v_employee;
       EXIT WHEN c_employees%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(c_employees%ROWCOUNT ||'. ' ||  v_employee.first_name ||
            ' ' || v_employee.last_name ||' - RWF ' ||TO_CHAR( v_employee.salary,'999,999' ) );
        EXIT WHEN
            c_employees%ROWCOUNT = 5;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('ROWCOUNT after top-five loop: ' || c_employees%ROWCOUNT);
    CLOSE c_employees;
    IF c_employees%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('After CLOSE: OPEN' );
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'After CLOSE: CLOSED');
END IF;
EXCEPTION
    WHEN OTHERS THEN
        IF c_employees%ISOPEN THEN CLOSE c_employees; END IF;
        RAISE;
END;
/


-- ============================================================
-- SECTION D: CURSOR FOR LOOPS AND PARAMETERIZED CURSORS
-- ============================================================


-- ============================================================
-- TASK D1: Course Roster
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene add names before submission)
-- Logic:
-- A parameterized cursor receives a course ID and returns the
-- students registered in that course. A cursor FOR loop handles
-- opening, fetching and closing automatically.
-- ============================================================

DECLARE
    CURSOR c_roster(  p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score,
            e.grade FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;
    v_course_name courses.course_name%TYPE;
    v_student_count NUMBER;
    v_graded_count NUMBER;
    v_score_total NUMBER;
    v_found BOOLEAN;
BEGIN
    FOR v_course_id IN ( SELECT 101 AS course_id FROM dual
        UNION ALL SELECT 103 FROM dual UNION ALL SELECT 110 FROM dual )
    LOOP
 SELECT course_name INTO v_course_name
 FROM courses WHERE course_id = v_course_id.course_id;
        v_student_count := 0;
        v_graded_count := 0;
        v_score_total := 0;
        v_found := FALSE;
        DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE('===== Course ' ||v_course_id.course_id || ': ' ||
            v_course_name || ' =====' );
 FOR r IN
            c_roster(v_course_id.course_id)
 LOOP
            v_found := TRUE;
            v_student_count := v_student_count + 1;
            IF r.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_score_total := v_score_total + r.score;
            END IF;
            DBMS_OUTPUT.PUT_LINE( r.full_name || ' | ' ||
                CASE
                    WHEN r.score IS NULL THEN 'Not graded'
                    ELSE
                        TO_CHAR(r.score, '990.0') || ' (' || NVL(r.grade, 'N/A') || ')' END);
        END LOOP;
        IF NOT v_found THEN
            DBMS_OUTPUT.PUT_LINE( 'No students enrolled' );
        ELSE
            DBMS_OUTPUT.PUT_LINE('Students: ' || v_student_count);
            DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded_count);
            IF v_graded_count > 0 THEN
                DBMS_OUTPUT.PUT_LINE('Average: ' ||TO_CHAR( v_score_total /v_graded_count,'990.0'));
            ELSE
                DBMS_OUTPUT.PUT_LINE('Average: No graded scores');
            END IF;
        END IF;
    END LOOP;
END;
/
-- ============================================================
-- TASK D2: Staff Above Department Average
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- The outer cursor visits each department. The average salary
-- is calculated for that department. A parameterized cursor then
-- returns employees earning above that average.
-- ============================================================
DECLARE
    CURSOR c_departments IS SELECT department_name
        FROM departments ORDER BY department_name;
    CURSOR c_above_average( p_department employees.department%TYPE,
 p_min_salary employees.salary%TYPE ) IS
 SELECT first_name, last_name,salary
        FROM employees WHERE department = p_department
          AND salary > p_min_salary ORDER BY salary DESC;
 v_average_salary NUMBER;
    v_employee_count NUMBER := 0;
    v_staff_found NUMBER;
BEGIN
    FOR d IN c_departments LOOP
 SELECT AVG(salary)INTO v_average_salary FROM employees
        WHERE department =d.department_name;
 DBMS_OUTPUT.PUT_LINE('');
 DBMS_OUTPUT.PUT_LINE('===== ' ||d.department_name || ' =====' );
 IF v_average_salary IS NULL THEN
DBMS_OUTPUT.PUT_LINE( 'No staff in this department' );
        ELSE
 v_staff_found := 0;
 FOR e IN c_above_average( d.department_name, v_average_salary )
            LOOP v_staff_found := v_staff_found + 1;
 v_employee_count :=v_employee_count + 1;
 DBMS_OUTPUT.PUT_LINE( e.first_name ||' ' || e.last_name || ' | Salary: RWF ' ||
                    TO_CHAR(e.salary,'999,999') ||' | Above Average: RWF ' ||
                    TO_CHAR( e.salary - v_average_salary,'999,999.99'));
            END LOOP;
 IF v_staff_found = 0 THEN
 DBMS_OUTPUT.PUT_LINE('No employees above department average');
 END IF;
 END IF;
 END LOOP;
 DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_employee_count );
END;
/


-- ============================================================
-- SECTION E: CURSOR VARIABLES
-- ============================================================


-- ============================================================
-- TASK E1: One Cursor, Three Reports
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- SYS_REFCURSOR is opened for one of three queries and read by
-- one common FETCH loop. An unknown value opens no cursor.
-- Four independent runs are included for output screenshots.
-- ============================================================

-- E1 execution: HONOURS
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) :='HONOURS';
 v_student_id
        students.student_id%TYPE;
 v_full_name VARCHAR2(120);
 v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
 OPEN v_cursor FOR
 SELECT  student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
 ELSIF v_report = 'PROBATION' THEN OPEN v_cursor FOR
 SELECT student_id, first_name || ' ' || last_name, gpa,enrollment_date
FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id,first_name || ' ' || last_name,gpa,enrollment_date
 FROM students WHERE enrollment_date >= DATE '2024-09-01'
 ORDER BY enrollment_date DESC;
 ELSE
 DBMS_OUTPUT.PUT_LINE( 'Unknown report type');
        RETURN;
    END IF;
LOOP
 FETCH v_cursor INTO v_student_id,v_full_name,v_gpa,v_enrollment_date;
 EXIT WHEN
            v_cursor%NOTFOUND;
DBMS_OUTPUT.PUT_LINE( v_student_id ||' | ' ||v_full_name ||' | GPA ' ||
            TO_CHAR(v_gpa, '0.0') || ' | ' ||TO_CHAR( v_enrollment_date,
                'DD-MON-YYYY'));
    END LOOP;
DBMS_OUTPUT.PUT_LINE( 'Rows returned: ' ||v_cursor%ROWCOUNT );
 CLOSE v_cursor;
EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor IS NOT NULL THEN
            IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
        END IF;
        RAISE;
END;
/




-- E1 execution: PROBATION
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) :='PROBATION';
 v_student_id
        students.student_id%TYPE;
 v_full_name VARCHAR2(120);
 v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
 OPEN v_cursor FOR
 SELECT  student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
 ELSIF v_report = 'PROBATION' THEN OPEN v_cursor FOR
 SELECT student_id, first_name || ' ' || last_name, gpa,enrollment_date
FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id,first_name || ' ' || last_name,gpa,enrollment_date
 FROM students WHERE enrollment_date >= DATE '2024-09-01'
 ORDER BY enrollment_date DESC;
 ELSE
 DBMS_OUTPUT.PUT_LINE( 'Unknown report type');
        RETURN;
    END IF;
LOOP
 FETCH v_cursor INTO v_student_id,v_full_name,v_gpa,v_enrollment_date;
 EXIT WHEN
            v_cursor%NOTFOUND;
DBMS_OUTPUT.PUT_LINE( v_student_id ||' | ' ||v_full_name ||' | GPA ' ||
            TO_CHAR(v_gpa, '0.0') || ' | ' ||TO_CHAR( v_enrollment_date,
                'DD-MON-YYYY'));
    END LOOP;
DBMS_OUTPUT.PUT_LINE( 'Rows returned: ' ||v_cursor%ROWCOUNT );
 CLOSE v_cursor;
EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor IS NOT NULL THEN
            IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
        END IF;
        RAISE;
END;
/




-- E1 execution: NEW_INTAKE
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) :='NEW_INTAKE';
 v_student_id
        students.student_id%TYPE;
 v_full_name VARCHAR2(120);
 v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
 OPEN v_cursor FOR
 SELECT  student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
 ELSIF v_report = 'PROBATION' THEN OPEN v_cursor FOR
 SELECT student_id, first_name || ' ' || last_name, gpa,enrollment_date
FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id,first_name || ' ' || last_name,gpa,enrollment_date
 FROM students WHERE enrollment_date >= DATE '2024-09-01'
 ORDER BY enrollment_date DESC;
 ELSE
 DBMS_OUTPUT.PUT_LINE( 'Unknown report type');
        RETURN;
    END IF;
LOOP
 FETCH v_cursor INTO v_student_id,v_full_name,v_gpa,v_enrollment_date;
 EXIT WHEN
            v_cursor%NOTFOUND;
DBMS_OUTPUT.PUT_LINE( v_student_id ||' | ' ||v_full_name ||' | GPA ' ||
            TO_CHAR(v_gpa, '0.0') || ' | ' ||TO_CHAR( v_enrollment_date,
                'DD-MON-YYYY'));
    END LOOP;
DBMS_OUTPUT.PUT_LINE( 'Rows returned: ' ||v_cursor%ROWCOUNT );
 CLOSE v_cursor;
EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor IS NOT NULL THEN
            IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
        END IF;
        RAISE;
END;
/




-- E1 execution: INVALID
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) :='INVALID';
 v_student_id
        students.student_id%TYPE;
 v_full_name VARCHAR2(120);
 v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
 OPEN v_cursor FOR
 SELECT  student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
 ELSIF v_report = 'PROBATION' THEN OPEN v_cursor FOR
 SELECT student_id, first_name || ' ' || last_name, gpa,enrollment_date
FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id,first_name || ' ' || last_name,gpa,enrollment_date
 FROM students WHERE enrollment_date >= DATE '2024-09-01'
 ORDER BY enrollment_date DESC;
 ELSE
 DBMS_OUTPUT.PUT_LINE( 'Unknown report type');
        RETURN;
    END IF;
LOOP
 FETCH v_cursor INTO v_student_id,v_full_name,v_gpa,v_enrollment_date;
 EXIT WHEN
            v_cursor%NOTFOUND;
DBMS_OUTPUT.PUT_LINE( v_student_id ||' | ' ||v_full_name ||' | GPA ' ||
            TO_CHAR(v_gpa, '0.0') || ' | ' ||TO_CHAR( v_enrollment_date,
                'DD-MON-YYYY'));
    END LOOP;
DBMS_OUTPUT.PUT_LINE( 'Rows returned: ' ||v_cursor%ROWCOUNT );
 CLOSE v_cursor;
EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor IS NOT NULL THEN
            IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
        END IF;
        RAISE;
END;
/




-- ============================================================
-- SECTION F: FOR UPDATE AND WHERE CURRENT OF
-- ============================================================

-- ============================================================
-- TASK F1: Score Curve for Introduction to Programming
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )
-- Logic:
-- Lock course 101 graded rows below 80 using FOR UPDATE.
-- Add 3 points to each score, capped at 100.
-- WHERE CURRENT OF updates the exact fetched row.
-- ROLLBACK restores the original data; COMMIT would save the curve.
-- FOR UPDATE locks the selected rows against concurrent changes;
-- the locks are released by ROLLBACK (or COMMIT).
-- ============================================================

DECLARE
CURSOR c_curve IS SELECT enrollment_id, student_id,
            score,grade FROM enrollments WHERE course_id = 101
AND score IS NOT NULL AND score < 80 FOR UPDATE OF score, grade;
 v_new_score NUMBER;
 v_new_grade VARCHAR2(2);
 v_count NUMBER := 0;
BEGIN
 FOR r IN c_curve LOOP
 v_new_score := LEAST( r.score + 3, 100 );
 v_new_grade := CASE WHEN v_new_score >= 90
                    THEN 'A'
 WHEN v_new_score >= 80
                    THEN 'B'
 WHEN v_new_score >= 70
                    THEN 'C'
WHEN v_new_score >= 60
                    THEN 'D'
 ELSE
                    'F'
 END;
 UPDATE enrollments SET score = v_new_score,grade = v_new_grade
 WHERE CURRENT OF c_curve;
 v_count := v_count + 1;
 DBMS_OUTPUT.PUT_LINE( 'Student ' || r.student_id ||': ' ||
 TO_CHAR( r.score, '990.0' ) || ' (' || r.grade || ') -> ' ||
 TO_CHAR( v_new_score, '990.0') ||' (' || v_new_grade ||')' );
    END LOOP;
 DBMS_OUTPUT.PUT_LINE( 'Enrollments curved: ' || v_count );
ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/



-- ============================================================
-- SECTION G: COMBINED CHALLENGE
-- TASK G1: Computer Science Course Performance Report
-- Students: IDs 29112 and 20251SEN176 (Bikorimana blaise , Cyuzuzo nyayiha Arsene )

-- ============================================================
DECLARE
    -- ========================================================
    -- OUTER CURSOR
    -- Gets all Computer Science courses
    -- ========================================================
    CURSOR c_courses IS SELECT course_id, course_code,course_name, instructor,
            max_students FROM courses WHERE department = 'Computer Science'
        ORDER BY course_code;
    v_course c_courses%ROWTYPE;
    -- ========================================================
    -- INNER PARAMETERIZED CURSOR
    -- Gets students enrolled in one course
    -- ========================================================
    CURSOR c_enrollments ( p_course_id courses.course_id%TYPE
    ) IS SELECT e.student_id, s.first_name || ' ' || s.last_name AS full_name,
            e.score FROM enrollments e JOIN students s
            ON s.student_id = e.student_id WHERE e.course_id = p_course_id
        ORDER BY s.last_name, s.first_name;


    -- ========================================================
    -- VARIABLES
    -- ========================================================

    v_enrolled       NUMBER;
    v_graded         NUMBER;
    v_total_score    NUMBER;
    v_min_score      NUMBER;
    v_max_score      NUMBER;
    v_average        NUMBER;
    v_label          VARCHAR2(30);
    v_courses_processed NUMBER := 0;
    v_total_below_average NUMBER := 0;
    v_highest_average NUMBER := -1;
    v_highest_course VARCHAR2(100);
BEGIN
    DBMS_OUTPUT.PUT_LINE( '============================================================');
    DBMS_OUTPUT.PUT_LINE('COMPUTER SCIENCE COURSE PERFORMANCE REPORT');
    DBMS_OUTPUT.PUT_LINE('============================================================' );
    -- ========================================================
    -- PROCESS EACH COMPUTER SCIENCE COURSE
    -- ========================================================
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;
        v_courses_processed := v_courses_processed + 1;
        v_enrolled := 0;
        v_graded := 0;
        v_total_score := 0;
        v_min_score := NULL;
        v_max_score := NULL;
        -- ====================================================
        -- FIRST PASS
        -- Calculate enrollment and score statistics
        -- ====================================================
        FOR r IN c_enrollments(v_course.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF r.score IS NOT NULL THEN
 v_graded := v_graded + 1;
 v_total_score := v_total_score + r.score;
 IF v_min_score IS NULL
 OR r.score < v_min_score THEN
 v_min_score := r.score;
 END IF;
 IF v_max_score IS NULL
                   OR r.score > v_max_score THEN v_max_score := r.score;
                END IF;
END IF;
 END LOOP;
 -- ====================================================
        -- CALCULATE AVERAGE AND PERFORMANCE
        -- ====================================================
        IF v_graded > 0 THEN
 v_average := v_total_score / v_graded;
 IF v_average >= 85 THEN
 v_label := 'Strong';
 ELSIF v_average >= 75 THEN
 v_label := 'Satisfactory';
 ELSE
 v_label := 'Needs Attention';
 END IF;
 -- Find course with highest average
 IF v_average > v_highest_average THEN
  v_highest_average := v_average;
 v_highest_course := v_course.course_code || ' - ' || v_course.course_name;
 END IF;
 ELSE
v_average := NULL;
v_label := 'No results yet';
 END IF;
 -- ====================================================
        -- PRINT COURSE INFORMATION
        -- ====================================================

        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE( 'Course: ' || v_course.course_code || ' - ' ||v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' ||v_course.instructor );
        DBMS_OUTPUT.PUT_LINE( 'Enrolled: ' || v_enrolled || ' / ' ||v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded );
 IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE( 'Minimum: ' ||TO_CHAR(v_min_score, '990.0'));
            DBMS_OUTPUT.PUT_LINE('Maximum: ' ||TO_CHAR(v_max_score, '990.0'));
            DBMS_OUTPUT.PUT_LINE('Average: ' ||TO_CHAR(v_average, '990.0') );
        ELSE
DBMS_OUTPUT.PUT_LINE( 'Minimum: No graded scores');
            DBMS_OUTPUT.PUT_LINE('Maximum: No graded scores');
            DBMS_OUTPUT.PUT_LINE( 'Average: No graded scores' );
        END IF;
 DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label );
      -- ====================================================
        -- SECOND PASS
        -- Find students below the course average
        -- ====================================================

        DBMS_OUTPUT.PUT_LINE( 'Students below course average:' );
 IF v_graded > 0 THEN
 DECLARE
                v_found NUMBER := 0;
 BEGIN
 FOR r IN c_enrollments(v_course.course_id) LOOP
 IF r.score IS NOT NULL
                       AND r.score < v_average THEN
 v_found := v_found + 1;
 v_total_below_average := v_total_below_average + 1;
 DBMS_OUTPUT.PUT_LINE( '  - ' || r.full_name ||' (' || TO_CHAR(r.score, '990.0') || ')' );
                    END IF;
END LOOP;
 IF v_found = 0 THEN
 DBMS_OUTPUT.PUT_LINE( '  None' );
END IF;
 END;
  ELSE
 DBMS_OUTPUT.PUT_LINE( '  None' );
 END IF;
 DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------' );
    END LOOP;
    CLOSE c_courses;
    
-- ========================================================
    -- FINAL SUMMARY
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('==================== SUMMARY ====================' );
    DBMS_OUTPUT.PUT_LINE( 'Courses Processed: ' || v_courses_processed );
IF v_highest_average >= 0 THEN
DBMS_OUTPUT.PUT_LINE( 'Highest Average Course: ' || v_highest_course ||' (' ||
            TO_CHAR(v_highest_average, '990.0') ||')' );
    ELSE
DBMS_OUTPUT.PUT_LINE( 'Highest Average Course: No graded results' );
    END IF;
DBMS_OUTPUT.PUT_LINE( 'Total Below-Average Students Found: ' || v_total_below_average);
    DBMS_OUTPUT.PUT_LINE( '============================================================');
EXCEPTION
 WHEN OTHERS THEN
 IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;
 RAISE;
END;
/

