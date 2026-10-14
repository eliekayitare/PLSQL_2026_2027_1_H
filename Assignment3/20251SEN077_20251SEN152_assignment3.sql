SET SERVEROUTPUT ON
-- ===============================================================================
-- TASK A1: Plain SQL - high-performing students with RANK()
-- Student: ITURINDE Ange | ID: 20251SEN077 And Thierry MPIRIWENIMANA |20251SEN152
-- ===============================================================================
-- We joined students to their graded enrollments and grouped by student so COUNT, AVG and MAX work per student.
-- HAVING keeps averages of 85 or more (WHERE cannot filter an aggregate) and RANK() ranks them by average.
-- Only the displayed average is rounded; the filter and the rank use the exact value.

SELECT s.first_name || ' ' || s.last_name As full_name,COUNT(e.score) As graded_courses,
ROUND(AVG(e.score),1) As average_score,max(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score)DESC) As rank_by_avg
FROM students s
 JOIN enrollments  e ON e.student_id=s.student_id
 WHERE e.score IS NOT NULL
 GROUP BY s.student_id,s.first_name,s.last_name
 HAVING avg(e.score)>=85
 ORDER BY rank_by_avg ,full_name;
 
 
 -- ===========================================
-- TASK A2: Numeric FOR loop with SELECT INTO and %TYPE (no cursors)
-- Student: ITURINDE Ange | ID: 20251SEN077 and  Thierry MPIRIWENIMANA |ID:20251SEN152
-- ===========================================
-- We looped over course_id 101 to 115 and used two SELECT INTO per course: one for the course details, one for the enrollment count.
-- The fill rate stays unrounded for the CASE (so 19.96 is not pushed into the wrong label) and is rounded only when printed. IF statements count each label.
-- This runs 30 queries; one cursor would read the same data with a single query.


DECLARE 

v_code courses.course_code%type;
v_credits courses.credits%TYPE;
v_max courses.max_students%type;
v_enrolled NUMBER;
v_rate NUMBER;
v_label VARCHAR2(20);
v_low NUMBER :=0;
v_moderate NUMBER :=0;
v_high NUMBER :=0;


BEGIN
FOR i IN 101..115 loop

SELECT course_code,credits,max_students INTO v_code,v_credits,v_max
FROM courses
WHERE course_id=i;

SELECT COUNT(*) INTO v_enrolled
FROM enrollments
WHERE course_id=i;

v_rate := v_enrolled / v_max *100 ;

v_label:=CASE 
  WHEN v_rate <20 THEN 'Low Demand'
  WHEN v_rate<50 THEN 'Moderate Demand'
  ELSE 'High Demand'
  end;
  
IF v_label ='Low Demand' THEN
v_low := v_low + 1;
elsif v_label = 'Moderate Demand' THEN 
v_moderate := v_moderate + 1;
ELSE v_high := v_high + 1;
END IF;
DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
' | Enrolled: ' || v_enrolled || '/' || v_max || ' | Fill rate: ' || TO_CHAR(ROUND(v_rate, 1), 'FM990.0') || '%' ||
' |' || v_label);
END LOOP;
DBMS_OUTPUT.PUT_LINE('Low Demand courses: ' || v_low);
DBMS_OUTPUT.PUT_LINE('Moderate Demand courses: ' || v_moderate);
DBMS_OUTPUT.PUT_LINE('High Demand courses: ' || v_high);

END;
/
 SET SERVEROUTPUT ON;
-- ===========================================
-- TASK B1: Implicit cursor - SQL%FOUND and SQL%ROWCOUNT
-- Student: ITURINDE Ange | ID: 20251SEN077 And Thierry MPIRIWENIMANA |ID:20251SEN152
-- ===========================================
-- One UPDATE sets the graded Mathematics enrollments to 'Completed'; the course ids come from a subquery, so nothing is typed by hand.
-- We test SQL%FOUND and SQL%ROWCOUNT straight after the UPDATE, before ROLLBACK resets them.
-- COMMIT would have made the change permanent; we ROLLBACK to keep the lab data unchanged.


BEGIN
UPDATE enrollments
SET status ='Completed'
WHERE score IS NOT NULL AND course_id IN (
   SELECT course_id FROM courses 
   WHERE department ='Mathematics');

IF sql%found Then 
dbms_output.put_line(sql%rowcount || ' enrollment(s) marked as Completed');

ELSE
dbms_output.put_line('No enrollments updated');

END IF;
ROLLBACK;

dbms_output.put_line('Changes rolled back');

