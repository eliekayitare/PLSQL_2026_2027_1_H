SET SERVEROUTPUT ON;

-- ============================================================================
-- TASK A1(a): Department Summary Report
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I used LEFT JOIN so departments with no employees still show up.
-- The course count is a subquery, because joining courses too would repeat the employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)                 AS number_of_employees,
       NVL(SUM(e.salary), 0)                AS total_salary,
       NVL(ROUND(AVG(e.salary), 2), 0)      AS salary_average,
       (SELECT COUNT(c.course_id)
        FROM courses c
        WHERE c.department = d.department_name) AS number_of_courses
FROM departments d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.location, d.department_name
ORDER BY SUM(e.salary) DESC;


-- ============================================================================
-- TASK A1(b): Financial Budget Violations
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I group by department and use HAVING, since the salary total only exists after grouping.
-- Total minus budget gives the amount over.
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bil,
       (SUM(e.salary) - d.budget) AS amount_over_the_budget
FROM employees e
JOIN departments d ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-- ============================================================================
-- TASK B1: Simple Variables and Terminal Output
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- PUT_LINE can't print a BOOLEAN, so I check it with an IF and save it as text first.
DECLARE
  v_course_name  VARCHAR2(200) := 'Database Management Systems';
  v_credits      NUMBER(1)     := 4;
  v_date         DATE          := DATE '2024-09-01';
  v_heavy_course BOOLEAN;
  v_heavy_text   VARCHAR2(7);
BEGIN
  IF v_credits >= 3 THEN
    v_heavy_course := TRUE;
  ELSE 
    v_heavy_course := FALSE;
  END IF;

  IF v_heavy_course THEN 
    v_heavy_text := 'True';
  ELSE 
    v_heavy_text := 'False';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester start: ' || TO_CHAR(v_date, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy course: ' || v_heavy_text);
END;
/


-- ============================================================================
-- TASK B2: Querying Data Into %TYPE Anchors
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I used %TYPE for every variable so they copy the column types, then SELECT INTO to get the course.
-- One IF checks the 25 seats limit.
DECLARE 
  v_course_id    courses.course_id%TYPE := 110;
  v_course_name  courses.course_name%TYPE;
  v_instructor   courses.instructor%TYPE;
  v_credits      courses.credits%TYPE;
  v_max_students courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students 
  INTO   v_course_name, v_instructor, v_credits, v_max_students
  FROM   courses 
  WHERE  course_id = v_course_id;

  DBMS_OUTPUT.PUT_LINE('Course name: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max students: ' || v_max_students);

  IF v_max_students <= 25 THEN 
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/


-- ============================================================================
-- TASK B3: Record Data Packaging via %ROWTYPE
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- %ROWTYPE holds the whole employee row, so I just call v_employee_rec.column.
-- Experience is current year minus hire year.
DECLARE
  v_employee_rec employees%ROWTYPE;
  v_experience   NUMBER;
BEGIN
  SELECT * 
  INTO   v_employee_rec
  FROM   employees
  WHERE  employee_id = 22;

  v_experience := EXTRACT(YEAR FROM SYSDATE) - EXTRACT(YEAR FROM v_employee_rec.hire_date);
  
  DBMS_OUTPUT.PUT_LINE('Name: ' || v_employee_rec.first_name || ' ' || v_employee_rec.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee_rec.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_employee_rec.salary, '999,999'));
  DBMS_OUTPUT.PUT_LINE('Experience she has: ' || v_experience || ' years');
END;
/


-- ============================================================================
-- TASK C1: Conditional Evaluation of Employee Compensation Plans
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I put the most specific IF conditions first so only one message prints.
-- NVL makes a NULL commission count as 0.
DECLARE
  v_first_name     employees.first_name%TYPE;
  v_last_name      employees.last_name%TYPE;
  v_commission_pct employees.commission_pct%TYPE;
  v_salary         employees.salary%TYPE;
  v_category       VARCHAR2(200);
  total_potential_earnings NUMBER;
