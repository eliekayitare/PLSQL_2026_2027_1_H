SET SERVEROUTPUT ON;

-- ===========================================
-- TASK A1(a): Department overview
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
-- LEFT JOIN keeps departments with no employees (counts/sums become 0 via NVL).
-- Course count uses a correlated subquery so it is NOT multiplied by the employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)                 AS num_employees,
       NVL(SUM(e.salary), 0)                AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)      AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY NVL(SUM(e.salary), 0) DESC;

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
-- HAVING filters on the aggregated salary bill compared with the department budget.
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_course_name  VARCHAR2(100) := 'Database Management Systems';
  v_credits      NUMBER(1)     := 4;
  v_sem_start    DATE          := DATE '2024-09-01';
  v_heavy        BOOLEAN;
BEGIN
  -- Boolean is TRUE when credits >= 3
  v_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_sem_start, 'DD-MON-YY'));
  -- PUT_LINE cannot print a BOOLEAN, so convert it to text with CASE
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_name     courses.course_name%TYPE;
  v_instr    courses.instructor%TYPE;
  v_credits  courses.credits%TYPE;
  v_max      courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_credits, v_max
  FROM   courses
  WHERE  course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_emp    employees%ROWTYPE;
  v_years  NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

  -- Complete years = whole years between hire date and today
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete Years of Service: ' || v_years);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_emp      employees%ROWTYPE;
  v_total    NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);

  -- Exactly one branch runs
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
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_total, '999,999,999.99'));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_name      courses.course_name%TYPE;
  v_max       courses.max_students%TYPE;
  v_enrolled  NUMBER;
  v_status    VARCHAR2(50);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
  FROM   courses WHERE course_id = 103;

  SELECT COUNT(*) INTO v_enrolled
  FROM   enrollments WHERE course_id = 103;

  -- Ordered from the lowest occupancy to the highest
  IF v_enrolled < v_max * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_max THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_stu  students%ROWTYPE;
  v_age  NUMBER;
BEGIN
  SELECT * INTO v_stu FROM students WHERE student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_stu.first_name || ' ' || v_stu.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- Separate IF for the cohort note
  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion (searched CASE)
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_score     enrollments.score%TYPE;
  v_stored    enrollments.grade%TYPE;
  v_computed  VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM   enrollments WHERE enrollment_id = 5;

  v_computed := CASE
                  WHEN v_score IS NULL THEN 'Not yet graded'
                  WHEN v_score >= 90   THEN 'A'
                  WHEN v_score >= 80   THEN 'B'
                  WHEN v_score >= 70   THEN 'C'
                  WHEN v_score >= 60   THEN 'D'
                  ELSE 'F'
                END;

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Stored grade: ' || NVL(v_stored, 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);

  IF v_stored = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                         ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes (simple CASE)
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_dept      departments%ROWTYPE;
  v_building  VARCHAR2(50);