END;
/


-- ==================================================================================
-- TASK B2 (PART 1 of2): SQL%NOTFOUND - student 1050, course 999
-- Student: ITURINDE Ange | ID: 20251SEN077 and Thierry MPIRIWENIMANA |ID:20251SEN152
-- ==================================================================================
-- We keep the ids in %TYPE variables and use one DELETE; SQL%NOTFOUND chooses the message. Course 999 does not exist, so nothing is deleted.
-- COMMIT would have kept the deletion; we ROLLBACK.
-- SQL%ISOPEN is always FALSE because Oracle closes the implicit cursor automatically as soon as the statement finishes.

DECLARE
v_student_id enrollments.student_id%type :=1050;
v_course_id enrollments.course_id%type:=999;

BEGIN

DELETE from enrollments
WHERE student_id= v_student_id AND course_id=v_course_id;

IF SQL%NOTFOUND THEN
dbms_output.put_line('No enrollments found for student ' ||  v_student_id || ' in course ' || v_course_id  );

ELSE 
dbms_output.put_line('Enrollment removed');
END IF;
ROLLBACK;

END;
/


-- =================================================================================
-- TASK B2 (PART 2 of 2): SQL%NOTFOUND - student 1050, course 105
-- Student: ITURINDE Ange | ID: 20251SEN077 And Thierry MPIRIWENIMANA |ID:20251SEN152
-- ===================================================================================
-- Same block with course 105, where student 1050 is enrolled, so one row is deleted and then rolled back.

SET SERVEROUTPUT ON;

DECLARE
v_student_id enrollments.student_id%type :=1050;
v_course_id enrollments.course_id%TYPE :=105;

begin
DELETE FROM enrollments
WHERE student_id = v_student_id AND course_id=v_course_id;

IF SQL%NOTFOUND THEN
dbms_output.put_line('No enrollments found for student ' ||  v_student_id || ' in course ' || v_course_id  );

ELSE 
dbms_output.put_line('Enrollment removed');
END IF;
ROLLBACK; 

end;
/




END;
/

-- ================================================================================
-- TASK C1: Explicit cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student: ITURINDE Ange | ID: 20251SEN077 AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ================================================================================
-- The cursor returns the 2024-09-01 cohort, highest GPA first (student_id breaks ties), read into a %ROWTYPE record.
-- We used OPEN, a basic LOOP with FETCH and EXIT WHEN %NOTFOUND, then CLOSE. The count and GPA total are added up inside the loop, so no AVG.
-- The EXCEPTIONDECLARE
DECLARE
CURSOR c_student IS
SELECT student_id,first_name || ' ' || last_name AS full_name,email,gpa
FROM students
WHERE enrollment_date=DATE '2024-09-01'
ORDER BY gpa DESC,student_id ASC;

v_rec c_student%rowtype;
v_count PLS_INTEGER :=0;
v_gpa_sum NUMBER :=0;

BEGIN
OPEN c_student ;
loop
FETCH c_student INTO v_rec;
EXIT WHEN c_student%notfound;
v_count :=v_count+1;
v_gpa_sum :=v_gpa_sum+v_rec.gpa;
dbms_output.put_line(v_count || '. ' || v_rec.full_name || ' (' || v_rec.student_id || ' ) | ' ||
v_rec.email || ' | GPA ' || To_char(v_rec.gpa, 'FM0.0'));
END LOOP;
CLOSE c_student;
dbms_output.put_line('Total students: ' || v_count );
IF v_count>0 THEN
dbms_output.put_line('Student average GPA: ' || To_char(ROUND(v_gpa_sum / v_count,2), 'FM0.00'));
END IF;
EXCEPTION
WHEN others then
if c_student%isopen THEN
close c_student;
    END IF;
    RAISE;
    
END;
/

-- ===========================================
-- TASK C2: Explicit cursor attributes (%ISOPEN, %ROWCOUNT, %NOTFOUND)
-- Student: ITURINDE Ange | ID: 20251SEN077AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ===========================================
-- A small local procedure prints %ISOPEN before OPEN, after OPEN and after CLOSE.
-- %ROWCOUNT numbers each line and stops the loop at 5, so we need no counter. employee_id breaks the tie at the 5th salary.
-- %ROWCOUNT after the loop is 5, not 40, because it counts the rows fetched so far and we stopped fetching.

