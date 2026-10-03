--SECTION A: SQL Recap
--A1

--(a) Joined both employees and courses to departments, no reapting 
--employees and also counts and salary total would be inflated
SELECT d.department_name, d.location, COUNT(e.employee_id) AS num_employees, NVL(SUM(e.salary), 0) AS total_salary, NVL(ROUND(AVG(e.salary), 2), 0)  AS avg_salary,
(SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary DESC;

--(b)With the use of group by we selected from departments the total salary
--greater than their budget and we will use having to fulfil the condition, and
--lastly the column of the salary minus the budget
SELECT d.department_name, d.budget,SUM(e.salary) AS total_salary, SUM(e.salary) - d.budget AS over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

--Section B: Variables, %TYPE, %ROWTYPE, DBMS_OUTPUT
--B1
--A block with 4 variables and course name, using declare to create variables and also CASE 
--converts TRUE/FALSE into 'TRUE' / 'FALSE', and TO-CHAR which also concerts the date
SET SERVEROUTPUT ON;
DECLARE
  v_course_name    VARCHAR2(100);
  v_credits        NUMBER(1) := 4;
  v_semester_start DATE := DATE '2024-09-01';
  v_is_heavy       BOOLEAN;
BEGIN
  -- Take a real course name from the table
  SELECT course_name INTO v_course_name
  FROM   courses
  WHERE  course_name = 'Database Management Systems';

  -- Heavy course = 3 credits or more
  v_is_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: '         || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: '   ||
      CASE WHEN v_is_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

--B2 We use %TYPE which gave the variables same datatype as the desired or the selected
--column, meaning that even if we change the code it will still work, if which
-- helps in implementing the conditions you want to meet

DECLARE
  v_name   courses.course_name%TYPE;
  v_instr  courses.instructor%TYPE;
  v_credit courses.credits%TYPE;
  v_max    courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_credit, v_max
  FROM   courses
  WHERE  course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_credit);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- (B3). As the Qn says withe use of %ROWTYPE which is shaped like a whole row which helps you read every column,
--MONTHS_BETWEEN which helped implement the months from the hire date to today,
DECLARE
  v_emp   employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp
  FROM   employees
  WHERE  employee_id = 22;

  -- Complete years = months worked / 12, cut off at the whole number
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary);
  END;
  /
  
--Section C: IF / ELSIF / ELSE
--(C1). IF/ELSEIF check the condition from to bottom, which Replaces a missing commission with
--0 so the output doesn’t become a Null
  
  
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

--(C2). This focuses on getting 103 as a specific course and students enrolled in it, 
--deciding status with use of if and variables to get results

DECLARE
  v_course   courses%ROWTYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT * INTO v_course FROM courses WHERE course_id = 103;

  SELECT COUNT(*) INTO v_enrolled
  FROM   enrollments
  WHERE  course_id = 103;

  IF v_enrolled < v_course.max_students * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_course.max_students * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_course.max_students THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '             || v_course.course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: '   || v_course.max_students);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '             || v_status);
END;
/
--(C3).Chooses student with 1020 and as we had used before the months lived since birth
--and IF helps implement the conditions that should be met regarding the age
-- and also about the enrollment year
DECLARE
  v_student students%ROWTYPE;
  v_age     NUMBER;
  v_year    NUMBER;
BEGIN
  SELECT * INTO v_student FROM students WHERE student_id = 1020;

  v_age  := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);
  v_year := EXTRACT(YEAR FROM v_student.enrollment_date);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_student.first_name || ' ' || v_student.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- Separate IF: independent of the age check above
  IF v_year = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
  END IF;
END;
/

--(C3) With the use of subqueries we select the courses and also matching rows
--in enrollemnts and using if conditions to fulfil the checks and using the variable
--variable, v_status and print all together the details gathered 

--Section D: CASE
--(D1). Using CASE, each when holding a condition and the first one to fulfil
-- it is implemented, Since NULL score woud fails all, it goes away first.

DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM   enrollments
  WHERE  enrollment_id = 5;

  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE                      v_computed := 'F';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'N/A'));
  IF v_computed = v_stored THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
  END IF;
END;
/

--(D2). Select a specific row, with simple case matched it against the opstions 
-- we had choose or the conditions to meet, so this was implemented using the simple case.

DECLARE
  v_dept departments%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept
  FROM   departments
  WHERE  department_name = 'Computer Science';

  -- Simple CASE: compares ONE value against a list of options
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_code := 'BLD-GN | General Wing';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: '   || v_code);
  -- CASE expression: produces a value inside the PUT_LINE
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
      CASE WHEN v_dept.budget > 600000  THEN 'Well Funded'
           WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
           ELSE                              'Underfunded'
      END);
END;
/

--(D4).Again we are to select specific employee with use of CASE, and LIKE to 
--meet the search of the word "DEVELOPER", and also branch setting two variable a
--all at once, and also ranking which number is the highest or lowest by use of IF

DECLARE
  v_emp        employees%ROWTYPE;
  v_rank       NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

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
  DBMS_OUTPUT.PUT_LINE('Rank: '      || v_rank || ' (' || v_rank_title || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));

  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

--Section E: Loops
--(E1).With the use of loops we added courses and it had to be ordered and had to
--exit the loop when it hit 15 credits,we fetched the courses,credit, tuition and 
--then move to the next id.

DECLARE
  c_fee           CONSTANT NUMBER := 150000;   -- RWF per credit
  v_course_id     courses.course_id%TYPE := 101;
  v_name          courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;
  v_total_fee     NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses
    WHERE  course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
        v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;   -- stop condition
    v_course_id := v_course_id + 1;    -- move to the next course
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' ||
      TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
      TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