BEGIN
  SELECT first_name, last_name, salary, commission_pct  
  INTO   v_first_name, v_last_name, v_salary, v_commission_pct 
  FROM   employees
  WHERE  employee_id = 1;

  IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
    v_category := 'High-value manager with commission';
  ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
    v_category := 'Manager with commission, standard tier';
  ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
    v_category := 'Senior employee, consider adding a commission incentive';
  ELSE
    v_category := 'Standard employee profile';
  END IF;

  total_potential_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));

  DBMS_OUTPUT.PUT_LINE('The name is: ' || v_first_name || ' ' || v_last_name);
  DBMS_OUTPUT.PUT_LINE('The category of the employee: ' || v_category);
  DBMS_OUTPUT.PUT_LINE('The total salary is: RWF ' || TO_CHAR(total_potential_earnings, '999,999'));
END;
/


-- ============================================================================
-- TASK C2: Tracking Course Registration Volumes
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I counted the enrolled students with COUNT and a LEFT JOIN instead of typing the number.
-- Then the IF/ELSIF checks the percentages from lowest to highest.
DECLARE
  v_course_name         courses.course_name%TYPE;
  v_enrolled            NUMBER;
  v_status_availability VARCHAR2(100);
  v_max_students        courses.max_students%TYPE;
  v_course_id           NUMBER := 103;
BEGIN
  SELECT c.course_name, COUNT(e.student_id), c.max_students 
  INTO   v_course_name, v_enrolled, v_max_students
  FROM   courses c
  LEFT JOIN enrollments e ON c.course_id = e.course_id
  WHERE  c.course_id = v_course_id
  GROUP BY c.course_name, c.max_students;

  IF v_enrolled < v_max_students * 0.5 THEN 
    v_status_availability := 'Open, plenty of seats available';
  ELSIF v_enrolled BETWEEN v_max_students * 0.5 AND v_max_students * 0.8 THEN
    v_status_availability := 'Filling up, limited seats';
  ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
    v_status_availability := 'Almost full, enroll soon';
  ELSE
    v_status_availability := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course_name: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('The maximum are: ' || v_max_students);
  DBMS_OUTPUT.PUT_LINE('Current enrolled are: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Availability status: ' || v_status_availability);
END;
/


-- ============================================================================
-- TASK C3: Personal Age and Cohort Classifications
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- TRUNC(MONTHS_BETWEEN / 12) gives the age in whole years.
-- The cohort note is a separate IF because it doesn't depend on the age.
DECLARE
  v_first_name     students.first_name%TYPE;
  v_last_name      students.last_name%TYPE;
  v_student_id     NUMBER := 1020;
  v_dob            students.date_of_birth%TYPE;
  v_age            NUMBER;
  v_age_msg        VARCHAR2(200);
  v_cohort_message VARCHAR2(200);
  v_enroll_date    students.enrollment_date%TYPE;
BEGIN
  SELECT first_name, last_name, date_of_birth, enrollment_date
  INTO   v_first_name, v_last_name, v_dob, v_enroll_date
  FROM   students
  WHERE  student_id = v_student_id;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

  IF v_age < 18 THEN
    v_age_msg := 'Minor student, parental consent required';
  ELSIF v_age BETWEEN 18 AND 25 THEN
    v_age_msg := 'Traditional student age';
  ELSE
    v_age_msg := 'Mature student, eligible for the evening program';
  END IF;

  IF EXTRACT(YEAR FROM v_enroll_date) = 2023 THEN
    v_cohort_message := 'First-year cohort (2023)';
  ELSE
    v_cohort_message := 'Joined in ' || EXTRACT(YEAR FROM v_enroll_date);
  END IF;

  DBMS_OUTPUT.PUT_LINE('Student name: ' || v_first_name || ' ' || v_last_name);
  DBMS_OUTPUT.PUT_LINE('Calculated age: ' || v_age);
  DBMS_OUTPUT.PUT_LINE('Age profile: ' || v_age_msg);
  DBMS_OUTPUT.PUT_LINE('Cohort note: ' || v_cohort_message);
END;
/


-- ============================================================================
-- TASK D1: Score to Letter Grade Conversion
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- A searched CASE lets me test score ranges. I check NULL first because NULL never matches a comparison.
-- Then an IF compares my grade with the stored one.
DECLARE
  v_enrollment_id enrollments.enrollment_id%TYPE := 5;
  v_score         enrollments.score%TYPE;
  v_stored_grade  enrollments.grade%TYPE;
  v_grade         VARCHAR2(20);
