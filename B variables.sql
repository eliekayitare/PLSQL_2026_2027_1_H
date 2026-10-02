SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ============================================================
-- SECTION B: VARIABLES, %TYPE, %ROWTYPE, DBMS_OUTPUT
-- ============================================================

-- B1
DECLARE
  v_course_name VARCHAR2(100) := 'Database Management Systems';
  v_credits     NUMBER(1)     := 4;
  v_start_date  DATE          := DATE '2024-09-01';
  v_heavy       BOOLEAN;
BEGIN
  v_heavy := (v_credits >= 3);
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- B2
DECLARE
  v_name     courses.course_name%TYPE;
  v_instr    courses.instructor%TYPE;
  v_credits  courses.credits%TYPE;
  v_max      courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instr, v_credits, v_max
    FROM courses
   WHERE course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course:       ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor:   ' || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits:      ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);
  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- B3
DECLARE
  v_emp   employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name:       ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary:     RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year:  ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete years of service: ' || v_years);
END;
/