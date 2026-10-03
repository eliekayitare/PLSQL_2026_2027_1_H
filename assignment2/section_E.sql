-- Nkurunziza Umberto Andy | Student ID: 29815
-- TASK 2 | SECTION E: LOOPS
-- Run one PL/SQL block at a time (SET SERVEROUTPUT ON first); comments are kept between blocks.

SET SERVEROUTPUT ON;

-- ===========================================
-- TASK E1. BASIC LOOP: TUITION FEE CALCULATOR
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Basic LOOP fetches courses by course_id from 101; add tuition at RWF 150,000 per credit until
--          total credits reach 15; print each addition, final total and average cost per credit.
-- Expected output: Supplied output reaches 17 credits after five courses; total RWF 2,550,000; average RWF 150,000
--          per credit.

-- Purpose: SQL/PLSQL solution for E1. Basic LOOP: tuition fee calculator.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    CURSOR c_courses IS
        SELECT course_name, credits
        FROM courses
        WHERE course_id >= 101
        ORDER BY course_id;

    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    v_added_courses NUMBER := 0;
    c_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course_name, v_credits;
        EXIT WHEN c_courses%NOTFOUND;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);
        v_added_courses := v_added_courses + 1;

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' ||
            v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999,990')
        );

        EXIT WHEN v_total_credits >= 15;
    END LOOP;
    CLOSE c_courses;

    IF v_total_credits > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999,990'));
        DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
            TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999,990'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('No courses were available to calculate tuition.');
    END IF;
END;
/

-- ===========================================
-- TASK E2. WHILE LOOP: COMPUTER SCIENCE SALARY REPORT
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: Use a WHILE loop to process Computer Science employees; total/count salaries, count salary
--          >75,000 and <65,000, and track highest-paid employee.
-- Expected output: Supplied output: 16 employees; salary bill RWF 1,147,000; average RWF 71,687.50; high earners 5;
--          low earners 4; Amy Professor - RWF 102,000.

-- Purpose: SQL/PLSQL solution for E2. WHILE loop: Computer Science salary report.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    CURSOR c_employees IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    TYPE t_employee_tab IS TABLE OF c_employees%ROWTYPE;
    v_employees t_employee_tab;
    v_total_salary NUMBER := 0;
    v_employee_count NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_salary employees.salary%TYPE := NULL;
    v_highest_name VARCHAR2(101);
    i PLS_INTEGER := 1;
BEGIN
    OPEN c_employees;
    FETCH c_employees BULK COLLECT INTO v_employees;
    CLOSE c_employees;

    WHILE i <= v_employees.COUNT LOOP
        v_employee_count := v_employee_count + 1;
        v_total_salary := v_total_salary + NVL(v_employees(i).salary, 0);

        IF v_employees(i).salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
        IF v_employees(i).salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
        IF v_highest_salary IS NULL OR v_employees(i).salary > v_highest_salary THEN
            v_highest_salary := v_employees(i).salary;
            v_highest_name := v_employees(i).first_name || ' ' || v_employees(i).last_name;
        END IF;

        i := i + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_employee_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, 'FM999,999,999,990'));
    IF v_employee_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' ||
            TO_CHAR(ROUND(v_total_salary / v_employee_count, 2), 'FM999,999,999,990.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    IF v_employee_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' ||
            TO_CHAR(v_highest_salary, 'FM999,999,999,990'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest Paid: None');
    END IF;
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3. NUMERIC FOR LOOP: ACADEMIC PERFORMANCE TABLE
-- Student: Nkurunziza Umberto Andy | ID: 29815
-- Question: FOR student IDs 1001-1010, fetch name/GPA and enrollment count; CASE labels performance and
--          course load; print one row each and totals by performance label.
-- Expected output: Expected format: ID:1001 | Alice Johnson | GPA:3.8 | Magna Cum Laude | [load]. Then rows for
--          1002-1010 and count per label. Supplied screenshot only shows ID 1010 not found and 0 printed;
--          it is partial and does not match the full loop output.

-- Purpose: SQL/PLSQL solution for E3. Numeric FOR loop: academic performance table.
-- The query/block below implements the requested filtering, joins, calculations, or control flow.
-- ===========================================
DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(20);
    v_students_printed NUMBER := 0;
    v_summa_count NUMBER := 0;
    v_magna_count NUMBER := 0;
    v_cum_count NUMBER := 0;
    v_satisfactory_count NUMBER := 0;
    v_probation_count NUMBER := 0;
BEGIN
    FOR student_id IN 1001..1010 LOOP
        BEGIN
            SELECT first_name, last_name, gpa
            INTO v_first_name, v_last_name, v_gpa
            FROM students
            WHERE students.student_id = student_id;

            SELECT COUNT(*)
            INTO v_enrollment_count
            FROM enrollments
            WHERE enrollments.student_id = student_id;

            v_performance := CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE 'Probation'
            END;

            v_course_load := CASE
                WHEN v_enrollment_count <= 1 THEN 'Under-enrolled'
                WHEN v_enrollment_count <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
            END;

            DBMS_OUTPUT.PUT_LINE(
                'ID:' || student_id || ' | ' || v_first_name || ' ' || v_last_name ||
                ' | GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' || v_performance ||
                ' | ' || v_course_load
            );
            v_students_printed := v_students_printed + 1;

            CASE v_performance
                WHEN 'Summa Cum Laude' THEN v_summa_count := v_summa_count + 1;
                WHEN 'Magna Cum Laude' THEN v_magna_count := v_magna_count + 1;
                WHEN 'Cum Laude' THEN v_cum_count := v_cum_count + 1;
                WHEN 'Satisfactory' THEN v_satisfactory_count := v_satisfactory_count + 1;
                ELSE v_probation_count := v_probation_count + 1;
            END CASE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('ID:' || student_id || ' | Student not found');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_students_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_count);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna_count);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum_count);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory_count);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation_count);
END;
/
