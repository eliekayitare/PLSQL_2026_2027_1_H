-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION D: CASE STATEMENTS
-- Run one PL/SQL block at a time (SET SERVEROUTPUT ON first); comments are kept between blocks.

SET SERVEROUTPUT ON;

-- ===========================================
-- TASK D1. SCORE TO GRADE CONVERSION
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch score and stored grade of enrollment 5; searched CASE converts score to A/B/C/D/F or Not
--          yet graded; compare and print the requested match message.
-- Expected output: If sample enrollment 5 exists with score 90.5 and grade A: Grade match: YES. Supplied screenshot
--          says No enrollment found with enrollment_id 5.

-- Purpose: SQL/PLSQL solution for D1. Score to grade conversion.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_enrollment_id enrollments.enrollment_id%TYPE := 5;
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = v_enrollment_id;

    v_computed_grade := CASE
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;

    IF v_score IS NOT NULL AND v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') ||
                             ', computed ' || v_computed_grade || ')');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found with enrollment_id 5.');
END;
/

-- ===========================================
-- TASK D2. DEPARTMENT BUILDING CODES AND BUDGET STATUS
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch Computer Science department. Simple CASE maps its name to a building code; CASE expression
--          assigns budget status.
-- Expected output: Supplied output: Computer Science; Building A - Floor 3; BLD-CS | ICT Wing; Well Funded.

-- Purpose: SQL/PLSQL solution for D2. Department building codes and budget status.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_department_name departments.department_name%TYPE := 'Computer Science';
    v_location departments.location%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT department_name, location, budget
    INTO v_department_name, v_location, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code := CASE v_department_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
        WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    END;

    v_budget_status := CASE
        WHEN v_budget > 600000 THEN 'Well Funded'
        WHEN v_budget >= 400000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Location: ' || v_location);
    DBMS_OUTPUT.PUT_LINE('Building code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget status: ' || v_budget_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Computer Science department was not found.');
END;
/

-- ===========================================
-- TASK D3. JOB TITLE RANK AND PROMOTION ELIGIBILITY
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Fetch employee 14; searched CASE maps job title to rank number/title, print details, then test
--          promotion eligibility (rank <= 2 and salary < 100,000).
-- Expected output: Supplied output: Nina Professor; Assistant Professor; rank 3 Junior Academic; salary $88,000;
--          Not eligible for promotion yet.

-- Purpose: SQL/PLSQL solution for D3. Job title rank and promotion eligibility.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_employee_id employees.employee_id%TYPE := 14;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank_number NUMBER;
    v_rank_title VARCHAR2(30);
BEGIN
    SELECT first_name, last_name, job_title, salary
    INTO v_first_name, v_last_name, v_job_title, v_salary
    FROM employees
    WHERE employee_id = v_employee_id;

    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';
        WHEN INSTR(v_job_title, 'Developer') > 0 OR INSTR(v_job_title, 'Engineer') > 0 THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';
        WHEN INSTR(v_job_title, 'Admin') > 0 OR INSTR(v_job_title, 'Coordinator') > 0 THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Job title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_salary, 'FM$999,999,990.00'));

    IF v_rank_number <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 14.');
END;
/
