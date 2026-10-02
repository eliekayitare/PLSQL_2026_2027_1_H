SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ============================================================
-- SECTION E: LOOPS
-- ============================================================

-- E1 Basic LOOP
DECLARE
  c_rate          CONSTANT NUMBER := 150000;
  v_course_id     courses.course_id%TYPE := 101;
  v_name          courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;
  v_total_fee     NUMBER := 0;
BEGIN
  LOOP
    BEGIN
      SELECT course_name, credits INTO v_name, v_credits
        FROM courses WHERE course_id = v_course_id;

      v_total_credits := v_total_credits + v_credits;
      v_total_fee     := v_total_credits * c_rate;
      DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
        v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;  -- gap in course_id numbering: skip
    END;
    EXIT WHEN v_total_credits >= 15 OR v_course_id > 1000;  -- safety stop
    v_course_id := v_course_id + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' ||
                       TO_CHAR(v_total_fee, 'FM999,999,999'));
  IF v_total_credits > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                         TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
  END IF;
END;
/

-- E2 WHILE loop with explicit cursor
DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
      FROM employees
     WHERE department = 'Computer Science';
  v_fn      employees.first_name%TYPE;
  v_ln      employees.last_name%TYPE;
  v_sal     employees.salary%TYPE;
  v_count   NUMBER := 0;
  v_total   NUMBER := 0;
  v_high    NUMBER := 0;
  v_low     NUMBER := 0;
  v_max_sal NUMBER := -1;
  v_max_nm  VARCHAR2(100);
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_fn, v_ln, v_sal;
  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_sal;
    IF v_sal > 75000 THEN v_high := v_high + 1; END IF;
    IF v_sal < 65000 THEN v_low  := v_low  + 1; END IF;
    IF v_sal > v_max_sal THEN
      v_max_sal := v_sal;
      v_max_nm  := v_fn || ' ' || v_ln;
    END IF;
    FETCH c_cs INTO v_fn, v_ln, v_sal;
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
  END IF;
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_nm || ' - RWF ' || TO_CHAR(v_max_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- E3 FOR loop
DECLARE
  v_name    VARCHAR2(100);
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_perf    VARCHAR2(20);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  n_summa NUMBER := 0; n_magna NUMBER := 0; n_cum NUMBER := 0;
  n_sat   NUMBER := 0; n_prob  NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    BEGIN
      SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM students WHERE student_id = i;
      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

      v_perf := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                     WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                     WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                     WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                     ELSE 'Probation' END;
      v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                     WHEN v_enr <= 3 THEN 'Normal Load'
                     ELSE 'Full Load' END;

      CASE v_perf
        WHEN 'Summa Cum Laude' THEN n_summa := n_summa + 1;
        WHEN 'Magna Cum Laude' THEN n_magna := n_magna + 1;
        WHEN 'Cum Laude'       THEN n_cum   := n_cum + 1;
        WHEN 'Satisfactory'    THEN n_sat   := n_sat + 1;
        ELSE                        n_prob  := n_prob + 1;
      END CASE;

      v_printed := v_printed + 1;
      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || RPAD(v_name, 16) ||
        '| GPA:' || TO_CHAR(v_gpa, 'FM0.0#') || ' | ' || RPAD(v_perf, 18) || '| ' || v_load);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | not found');
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude:       ' || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory:    ' || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation:       ' || n_prob);
END;
/