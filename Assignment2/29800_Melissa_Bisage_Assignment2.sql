-- ===========================================
-- TASK A1: Use of LEFT JOIN for employees
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

SELECT d.department_name,  d.location,  COUNT(e.employee_id)     AS num_employees,
       NVL(SUM(e.salary), 0)               AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)     AS avg_salary,
       (SELECT COUNT(*)  FROM courses c WHERE c.department = d.department_name) AS num_courses
  FROM departments d  LEFT JOIN employees e
         ON e.department = d.department_name  GROUP BY d.department_name, d.location
 ORDER BY total_salary_bill DESC;


-- ===========================================
-- TASK A2: Use of GROUP BY and HAVING
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================
SELECT d.department_name,
       d.budget,
       SUM(e.salary)              AS total_salary_bill,
       SUM(e.salary) - d.budget   AS over_budget
  FROM departments d
  JOIN employees e
    ON e.department = d.department_name
 GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget
 ORDER BY over_budget DESC;



-- ===========================================
-- TASK B1: Declartion of variables and displaying output
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================
  
set serveroutput on

Declare 

v_course VARCHAR2(100) :='Database Management Systems';
v_credits NUMBER(1) := 4;
v_start DATE  := DATE '2024-09-01';
-- the comparison returns TRUE/FALSE directly: heavy course if credits >= 3
v_heavy  BOOLEAN :=(v_credits >= 3);

begin

DBMS_OUTPUT.PUT_LINE('course: '|| v_course);
DBMS_OUTPUT.PUT_LINE('credits: '|| v_credits);
-- TO_CHAR converts the DATE to text in the chosen format
DBMS_OUTPUT.PUT_LINE('semester Start: '|| TO_CHAR(v_start, 'DD-MM-YY'));
DBMS_OUTPUT.PUT_LINE('Heavy course: '|| 
CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END); 
end;
/



-- ===========================================
-- TASK B2: Use of %type 
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

set serveroutput on

Declare 
-- %TYPE copies each column's data type, so the variables stay correct
v_course_name   courses.course_name%TYPE;
v_instructor  courses.instructor%TYPE;
v_credits  courses.credits%TYPE;
v_max    courses.max_students%TYPE;


begin
SELECT course_name , instructor , credits ,max_students INTO v_course_name ,v_instructor , v_credits , v_max
FROM courses WHERE course_id = 110;

DBMS_OUTPUT.PUT_LINE('course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('max students: ' || v_max);

IF v_max<= 25 THEN

DBMS_OUTPUT.PUT_LINE('Limited seats available!');
END IF;

end;
/

-- ===========================================
-- TASK B3: Declare variable with %ROWTYPE
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================


Set serveroutput on

Declare

v_emp   employees%rowtype;
v_years NUMBER;


Begin 

Select * INTO v_emp FROM employees WHERE employee_id = 22;
 v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
dbms_output.put_line('Name:' || v_emp.first_name || ' ' || v_emp.last_name );
dbms_output.put_line(' Department:' || v_emp.department);
dbms_output.put_line(' Salary:' || v_emp.salary);
dbms_output.put_line(' Hire Year:' || EXTRACT ( YEAR FROM v_emp.hire_date));
dbms_output.put_line(' Years at university: ' || v_years);
End;
/


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_salary          employees.salary%TYPE;
    v_commission_pct  employees.commission_pct%TYPE;
    v_total_earnings  NUMBER;
BEGIN
    -- Fetch employee_id 1 (John Manager)
    SELECT salary, commission_pct
      INTO v_salary, v_commission_pct
      FROM employees
     WHERE employee_id = 1;

    -- Print exactly one message
    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    -- Total potential earnings
    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || v_total_earnings);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Employee with ID 1 not found.');
END;
/

-- ===========================================
-- TASK C2: Course Availability  Check
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_max_students  courses.max_students%TYPE;
    v_enrolled      NUMBER;
    v_status        VARCHAR2(60);