DECLARE
  CURSOR c_emp IS
    SELECT employee_id, first_name, last_name, job_title, salary
      FROM employees
     ORDER BY salary DESC, employee_id;
  v_emp c_emp%ROWTYPE;
  PROCEDURE show_state(p_label IN VARCHAR2) IS
  BEGIN
    IF c_emp%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is OPEN');
    ELSE
      DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is CLOSED');
    END IF;
  END show_state;
BEGIN
  show_state('Before OPEN');
  OPEN c_emp;
  show_state('After OPEN');
  LOOP
    FETCH c_emp INTO v_emp;
    EXIT WHEN c_emp%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || v_emp.last_name ||
                         ' (' || v_emp.job_title || ') - ' || TO_CHAR(v_emp.salary, 'FM999,999,990'));
    EXIT WHEN c_emp%ROWCOUNT = 5;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after the loop: ' || c_emp%ROWCOUNT);
  CLOSE c_emp;
  show_state('After CLOSE');
EXCEPTION
  WHEN OTHERS THEN
    IF c_emp%ISOPEN THEN
      CLOSE c_emp;
    END IF;
    RAISE;
END;
/

-- ================================================================================
-- TASK D1: Cursor with a parameter and cursor FOR loop - course roster
-- Student: ITURINDE Ange | ID: 20251SEN077 AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- =================================================================================
-- One cursor with the parameter p_course_id, read in a cursor FOR loop inside a local procedure that we call for 101, 103 and 110.
-- ORDER BY score DESC NULLS LAST puts ungraded students last. Counts and the sum are updated inside the loop; the average is worked out after it.
-- If nothing was counted, we print 'No students enrolled'.
DECLARE
  CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
      FROM enrollments e
      JOIN students s ON s.student_id = e.student_id
     WHERE e.course_id = p_course_id
     ORDER BY e.score DESC NULLS LAST, s.last_name;
  PROCEDURE print_roster(p_id IN courses.course_id%TYPE) IS
    v_name    courses.course_name%TYPE;
    v_total   PLS_INTEGER := 0;
    v_graded  PLS_INTEGER := 0;
    v_sum     NUMBER := 0;
  BEGIN
    SELECT course_name INTO v_name FROM courses WHERE course_id = p_id;
    DBMS_OUTPUT.PUT_LINE('===== Course ' || p_id || ': ' || v_name || ' =====');
    FOR r IN c_roster(p_id) LOOP
      v_total := v_total + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
      END IF;
      DBMS_OUTPUT.PUT_LINE(v_total || '. ' || r.full_name || ' | Score: ' ||
                           CASE WHEN r.score IS NULL THEN 'Not graded'
                                ELSE TO_CHAR(r.score, 'FM990.0') END ||
                           ' | Grade: ' || NVL(r.grade, '-'));
    END LOOP;
    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Students: ' || v_total || ' | Graded: ' || v_graded ||
                           ' | Average of graded scores: ' ||
                           CASE WHEN v_graded = 0 THEN 'n/a'
                                ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
    END IF;
  END print_roster;
BEGIN
  print_roster(101);
  print_roster(103);
  print_roster(110);
END;
/

-- ===============================================================================
-- TASK D2: Nested cursors - staff above their department average
-- Student: ITURINDE Ange | ID: 20251SEN077AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ===============================================================================
-- The outer cursor FOR loop goes through DEPARTMENTS; for each one we get the staff count and the average salary.
-- With no staff we print the message; otherwise we open the two-parameter cursor (department, minimum salary) and pass the average as the minimum.
-- A running total counts every employee listed.
DECLARE
  CURSOR c_dept IS SELECT department_name
FROM departments
ORDER BY department_name;
 CURSOR c_above(p_department employees.department%TYPE,
                 p_min_salary employees.salary%TYPE) IS
  SELECT first_name || ' ' || last_name AS full_name,
           salary
      FROM employees
   WHERE department = p_department
   AND salary > p_min_salary
   ORDER BY salary DESC, employee_id;
v_staff     PLS_INTEGER;
v_avg       NUMBER;
v_listed    PLS_INTEGER;
v_total     PLS_INTEGER := 0;
BEGIN
 FOR d IN c_dept LOOP
SELECT COUNT(*), AVG(salary)
INTO v_staff, v_avg
FROM employees
WHERE department = d.department_name;
DBMS_OUTPUT.PUT_LINE('===== ' || d.department_name || ' =====');
IF v_staff = 0 THEN
DBMS_OUTPUT.PUT_LINE('No staff in this department');
ELSE
DBMS_OUTPUT.PUT_LINE('Average salary: ' || TO_CHAR(ROUND(v_avg, 2), 'FM999,999,990.00'));
v_listed := 0;
FOR e IN c_above(d.department_name, v_avg) LOOP
 v_listed := v_listed + 1;