BEGIN
  SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';

  -- Simple CASE: compares one expression against several values
  v_building := CASE v_dept.department_name
                  WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
                  WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
                  WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
                  WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
                  WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
                  ELSE 'BLD-GN | General Wing'
                END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999,999'));
  -- CASE expression directly inside PUT_LINE
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE 'Underfunded'
    END);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_emp         employees%ROWTYPE;
  v_rank        NUMBER;
  v_rank_title  VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

  -- Searched CASE: each WHEN is its own boolean condition (needed for LIKE)
  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank := 3; v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
      v_rank := 4; v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
      v_rank := 5; v_rank_title := 'Administrative Staff';
    ELSE
      v_rank := 6; v_rank_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999,999'));

  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  c_fee_per_credit  CONSTANT NUMBER := 150000;
  v_course_id       courses.course_id%TYPE := 101;
  v_name            courses.course_name%TYPE;
  v_credits         courses.credits%TYPE;
  v_total_credits   NUMBER := 0;
  v_total_tuition   NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses WHERE course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_credits * c_fee_per_credit;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
                         v_total_credits || ' credits | RWF ' ||
                         TO_CHAR(v_total_tuition, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;   -- stop once 15 credits are reached
    v_course_id := v_course_id + 1;    -- next course in course_id order
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                       TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_rec        c_cs%ROWTYPE;
  v_count      NUMBER := 0;
  v_total      NUMBER := 0;
  v_high       NUMBER := 0;
  v_low        NUMBER := 0;
  v_top_name   VARCHAR2(101);
  v_top_sal    NUMBER := -1;
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_rec;
  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_rec.salary;
    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;
    IF v_rec.salary > v_top_sal THEN
      v_top_sal  := v_rec.salary;
      v_top_name := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;
    FETCH c_cs INTO v_rec;   -- fetch next row so the loop condition is re-evaluated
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
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_name      VARCHAR2(101);
  v_gpa       students.gpa%TYPE;
  v_enr       NUMBER;
  v_label     VARCHAR2(20);
  v_load      VARCHAR2(20);
  v_printed   NUMBER := 0;
  v_summa     NUMBER := 0;
  v_magna     NUMBER := 0;
  v_cum       NUMBER := 0;
  v_satis     NUMBER := 0;
  v_prob      NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    SELECT first_name || ' ' || last_name, gpa
    INTO   v_name, v_gpa
    FROM   students WHERE student_id = i;

    SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

    v_label := CASE
                 WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                 WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                 WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                 WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                 ELSE 'Probation'
               END;

    v_load := CASE
                WHEN v_enr <= 1 THEN 'Under-enrolled'
                WHEN v_enr <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
              END;

    -- Tally per label
    CASE v_label
      WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
      WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
      WHEN 'Cum Laude'       THEN v_cum   := v_cum   + 1;
      WHEN 'Satisfactory'    THEN v_satis := v_satis + 1;
      ELSE                        v_prob  := v_prob  + 1;
    END CASE;

    v_printed := v_printed + 1;
    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || TO_CHAR(v_gpa, 'FM0.00') ||
                         ' | ' || v_label || ' | ' || v_load);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satis);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || v_prob);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report (employee_id 5)
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
DECLARE
  v_emp         employees%ROWTYPE;
  v_years       NUMBER;
  v_status      VARCHAR2(20);
  v_grade       NUMBER;
  v_raise       VARCHAR2(30);
  v_proposed    VARCHAR2(20);
  v_colleagues  NUMBER := 0;
  v_max_sal     NUMBER;
  v_earn_more   NUMBER := 0;
BEGIN
  -- Step 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_status := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_status := 'Confirmed';
  ELSE
    v_status := 'Senior Staff';
  END IF;

  -- Step 2: Salary analysis
  -- Pay grade ranges (my design):
  --   Grade 1: below 50,000   Grade 2: 50,000 - 64,999   Grade 3: 65,000 - 79,999
  --   Grade 4: 80,000 - 94,999   Grade 5: 95,000 and above
  v_grade := CASE
               WHEN v_emp.salary < 50000 THEN 1
               WHEN v_emp.salary < 65000 THEN 2
               WHEN v_emp.salary < 80000 THEN 3
               WHEN v_emp.salary < 95000 THEN 4
               ELSE 5
             END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;

  -- Step 3: Department summary with a FOR loop (cursor FOR loop over colleagues)
  v_max_sal := v_emp.salary;   -- department maximum includes Tom himself
  FOR r IN (SELECT salary FROM employees
            WHERE  department = v_emp.department
            AND    employee_id <> v_emp.employee_id) LOOP
    v_colleagues := v_colleagues + 1;
    IF r.salary > v_max_sal THEN v_max_sal := r.salary; END IF;
    IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
  END LOOP;

  -- Step 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                       ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: Plain SQL equivalent of the E2 report
-- Student: [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
-- Conditional COUNT replaces the IF counters; KEEP (DENSE_RANK FIRST) picks the top earner's name.
SELECT COUNT(*)                                            AS total_employees,
       SUM(salary)                                         AS total_salary_bill,
       ROUND(AVG(salary), 2)                               AS avg_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END)          AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END)          AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC)      AS highest_paid_name,
       MAX(salary)                                         AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';