BEGIN
    -- Fetch course 103
    SELECT course_name, max_students
      INTO v_course_name, v_max_students
      FROM courses
     WHERE course_id = 103;

    -- Count enrolled students
    SELECT COUNT(*)
      INTO v_enrolled
      FROM enrollments
     WHERE course_id = 103;

    -- Decide availability
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled >= v_max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        -- between 50% and 80% inclusive
        v_status := 'Filling up, limited seats';
    END IF;

    -- Print results
    DBMS_OUTPUT.PUT_LINE('Course name       : ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum capacity  : ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability      : ' || v_status);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course 103 not found.');
END;
/



-- ===========================================
-- TASK C3: Student Age Check
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_first_name       students.first_name%TYPE;
    v_last_name        students.last_name%TYPE;
    v_date_of_birth    students.date_of_birth%TYPE;
    v_enrollment_date  students.enrollment_date%TYPE;
    v_age              NUMBER;
    v_enroll_year      NUMBER;
BEGIN
    -- Fetch student 1020 (Tom Clark)
    SELECT first_name, last_name, date_of_birth, enrollment_date
      INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
      FROM students
     WHERE student_id = 1020;

    -- Age in whole years
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age    : ' || v_age);

    -- Age category
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    -- Enrollment cohort note (separate IF)
    v_enroll_year := EXTRACT(YEAR FROM v_enrollment_date);

    IF v_enroll_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Student with ID 1020 not found.');
END;
/


 ===========================================
-- TASK D1: Score to grade conversion
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================


SET SERVEROUTPUT ON;

DECLARE
    v_score          enrollments.score%TYPE;
    v_stored_grade   enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    -- Fetch score and stored grade for enrollment 5
    SELECT score, grade
      INTO v_score, v_stored_grade
      FROM enrollments
     WHERE enrollment_id = 5;

    -- Searched CASE: convert score to letter grade
    CASE
        WHEN v_score IS NULL THEN v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90   THEN v_computed_grade := 'A';
        WHEN v_score >= 80   THEN v_computed_grade := 'B';
        WHEN v_score >= 70   THEN v_computed_grade := 'C';
        WHEN v_score >= 60   THEN v_computed_grade := 'D';
        ELSE                      v_computed_grade := 'F';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Score         : ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored grade  : ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed_grade);

    -- Compare computed vs stored grade
    IF v_computed_grade = v_stored_grade
       OR (v_score IS NULL AND v_stored_grade IS NULL) THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL')
                             || ', computed ' || v_computed_grade || ')');
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Enrollment with ID 5 not found.');
END;
/


-- ===========================================
-- TASK D2: Score to grade conversion
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================


SET SERVEROUTPUT ON;

DECLARE
v_dept_name      departments.department_name%TYPE;
v_budget         departments.budget%TYPE;
v_building_code  VARCHAR2(50);
v_budget_status  VARCHAR2(30);
BEGIN
    -- Fetch the Computer Science row
 SELECT department_name, budget INTO v_dept_name, v_budget
FROM departments WHERE department_name = 'Computer Science';

    -- Simple CASE on department_name: building code
CASE v_dept_name
WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
 WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
 WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
 WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
ELSE                         v_building_code := 'BLD-GN | General Wing';
 END CASE;

    -- CASE expression in the assignment: budget status
 v_budget_status := CASE
 WHEN v_budget > 600000  THEN 'Well Funded'
WHEN v_budget >= 400000 THEN 'Adequately Funded'
 ELSE                         'Underfunded'
 END;

 DBMS_OUTPUT.PUT_LINE('Department   : ' || v_dept_name);
DBMS_OUTPUT.PUT_LINE('Building code: ' || v_building_code);
DBMS_OUTPUT.PUT_LINE('Budget       : ' || v_budget);
DBMS_OUTPUT.PUT_LINE('Budget status: ' || v_budget_status);

EXCEPTION
 WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Computer Science department not found.');
END;
/


-- ===========================================
-- TASK D3: Department building code using case
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_first_name  employees.first_name%TYPE;
    v_last_name   employees.last_name%TYPE;
    v_job_title   employees.job_title%TYPE;
    v_salary      employees.salary%TYPE;
    v_rank_no     NUMBER;
    v_rank_title  VARCHAR2(30);