v_total  := v_total + 1;
DBMS_OUTPUT.PUT_LINE(e.full_name || ' | Salary: ' || TO_CHAR(e.salary, 'FM999,999,990') ||
                             ' | Above average by: ' || TO_CHAR(ROUND(e.salary - v_avg, 2), 'FM999,999,990.00'));
END LOOP;
IF v_listed = 0 THEN
DBMS_OUTPUT.PUT_LINE('No employee earns above the average');
END IF;
END IF;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total);
END;
/

-- ===============================================================================
-- TASK E1: Cursor variable (SYS_REFCURSOR) - one cursor, three reports
-- Student: ITURINDE Ange | ID: 20251SEN077AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ===============================================================================
-- One SYS_REFCURSOR is opened FOR a different query in each IF / ELSIF branch. All three return the same four columns, so one loop prints any of them.
-- An unknown value prints a message and the cursor is never opened. The outer FOR loop just feeds the four cases (including a bad one) so all four outputs appear in one run.
DECLARE
  v_report VARCHAR2(20);
  v_cur    SYS_REFCURSOR;
  v_id     students.student_id%TYPE;
  v_name   VARCHAR2(101);
  v_gpa    students.gpa%TYPE;
  v_enr    students.enrollment_date%TYPE;
BEGIN
  FOR i IN 1 .. 4 LOOP
v_report := CASE i
 WHEN 1 THEN 'HONOURS'
 WHEN 2 THEN 'PROBATION'
WHEN 3 THEN 'NEW_INTAKE'
ELSE 'BAD_TYPE'
 END;
DBMS_OUTPUT.PUT_LINE('===== Report: ' || v_report || ' =====');
 IF v_report = 'HONOURS' THEN
OPEN v_cur FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC, student_id;
ELSIF v_report = 'PROBATION' THEN
OPEN v_cur FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM students
WHERE gpa < 3.0 
ORDER BY gpa ASC, student_id;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cur FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
 FROM students
WHERE enrollment_date >= DATE '2024-09-01'
ORDER BY enrollment_date DESC, student_id;
 ELSE
DBMS_OUTPUT.PUT_LINE('Unknown report type');
 END IF;
 IF v_cur%ISOPEN THEN
LOOP
 FETCH v_cur INTO v_id, v_name, v_gpa, v_enr;
 EXIT WHEN v_cur%NOTFOUND;
 DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' || TO_CHAR(v_gpa, 'FM0.0') ||
                             ' | Enrolled ' || TO_CHAR(v_enr, 'DD-MON-YYYY'));
 END LOOP;
DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);
 CLOSE v_cur;
 END IF;
  END LOOP;
EXCEPTION
  WHEN OTHERS THEN
IF v_cur%ISOPEN THEN
CLOSE v_cur;
END IF;
RAISE;
END;
/

-- ================================================================================
-- TASK F1: FOR UPDATE OF and WHERE CURRENT OF - score curve for course 101
-- Student: ITURINDE Ange | ID: 20251SEN077 AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ================================================================================
-- The cursor locks course 101's graded scores below 80 with FOR UPDATE OF score, grade.
-- In the cursor FOR loop we add 3 (LEAST keeps it at 100 at most), recalculate the grade with the Assignment 2 scale, and UPDATE ... WHERE CURRENT OF changes exactly the current row.
-- FOR UPDATE stops other sessions from changing these rows between our SELECT and UPDATE (a lost update); the locks are released at COMMIT or ROLLBACK.
-- COMMIT would have saved the curve; we ROLLBACK.
DECLARE
CURSOR c_curve IS
SELECT enrollment_id, student_id, score, grade
FROM enrollments
WHERE course_id = 101
AND score IS NOT NULL
AND score < 80
ORDER BY score
FOR UPDATE OF score, grade;
v_new_score enrollments.score%TYPE;
v_new_grade enrollments.grade%TYPE;
v_count  PLS_INTEGER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);
    v_new_grade := CASE
WHEN v_new_score >= 90 THEN 'A'
WHEN v_new_score >= 80 THEN 'B'
WHEN v_new_score >= 70 THEN 'C'
WHEN v_new_score >= 60 THEN 'D'
 ELSE 'F'
 END;