BEGIN
  SELECT score, grade 
  INTO   v_score, v_stored_grade
  FROM   enrollments
  WHERE  enrollment_id = v_enrollment_id;

  CASE
    WHEN v_score IS NULL THEN v_grade := 'Not yet graded';
    WHEN v_score >= 90   THEN v_grade := 'A';
    WHEN v_score >= 80   THEN v_grade := 'B';
    WHEN v_score >= 70   THEN v_grade := 'C';
    WHEN v_score >= 60   THEN v_grade := 'D';
    ELSE                      v_grade := 'F';
  END CASE;

  IF v_stored_grade = v_grade THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') ||
                         ', computed ' || v_grade || ')');
  END IF;
END;
/


-- ============================================================================
-- TASK D2: Department Building Codes and Budget Status
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- A simple CASE fits here because I only compare department_name with fixed values.
-- The budget status is a CASE expression inside PUT_LINE, so I didn't need an extra variable.
DECLARE
  v_department_name departments.department_name%TYPE;
  v_budget          departments.budget%TYPE;
  v_building_code   VARCHAR2(70);
BEGIN
  SELECT department_name, budget 
  INTO   v_department_name, v_budget
  FROM   departments
  WHERE  department_name = 'Computer Science';

  CASE v_department_name
    WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_building_code := 'BLD-GN | General Wing';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
  DBMS_OUTPUT.PUT_LINE('Building code: ' || v_building_code);
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
    CASE 
      WHEN v_budget > 600000  THEN 'Well Funded'
      WHEN v_budget >= 400000 THEN 'Adequately Funded'
      ELSE 'Underfunded'
    END);
END;
/


-- ============================================================================
-- TASK D3: Job Title Rank
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I needed a searched CASE because LIKE and OR don't work in a simple CASE.
-- Exact titles come first, then the LIKE ones. A separate IF checks the promotion.
DECLARE
  v_first_name employees.first_name%TYPE;
  v_last_name  employees.last_name%TYPE;
  v_job_title  employees.job_title%TYPE;
  v_salary     employees.salary%TYPE;
  v_rank       NUMBER;
  v_rank_title VARCHAR2(70);
BEGIN
  SELECT first_name, last_name, job_title, salary 
  INTO   v_first_name, v_last_name, v_job_title, v_salary
  FROM   employees
  WHERE  employee_id = 14;

  CASE 
    WHEN v_job_title = 'Full Professor' THEN
      v_rank_title := 'Senior Academic';
      v_rank := 1;
    WHEN v_job_title = 'Associate Professor' THEN
      v_rank_title := 'Mid Academic';
      v_rank := 2;
    WHEN v_job_title = 'Assistant Professor' THEN
      v_rank_title := 'Junior Academic';
      v_rank := 3;
    WHEN v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' THEN
      v_rank_title := 'Technical Staff';
      v_rank := 4;
    WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' THEN
      v_rank_title := 'Administrative Staff';
      v_rank := 5;
    ELSE
      v_rank_title := 'General Staff';
      v_rank := 6;
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee Name: ' || v_first_name || ' ' || v_last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
  DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank);
  DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_salary);

  IF v_rank <= 2 AND v_salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE 
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/


-- ============================================================================
-- TASK E1: Tuition Fee Calculator (Basic LOOP)
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- The LOOP adds one course at a time by increasing the course_id.
-- EXIT WHEN stops it at 15 credits, and the average is done after the loop.
DECLARE
  c_cost_per_credit CONSTANT NUMBER := 150000;
  v_current_id      courses.course_id%TYPE := 101;
  v_course_name     courses.course_name%TYPE;
  v_credits         courses.credits%TYPE;
  v_total_credits   NUMBER := 0;
  v_total_tuition   NUMBER := 0;
  v_average_cost    NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits 
    INTO   v_course_name, v_credits
    FROM   courses
    WHERE  course_id = v_current_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_tuition + (v_credits * c_cost_per_credit);

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ') | ' ||
                         'Total: ' || v_total_credits || ' credits | ' ||
                         'RWF ' || TRIM(TO_CHAR(v_credits * c_cost_per_credit, '999,999,999')));

    EXIT WHEN v_total_credits >= 15;

    v_current_id := v_current_id + 1;
  END LOOP;

  v_average_cost := v_total_tuition / v_total_credits;

  DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TRIM(TO_CHAR(v_total_tuition, '999,999,999')));
  DBMS_OUTPUT.PUT_LINE('Average Cost Per Credit: RWF ' || TRIM(TO_CHAR(v_average_cost, '999,999,999')));
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('Stopped: no more consecutive courses found in the table.');
END;
/