END;
/

--(E2).We were told to use a cursor in the question, which works loke a pointer
--going down through the query, where as FETCH moves to the next row and 
--FOUND is always true as long as the last fetch got a row, so it was false the loop had 
--to end
DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_rec      c_cs%ROWTYPE;
  v_count    NUMBER := 0;
  v_total    NUMBER := 0;
  v_high     NUMBER := 0;
  v_low      NUMBER := 0;
  v_max_sal  NUMBER := -1;
  v_max_name VARCHAR2(100);
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_rec;                 -- read the first row

  WHILE c_cs%FOUND LOOP                  -- keep going while a row was found
    v_count := v_count + 1;
    v_total := v_total + v_rec.salary;

    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;

    IF v_rec.salary > v_max_sal THEN     -- new highest paid
      v_max_sal  := v_rec.salary;
      v_max_name := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;

    FETCH c_cs INTO v_rec;               -- read the next row
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: '   || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '    || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '   || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '    || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
--(E3).We used a counter with autotically runned the query, and inside the query we
-- fetched the students and count their enrollments the counters help us go through
--each student one by one, also used the CASE to turn (GPA and Enrollments) into labels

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
  FOR i IN 1001..1010 LOOP
    SELECT first_name || ' ' || last_name, gpa
    INTO   v_name, v_gpa
    FROM   students
    WHERE  student_id = i;

    SELECT COUNT(*) INTO v_enr
    FROM   enrollments
    WHERE  student_id = i;

    v_perf := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                   WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                   WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                   WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                   ELSE                   'Probation' END;

    v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                   WHEN v_enr <= 3 THEN 'Normal Load'
                   ELSE                 'Full Load' END;

    -- Count each performance label
    CASE v_perf
      WHEN 'Summa Cum Laude' THEN n_summa := n_summa + 1;
      WHEN 'Magna Cum Laude' THEN n_magna := n_magna + 1;
      WHEN 'Cum Laude'       THEN n_cum   := n_cum   + 1;
      WHEN 'Satisfactory'    THEN n_sat   := n_sat   + 1;
      ELSE                        n_prob  := n_prob  + 1;
    END CASE;

    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || RPAD(v_name, 16) ||
        '| GPA:' || v_gpa || ' | ' || RPAD(v_perf, 19) || '| ' || v_load);
    v_printed := v_printed + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || n_prob);
END;
/


--Section F: Combined Challenge

--(F1)We selected all data about Tom(5) and then got number of years by counting
--months since hire date /12 and the picked the labe with IF/ELSIF, Using CASE we wre able
--to check the salary and also categorise it and also giving a raise by *10 if
--it met the desired condition, using for loop we searce=hed for those who earn more than Tom,
--Soory Sir the explanation was too long since the question is also too long and also i had to
--provide the comments as the question strictly said.

DECLARE
  -- One variable that holds Tom's whole row (all his columns)
  v_emp          employees%ROWTYPE;

  -- Step 1: profile
  v_years        NUMBER;           -- years of service, e.g. 7.05
  v_service      VARCHAR2(20);     -- Probationary / Confirmed / Senior Staff

  -- Step 2: salary analysis
  v_grade        NUMBER;           -- pay grade from 1 to 5
  v_raise_status VARCHAR2(30);     -- 'Raise recommended' or 'No raise due'
  v_proposed     NUMBER;           -- proposed new salary

  -- Step 3: department summary (counters start at 0)
  v_colleagues   NUMBER := 0;                   -- colleagues, not counting Tom
  v_max_sal      employees.salary%TYPE := 0;    -- highest salary in the department
  v_earn_more    NUMBER := 0;                   -- colleagues who earn more than Tom
BEGIN
  ------------------------------------------------------------
  -- STEP 1: PROFILE
  ------------------------------------------------------------
  -- Load Tom's full row into v_emp
  SELECT * INTO v_emp
  FROM   employees
  WHERE  employee_id = 5;

  -- Years of service = months between hire date and today, divided by 12
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  -- Classify the years of service
  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service := 'Confirmed';
  ELSE
    v_service := 'Senior Staff';
  END IF;

  ------------------------------------------------------------
  -- STEP 2: SALARY ANALYSIS
  CASE
    WHEN v_emp.salary < 50000 THEN v_grade := 1;
    WHEN v_emp.salary < 65000 THEN v_grade := 2;
    WHEN v_emp.salary < 80000 THEN v_grade := 3;
    WHEN v_emp.salary < 95000 THEN v_grade := 4;
    ELSE                           v_grade := 5;
  END CASE;

  -- Raise rule: more than 3 years of service AND salary below 85,000
  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise_status := 'Raise recommended';
    v_proposed     := v_emp.salary * 1.10;   -- current salary plus 10%
  ELSE
    v_raise_status := 'No raise due';
    v_proposed     := v_emp.salary;          -- stays the same
  END IF;

  ------------------------------------------------------------
  -- STEP 3: DEPARTMENT SUMMARY
  ------------------------------------------------------------
  -- Visit every employee in Tom's department, one at a time.
  -- "r" is the current employee; Oracle creates it for us.
  FOR r IN (SELECT employee_id, salary
            FROM   employees
            WHERE  department = v_emp.department) LOOP

    -- Highest salary: check everyone, Tom included
    IF r.salary > v_max_sal THEN
      v_max_sal := r.salary;
    END IF;

    -- Colleagues: everyone except Tom himself
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;

      -- Does this colleague earn more than Tom?
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;

  END LOOP;

  ------------------------------------------------------------
  -- STEP 4: PRINT THE REPORT
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('   AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: '  || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                       ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--Section G: SQL

--G1
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';