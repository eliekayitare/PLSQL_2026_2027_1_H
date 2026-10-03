-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION C: CONDITIONAL LOGIC
-- Run one PL/SQL block at a time (SET SERVEROUTPUT ON first); comments are kept between blocks.

SET SERVEROUTPUT ON;

-- ===========================================
-- TASK C1. EMPLOYEE COMMISSION CHECKER
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee 1 and use IF/ELSIF/ELSE for the commission/salary message; print salary plus
--          commission earnings.
-- Expected output: Supplied output: High-value manager with commission; Total potential earnings: $89,250.00.

-- Purpose: SQL/PLSQL solution for C1. Employee commission checker.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee_id employees.employee_id%TYPE := 1;
    v_salary employees.salary%TYPE;
    v_commission_pct employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission_pct
    FROM employees
    WHERE employee_id = v_employee_id;

    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || TO_CHAR(v_total_earnings, 'FM$999,999,990.00'));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 1.');
END;
/

-- ===========================================
-- TASK C2. COURSE AVAILABILITY CHECK
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch course 103 and count enrollments. Compare count with 50%, 80% and full capacity
--          thresholds; print course, capacity, count and status.
-- Expected output: Status is one of Open, plenty of seats available / Filling up, limited seats / Almost full,
--          enroll soon / FULL, enrollment closed. Supplied screenshot says No course found with course_id
--          103.

-- Purpose: SQL/PLSQL solution for C2. Course availability check.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_course_id courses.course_id%TYPE := 103;
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(50);
BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = v_course_id;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = v_course_id;

    IF v_enrolled >= v_max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSIF v_enrolled >= v_max_students * 0.5 THEN
        v_status := 'Filling up, limited seats';
    ELSE
        v_status := 'Open, plenty of seats available';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No course found with course_id 103.');
END;
/

-- ===========================================
-- TASK C3. STUDENT AGE CHECK
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch student 1020; calculate whole-year age; print the age category and a separate 2023 cohort
--          or Joined in [year] message.
-- Expected output: For sample Tom Clark data: age category is based on current age; enrollment date 2024 gives
--          Joined in 2024. Supplied screenshot says student_id 1020 was not found.

-- Purpose: SQL/PLSQL solution for C3. Student age check.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_student_id students.student_id%TYPE := 1020;
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age NUMBER;
BEGIN
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = v_student_id;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enrollment_date));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No student found with student_id 1020.');
END;
/