-- ============================================================================
-- TASK E2: Department Salary Report (WHILE Loop)
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I fetch once before the WHILE and again at the end of each pass, so the loop ends when no rows are left.
-- The average is only calculated if there is at least one employee.
DECLARE
  CURSOR c_emp IS 
    SELECT first_name, last_name, salary 
    FROM   employees 
    WHERE  department = 'Computer Science';

  v_emp_rec         c_emp%ROWTYPE;
  v_total_employees NUMBER := 0;
  v_total_salary    NUMBER := 0;
  v_high_earners    NUMBER := 0;
  v_low_earners     NUMBER := 0;
  v_avg_salary      NUMBER := 0;
  v_max_salary      NUMBER := -1;
  v_max_name        VARCHAR2(100);
BEGIN
  OPEN c_emp;
  FETCH c_emp INTO v_emp_rec;

  WHILE c_emp%FOUND LOOP
    v_total_employees := v_total_employees + 1;
    v_total_salary    := v_total_salary + v_emp_rec.salary;

    IF v_emp_rec.salary > 75000 THEN
      v_high_earners := v_high_earners + 1;
    ELSIF v_emp_rec.salary < 65000 THEN
      v_low_earners := v_low_earners + 1;
    END IF;

    IF v_emp_rec.salary > v_max_salary THEN
      v_max_salary := v_emp_rec.salary;
      v_max_name   := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
    END IF;

    FETCH c_emp INTO v_emp_rec;
  END LOOP;
  CLOSE c_emp;

  IF v_total_employees > 0 THEN
    v_avg_salary := v_total_salary / v_total_employees;
  END IF;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TRIM(TO_CHAR(v_total_salary, '999,999,999')));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TRIM(TO_CHAR(v_avg_salary, '999,999,999')));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: [' || v_max_name || '] - RWF ' || TRIM(TO_CHAR(v_max_salary, '999,999,999')));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/


-- ============================================================================
-- TASK E3: Academic Performance Table (FOR Loop)
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- The FOR loop runs one SELECT per student id. The SELECT has its own EXCEPTION block,
-- so a missing id is skipped and the loop keeps going.
DECLARE
  v_first_name     students.first_name%TYPE;
  v_last_name      students.last_name%TYPE;
  v_gpa            students.gpa%TYPE;
  v_enroll_count   NUMBER;
  v_perf_label     VARCHAR2(50);
  v_load_label     VARCHAR2(50);
  v_total_students NUMBER := 0;
  v_cnt_summa      NUMBER := 0;
  v_cnt_magna      NUMBER := 0;
  v_cnt_cum        NUMBER := 0;
  v_cnt_satisfy    NUMBER := 0;
  v_cnt_probation  NUMBER := 0;
BEGIN
  FOR i IN 1001..1010 LOOP
    BEGIN
      SELECT s.first_name, s.last_name, s.gpa, COUNT(e.enrollment_id)
      INTO   v_first_name, v_last_name, v_gpa, v_enroll_count
      FROM   students s
      LEFT JOIN enrollments e ON s.student_id = e.student_id
      WHERE  s.student_id = i
      GROUP BY s.first_name, s.last_name, s.gpa;

      CASE 
        WHEN v_gpa >= 3.9 THEN v_perf_label := 'Summa Cum Laude'; v_cnt_summa := v_cnt_summa + 1;
        WHEN v_gpa >= 3.7 THEN v_perf_label := 'Magna Cum Laude'; v_cnt_magna := v_cnt_magna + 1;
        WHEN v_gpa >= 3.5 THEN v_perf_label := 'Cum Laude';       v_cnt_cum := v_cnt_cum + 1;
        WHEN v_gpa >= 3.0 THEN v_perf_label := 'Satisfactory';    v_cnt_satisfy := v_cnt_satisfy + 1;
        ELSE                   v_perf_label := 'Probation';       v_cnt_probation := v_cnt_probation + 1;
      END CASE;

      CASE 
        WHEN v_enroll_count <= 1 THEN v_load_label := 'Under-enrolled';
        WHEN v_enroll_count <= 3 THEN v_load_label := 'Normal Load';
        ELSE                          v_load_label := 'Full Load';
      END CASE;

      v_total_students := v_total_students + 1;

      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || 
                           v_first_name || ' ' || v_last_name || ' | ' || 
                           'GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' || 
                           v_perf_label || ' | ' || v_load_label);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        NULL; 
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Total Students Printed: ' || v_total_students);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_cnt_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_cnt_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cnt_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_cnt_satisfy);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || v_cnt_probation);
END;
/


