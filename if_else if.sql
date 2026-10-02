SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ============================================================
-- SECTION C: IF / ELSIF / ELSE
-- ============================================================

-- C1
DECLARE
  v_emp   employees%ROWTYPE;
  v_total NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;

  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;

  v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_total, 'FM999,999,999.99'));
END;
/

-- C2
DECLARE
  v_name     courses.course_name%TYPE;
  v_max      courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
    FROM courses WHERE course_id = 103;
  SELECT COUNT(*) INTO v_enrolled
    FROM enrollments WHERE course_id = 103;

  IF v_enrolled >= v_max THEN
    v_status := 'FULL, enrollment closed';
  ELSIF v_enrolled < v_max * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSE
    v_status := 'Almost full, enroll soon';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course:     ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Capacity:   ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Enrolled:   ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status:     ' || v_status);
END;
/

-- C3
DECLARE
  v_stu  students%ROWTYPE;
  v_age  NUMBER;
BEGIN
  SELECT * INTO v_stu FROM students WHERE student_id = 1020;
  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE(v_stu.first_name || ' ' || v_stu.last_name || ', age ' || v_age);
  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/