BEGIN
    -- Fetch employee 14 (Nina)
    SELECT first_name, last_name, job_title, salary
      INTO v_first_name, v_last_name, v_job_title, v_salary
      FROM employees
     WHERE employee_id = 14;

    -- CASE: rank number
    v_rank_no := CASE
                     WHEN v_job_title = 'Full Professor'      THEN 1
                     WHEN v_job_title = 'Associate Professor' THEN 2
                     WHEN v_job_title = 'Assistant Professor' THEN 3
                     WHEN v_job_title LIKE '%Developer%'
                       OR v_job_title LIKE '%Engineer%'       THEN 4
                     WHEN v_job_title LIKE '%Admin%'
                       OR v_job_title LIKE '%Coordinator%'    THEN 5
                     ELSE 6
                 END;

    -- CASE: rank title
    v_rank_title := CASE
  WHEN v_job_title = 'Full Professor'      THEN 'Senior Academic'
 WHEN v_job_title = 'Associate Professor' THEN 'Mid Academic'
 WHEN v_job_title = 'Assistant Professor' THEN 'Junior Academic'
 WHEN v_job_title LIKE '%Developer%'
 OR v_job_title LIKE '%Engineer%'       THEN 'Technical Staff'
 WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%'    THEN 'Administrative Staff'
                        ELSE 'General Staff'
                    END;

    -- Print details
    DBMS_OUTPUT.PUT_LINE('Employee : ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Job title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank no. : ' || v_rank_no);
    DBMS_OUTPUT.PUT_LINE('Rank     : ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary   : ' || v_salary);

    -- Promotion check
    IF v_rank_no <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Employee with ID 14 not found.');
END;
/


-- ===========================================
-- TASK E1: Tuition fee calculator
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================


SET SERVEROUTPUT ON;

DECLARE
    c_rate_per_credit CONSTANT NUMBER := 150000;   -- RWF per credit

    CURSOR c_courses IS
        SELECT course_id, course_name, credits
          FROM courses
         WHERE course_id >= 101
         ORDER BY course_id;

    v_course_id      courses.course_id%TYPE;
    v_course_name    courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;

    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
    v_avg_per_credit NUMBER;
BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses INTO v_course_id, v_course_name, v_credits;
        EXIT WHEN c_courses%NOTFOUND;          -- safety: ran out of courses

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_rate_per_credit);

        DBMS_OUTPUT.PUT_LINE(
              'Added course ' || v_course_id || ' - ' || v_course_name
           || ' | Credits: ' || v_credits
           || ' | Course fee: RWF ' || TO_CHAR(v_credits * c_rate_per_credit, 'FM999,999,999')
           || ' | Running credits: ' || v_total_credits
           || ' | Running tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));

        EXIT WHEN v_total_credits >= 15;       -- target reached
    END LOOP;

    CLOSE c_courses;

    -- Final summary
    IF v_total_credits > 0 THEN
        v_avg_per_credit := v_total_tuition / v_total_credits;
        ELSE
        v_avg_per_credit := 0;
    END IF;

    DBMS_OUTPUT.PUT_LINE('-----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total credits         : ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Total tuition         : RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average cost / credit : RWF ' || TO_CHAR(v_avg_per_credit, 'FM999,999,999.00'));

    IF v_total_credits < 15 THEN
        DBMS_OUTPUT.PUT_LINE('Note: all available courses were added but 15 credits was not reached.');
    END IF;
END;
/

-- ===========================================
-- TASK E2: Department salary report using WHILE LOOP
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name, last_name, salary
          FROM employees
         WHERE department = 'Computer Science'
         ORDER BY employee_id;

    v_id            employees.employee_id%TYPE;
    v_first         employees.first_name%TYPE;
    v_last          employees.last_name%TYPE;
    v_salary        employees.salary%TYPE;

    v_emp_count     NUMBER := 0;
    v_total_salary  NUMBER := 0;
    v_high_count    NUMBER := 0;
    v_low_count     NUMBER := 0;
    v_max_salary    NUMBER := NULL;
    v_max_name      VARCHAR2(100);
    v_avg_salary    NUMBER := 0;
BEGIN
    OPEN c_emp;
    FETCH c_emp INTO v_id, v_first, v_last, v_salary;

    WHILE c_emp%FOUND LOOP
        v_emp_count    := v_emp_count + 1;
        v_total_salary := v_total_salary + NVL(v_salary, 0);

        IF v_salary > 75000 THEN
            v_high_count := v_high_count + 1;
        ELSIF v_salary < 65000 THEN
            v_low_count := v_low_count + 1;
        END IF;

        IF v_max_salary IS NULL OR v_salary > v_max_salary THEN
            v_max_salary := v_salary;
            v_max_name   := v_first || ' ' || v_last;
        END IF;

        FETCH c_emp INTO v_id, v_first, v_last, v_salary;
    END LOOP;

    CLOSE c_emp;

    IF v_emp_count > 0 THEN
        v_avg_salary := v_total_salary / v_emp_count;
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Employees processed : ' || v_emp_count);
    DBMS_OUTPUT.PUT_LINE('Total salary        : ' || TO_CHAR(v_total_salary, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average salary      : ' || TO_CHAR(v_avg_salary, 'FM999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('High earners (>75k) : ' || v_high_count);
    DBMS_OUTPUT.PUT_LINE('Low earners (<65k)  : ' || v_low_count);
    IF v_max_salary IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Highest paid        : ' || v_max_name
                             || ' (' || TO_CHAR(v_max_salary, 'FM999,999,999') || ')');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest paid        : none');
    END IF;
END;
/



-- ===========================================
-- TASK E3: Academic table using FOR LOOP
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================
DESC students;
DESC enrollments;

DESC students;

SET SERVEROUTPUT ON;

DECLARE
    v_first        students.first_name%TYPE;
    v_last         students.last_name%TYPE;
    v_gpa          students.gpa%TYPE;
    v_enrollments  NUMBER;
    v_label        VARCHAR2(20);
    v_load         VARCHAR2(20);

    v_printed      NUMBER := 0;
    v_summa        NUMBER := 0;
    v_magna        NUMBER := 0;
    v_cum          NUMBER := 0;
    v_satisfactory NUMBER := 0;
    v_probation    NUMBER := 0;
BEGIN
    FOR v_id IN 1001 .. 1010 LOOP
        BEGIN
            SELECT first_name, last_name, gpa
              INTO v_first, v_last, v_gpa
              FROM students
             WHERE student_id = v_id;

            SELECT COUNT(*)
              INTO v_enrollments
              FROM enrollments
             WHERE student_id = v_id;

            v_label := CASE
                           WHEN v_gpa IS NULL THEN 'Probation'
                           WHEN v_gpa >= 3.9  THEN 'Summa Cum Laude'
                           WHEN v_gpa >= 3.7  THEN 'Magna Cum Laude'
                           WHEN v_gpa >= 3.5  THEN 'Cum Laude'
                           WHEN v_gpa >= 3.0  THEN 'Satisfactory'
                           ELSE                    'Probation'
                       END;

            v_load := CASE
                          WHEN v_enrollments <= 1 THEN 'Under-enrolled'
                          WHEN v_enrollments <= 3 THEN 'Normal Load'
                          ELSE                         'Full Load'
                      END;

            IF    v_label = 'Summa Cum Laude' THEN v_summa        := v_summa + 1;
            ELSIF v_label = 'Magna Cum Laude' THEN v_magna        := v_magna + 1;
            ELSIF v_label = 'Cum Laude'       THEN v_cum          := v_cum + 1;
            ELSIF v_label = 'Satisfactory'    THEN v_satisfactory := v_satisfactory + 1;
            ELSE                                   v_probation    := v_probation + 1;
            END IF;

            v_printed := v_printed + 1;

            DBMS_OUTPUT.PUT_LINE(
                  'ID:' || v_id
               || ' | ' || v_first || ' ' || v_last
               || ' | GPA:' || NVL(TRIM(TO_CHAR(v_gpa, '0.0#')), 'N/A')
               || ' | ' || v_label
               || ' | ' || v_load);

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('ID:' || v_id || ' | not found, skipped');
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Students printed : ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude  : ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude  : ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude        : ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory     : ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation        : ' || v_probation);
END;
/
-- ===========================================
-- TASK F1: Employee profile and report
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================


SET SERVEROUTPUT ON;

DECLARE
    v_emp            employees%ROWTYPE;

    v_years          NUMBER;
    v_service_class  VARCHAR2(20);

    v_pay_grade      NUMBER;
    v_raise_msg      VARCHAR2(30);
    v_proposed_txt   VARCHAR2(20);

    v_colleagues     NUMBER := 0;
    v_max_salary     NUMBER := 0;
    v_earn_more      NUMBER := 0;

    c_line_eq   CONSTANT VARCHAR2(40) := RPAD('=', 40, '=');
    c_line_dash CONSTANT VARCHAR2(40) := RPAD('-', 40, '-');
BEGIN
    
    SELECT * INTO v_emp
      FROM employees
     WHERE employee_id = 5;

    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN
        v_service_class := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service_class := 'Confirmed';
    ELSE
        v_service_class := 'Senior Staff';
    END IF;

    --  Salary analysis
    -- Pay grade ranges:
    --   Grade 1: salary < 60,000
    --   Grade 2: 60,000 to 69,999
    --   Grade 3: 70,000 to 79,999
    --   Grade 4: 80,000 to 89,999
    --   Grade 5: 90,000 and above
    v_pay_grade := CASE
                       WHEN v_emp.salary < 60000 THEN 1
                       WHEN v_emp.salary < 70000 THEN 2
                       WHEN v_emp.salary < 80000 THEN 3
                       WHEN v_emp.salary < 90000 THEN 4
                       ELSE                           5
                   END;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_msg    := 'Raise recommended';
        v_proposed_txt := TRIM(TO_CHAR(v_emp.salary * 1.10, '999,999'));
    ELSE
        v_raise_msg    := 'No raise due';
        v_proposed_txt := 'N/A';
    END IF;

    -- Department summary (FOR loop)
    FOR r IN (SELECT employee_id, salary
                FROM employees
               WHERE department = v_emp.department) LOOP

        IF NVL(r.salary, 0) > v_max_salary THEN
            v_max_salary := r.salary;
        END IF;

        IF r.employee_id <> v_emp.employee_id THEN
            v_colleagues := v_colleagues + 1;
            IF r.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;
            END IF;
        END IF;
    END LOOP;

    -- Report
    DBMS_OUTPUT.PUT_LINE(c_line_eq);
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE(c_line_eq);
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
                         || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')
                         || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_class);
    DBMS_OUTPUT.PUT_LINE(c_line_dash);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999'))
                         || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_msg);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed_txt);
    DBMS_OUTPUT.PUT_LINE(c_line_dash);
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_max_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE(c_line_eq);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Employee with ID 5 not found.');
END;
/

-- ===========================================
-- TASK G: SQL
-- Student: Bisage Annah Melissa | ID: 29800
-- ===========================================

SELECT COUNT(*)                                        AS total_employees,
       SUM(e.salary)                                   AS total_salary,
       ROUND(SUM(NVL(e.salary, 0)) / COUNT(*), 2)      AS avg_salary,
       COUNT(CASE WHEN e.salary > 75000 THEN 1 END)    AS high_earners,
       COUNT(CASE WHEN e.salary < 65000 THEN 1 END)    AS low_earners,
       MAX(e.first_name || ' ' || e.last_name)
           KEEP (DENSE_RANK FIRST
                 ORDER BY e.salary DESC NULLS LAST, e.employee_id)
                                                       AS highest_paid_name,
       MAX(e.salary)                                   AS highest_salary
  FROM employees e
 WHERE e.department = 'Computer Science';




