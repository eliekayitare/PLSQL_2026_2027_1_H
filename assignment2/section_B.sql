-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION B: PL/SQL BASICS
-- Run one PL/SQL block at a time; comments are kept between blocks, not inside code.

-- ===========================================
-- TASK B1. DECLARE VARIABLES AND PRINT THEIR VALUES
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Declare a course name, NUMBER(1) credits, date DATE '2024-09-01', and BOOLEAN (credits >= 3);
--          print all four, converting Boolean to text.
-- Expected output: Expected DBMS_OUTPUT: Course: Database Management Systems; Credits: 4; Semester Start:
--          01-SEP-24; Heavy Course: TRUE.

-- Purpose: SQL/PLSQL solution for B1. Declare variables and print their values.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits     NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
BEGIN
    v_heavy_course := v_credits >= 3;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-RR'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' ||
        CASE WHEN v_heavy_course THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2. FETCH COURSE 110 WITH `%TYPE` VARIABLES
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use SELECT INTO and %TYPE variables to fetch course 110's name, instructor, credits and
--          max_students. Print the details and a limited-seats message when capacity <= 25.
-- Expected output: If present: Machine Learning, Dr. Thomas, 4 credits, capacity 20, then Limited seats available!
--          Supplied screenshot instead says No course found with course_id 110.

-- Purpose: SQL/PLSQL solution for B2. Fetch course 110 with `%TYPE` variables.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No course found with course_id 110.');
END;
/

-- ===========================================
-- TASK B3. FETCH EMPLOYEE 22 WITH `%ROWTYPE`
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee_id 22 into employees%ROWTYPE; print name, department, salary, hire year and
--          complete years worked.
-- Expected output: Supplied output: Amy Professor; Computer Science; RWF 102,000; hire year 2014; 12 complete years
--          (the tenure value changes over time).

-- Purpose: SQL/PLSQL solution for B3. Fetch employee 22 with `%ROWTYPE`.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_employee.salary, 'FM$999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Hire year: ' || EXTRACT(YEAR FROM v_employee.hire_date));

    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Complete years worked: ' || v_years_worked);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 22.');
END;
/