UPDATE enrollments
SET score = v_new_score,
grade = v_new_grade
WHERE CURRENT OF c_curve;
v_count := v_count + 1;
 DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
                         TO_CHAR(r.score, 'FM990.0') || ' (' || NVL(r.grade, '-') || ') -> ' ||
                         TO_CHAR(v_new_score, 'FM990.0') || ' (' || v_new_grade || ')');
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- =================================================================================
-- TASK G1: Computer Science course performance report
-- Student: ITURINDE Ange | ID: 20251SEN077AND Thierry MPIRIWENIMANA |ID:2025SEN52
-- ================================================================================
-- An explicit outer cursor (OPEN, FETCH, CLOSE) goes through the Computer Science courses by course_code.
-- For each course the parameter cursor c_enr is read twice in cursor FOR loops: pass 1 counts students and tracks sum, minimum and maximum; pass 2 (the average is known now) collects the names below it.
-- A CASE sets the label. The summary keeps the best average and the total of below-average students. No aggregate query is used.
DECLARE
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor, max_students
FROM courses
WHERE department = 'Computer Science'
ORDER BY course_code;
CURSOR c_enr(p_course_id courses.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score
FROM enrollments e
JOIN students s ON s.student_id = e.student_id 
WHERE e.course_id = p_course_id
ORDER BY s.last_name, s.first_name;
v_crs   c_courses%ROWTYPE;
v_enrolled  PLS_INTEGER;
v_graded   PLS_INTEGER;
v_sum     NUMBER;
v_min    enrollments.score%TYPE;
v_max    enrollments.score%TYPE;
v_avg    NUMBER;
v_label   VARCHAR2(20);
v_names    VARCHAR2(4000);
v_below    PLS_INTEGER;
v_courses   PLS_INTEGER := 0;
v_total_below PLS_INTEGER := 0;
v_best_avg    NUMBER;
v_best_code   courses.course_code%TYPE;
BEGIN
  OPEN c_courses;
  LOOP
FETCH c_courses INTO v_crs;
EXIT WHEN c_courses%NOTFOUND;
v_courses  := v_courses + 1;
 v_enrolled := 0;
v_graded   := 0;
v_sum      := 0;
v_min      := NULL;
v_max      := NULL;
v_names    := NULL;
v_below    := 0;
-- Pass 1: counts, sum, minimum and maximum
FOR r IN c_enr(v_crs.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF r.score IS NOT NULL THEN
 v_graded := v_graded + 1;
v_sum    := v_sum + r.score;
IF v_min IS NULL OR r.score < v_min THEN
v_min := r.score;
END IF;
IF v_max IS NULL OR r.score > v_max THEN
v_max := r.score;
END IF;
 END IF;
END LOOP;
IF v_graded > 0 THEN
v_avg := v_sum / v_graded;
ELSE
v_avg := NULL;
END IF;
v_label := CASE
WHEN v_graded = 0 THEN 'No results yet' 
WHEN v_avg >= 85  THEN 'Strong'
WHEN v_avg >= 75  THEN 'Satisfactory'
ELSE 'Needs Attention'
END;
-- Pass 2: students below the course average
IF v_graded > 0 THEN
FOR r IN c_enr(v_crs.course_id) LOOP
IF r.score IS NOT NULL AND r.score < v_avg THEN
v_below := v_below + 1;
IF v_names IS NULL THEN
v_names := r.full_name;
ELSE
v_names := v_names || ', ' || r.full_name;
 END IF;
END IF;
END LOOP;
v_total_below := v_total_below + v_below;
IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
v_best_avg  := v_avg;
v_best_code := v_crs.course_code;
END IF;
END IF; 
DBMS_OUTPUT.PUT_LINE('===== ' || v_crs.course_code || ' - ' || v_crs.course_name || ' =====');
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_crs.instructor);
DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_crs.max_students ||
                         ' | Graded: ' || v_graded);
IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                           ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                           ' | Average: ' || TO_CHAR(ROUND(v_avg, 2), 'FM990.00'));
ELSE
DBMS_OUTPUT.PUT_LINE('Min / Max / Average: n/a');
END IF;
DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);
DBMS_OUTPUT.PUT_LINE('Below the course average (' || v_below || '): ' || NVL(v_names, 'none'));
END LOOP;
CLOSE c_courses;
DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
IF v_best_code IS NOT NULL THEN
 DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' ||
                         TO_CHAR(ROUND(v_best_avg, 2), 'FM990.00') || ')');
END IF;
DBMS_OUTPUT.PUT_LINE('Total below-average students found: ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
IF c_courses%ISOPEN THEN
CLOSE c_courses;
END IF;
RAISE;
END;
/