-- ============================================================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- I followed the four steps in order and kept Tom's row in a %ROWTYPE variable.
-- In the FOR loop Tom is skipped for the colleague counts but included for the highest salary.
-- Pay grade salary ranges I designed:
-- Grade 1: less than 50,000
-- Grade 2: 50,000 to 65,000
-- Grade 3: 65,001 to 80,000
-- Grade 4: 80,001 to 95,000
-- Grade 5: over 95,000
DECLARE
  v_tom             employees%ROWTYPE;
  v_years_service   NUMBER;
  v_service_status  VARCHAR2(30);
  v_pay_grade       NUMBER;
  v_raise_status    VARCHAR2(30);
  v_proposed_sal    NUMBER := 0;
  v_dept_colleagues NUMBER := 0;
  v_max_dept_salary NUMBER := 0;
  v_earning_more    NUMBER := 0;
BEGIN
  SELECT * 
  INTO   v_tom 
  FROM   employees 
  WHERE  employee_id = 5;

  v_years_service := MONTHS_BETWEEN(SYSDATE, v_tom.hire_date) / 12;

  IF v_years_service < 2 THEN
    v_service_status := 'Probationary';
  ELSIF v_years_service <= 5 THEN
    v_service_status := 'Confirmed';
  ELSE
    v_service_status := 'Senior Staff';
  END IF;

  CASE 
    WHEN v_tom.salary < 50000  THEN v_pay_grade := 1;
    WHEN v_tom.salary <= 65000 THEN v_pay_grade := 2;
    WHEN v_tom.salary <= 80000 THEN v_pay_grade := 3;
    WHEN v_tom.salary <= 95000 THEN v_pay_grade := 4;
    ELSE                            v_pay_grade := 5;
  END CASE;

  IF v_years_service > 3 AND v_tom.salary < 85000 THEN
    v_raise_status := 'Raise recommended';
    v_proposed_sal := v_tom.salary * 1.10;
  ELSE
    v_raise_status := 'No raise due';
    v_proposed_sal := v_tom.salary;
  END IF;

  FOR emp IN (SELECT employee_id, salary FROM employees WHERE department = v_tom.department) LOOP
    IF emp.employee_id <> v_tom.employee_id THEN
      v_dept_colleagues := v_dept_colleagues + 1;
      IF emp.salary > v_tom.salary THEN
        v_earning_more := v_earning_more + 1;
      END IF;
    END IF;

    IF emp.salary > v_max_dept_salary THEN
      v_max_dept_salary := emp.salary;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('     EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('     AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_tom.first_name || ' ' || v_tom.last_name || ' (ID: ' || v_tom.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_tom.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_tom.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_tom.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_tom.salary, '999,999')) || ' | Pay Grade: ' || v_pay_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_sal, '999,999')));
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_dept_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_max_dept_salary, '999,999')));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


-- ============================================================================
-- TASK G1: Plain SQL Version of the E2 Report
-- Student: Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================================
-- Aggregate functions give the E2 numbers in one query, with no loop.
-- KEEP (DENSE_RANK LAST) picks the name of the highest paid employee.
SELECT COUNT(*)                                       AS total_employees,
       SUM(salary)                                    AS total_salary_bill,
       ROUND(AVG(salary), 2)                          AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END)     AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END)     AS low_earners,
       MAX(first_name || ' ' || last_name) 
         KEEP (DENSE_RANK LAST ORDER BY salary)       AS highest_paid_employee,
       MAX(salary)                                    AS highest_paid_salary
FROM   employees
WHERE  department = 'Computer Science';
