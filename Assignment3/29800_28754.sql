--A1
SELECT s.first_name || ' ' || s.last_name  AS full_name,
       COUNT(e.score)                      AS graded_courses,   -- COUNT(col) skips NULL scores
       ROUND(AVG(e.score), 1)              AS avg_score,
       MAX(e.score)                        AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank   -- same average = same rank
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL                 -- only graded enrollments
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85                  -- filter on the real (unrounded) average
ORDER  BY score_rank, full_name;


--A2
SET SERVEROUTPUT ON
DECLARE
  v_code     courses.course_code%TYPE;     -- %TYPE copies the column's data type
  v_credits  courses.credits%TYPE;
  v_max      courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_raw      NUMBER;                       -- exact fill rate, used for the CASE
  v_fill     NUMBER;                       -- rounded fill rate, used for printing
  v_label    VARCHAR2(20);
  v_low      NUMBER := 0;
  v_mod      NUMBER := 0;
  v_high     NUMBER := 0;
BEGIN
  FOR i IN 101..115 LOOP                   -- numeric FOR loop: one pass per course_id
    -- One query per course: fetch the course data and count its enrollments
    SELECT c.course_code, c.credits, c.max_students,
           (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)
    INTO   v_code, v_credits, v_max, v_enrolled
    FROM   courses c
    WHERE  c.course_id = i;
 
    v_raw  := v_enrolled / v_max * 100;
    v_fill := ROUND(v_raw, 1);
 
    v_label := CASE
                 WHEN v_raw < 20 THEN 'Low Demand'
                 WHEN v_raw < 50 THEN 'Moderate Demand'
                 ELSE                 'High Demand'
               END;
 
    -- IF statements keep one counter per label
    IF v_label = 'Low Demand' THEN
      v_low := v_low + 1;
    ELSIF v_label = 'Moderate Demand' THEN
      v_mod := v_mod + 1;
    ELSE
      v_high := v_high + 1;
    END IF;
 
    DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
      ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' ||
      TO_CHAR(v_fill, 'FM990.0') || '% | ' || v_label);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('-----------------------------');
  DBMS_OUTPUT.PUT_LINE('Low Demand courses      : ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand courses : ' || v_mod);
  DBMS_OUTPUT.PUT_LINE('High Demand courses     : ' || v_high);
END;
/


--B1

BEGIN
  -- Single UPDATE; the subquery finds the Mathematics courses (no typed course IDs)
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics');
 
  -- Check the implicit cursor IMMEDIATELY: the next SQL statement would overwrite it
  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;
 
  -- COMMIT would have made the status change permanent for everybody.
  ROLLBACK;   -- undo it, so the lab data stays unchanged
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


--B2
DECLARE
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
BEGIN
  -- One block, two runs: run 1 uses a missing enrollment, run 2 an existing one
  FOR v_run IN 1..2 LOOP
    v_student_id := 1050;
    IF v_run = 1 THEN
      v_course_id := 999;        -- run 1: student 1050, course 999 (does not exist)
    ELSE
      v_course_id := 105;        -- run 2: student 1050, course 105 (exists)
    END IF;
    DBMS_OUTPUT.PUT_LINE(v_run || ': student ' || v_student_id ||
                         ', course ' || v_course_id);
 
    DELETE FROM enrollments
    WHERE  student_id = v_student_id
    AND    course_id  = v_course_id;
 
    IF SQL%NOTFOUND THEN               -- TRUE when the DELETE removed 0 rows
      DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                           ' in course ' || v_course_id);
    ELSE
      DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
 
    -- Each run ends with ROLLBACK, so run 2 still finds the enrollment intact.
    -- COMMIT would have made the delete permanent.
    ROLLBACK;
  END LOOP;
 
  -- SQL%ISOPEN is always FALSE: Oracle opens the implicit cursor, runs the
  -- statement and closes it automatically, so it is already closed when
  -- we get the chance to test it. Only explicit cursors can be open.
END;
/

--C1

 
DECLARE
  CURSOR c_cohort IS
    SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC, student_id;        -- student_id only breaks GPA ties
  v_rec     c_cohort%ROWTYPE;              -- one variable that matches the cursor's columns
  v_count   NUMBER := 0;
  v_gpa_sum NUMBER := 0;
BEGIN
  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO v_rec;
    EXIT WHEN c_cohort%NOTFOUND;           -- mandatory exit: no more rows
    v_count   := v_count + 1;              -- numbering and totals computed inside the loop
    v_gpa_sum := v_gpa_sum + v_rec.gpa;
    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name || ' (' ||
      v_rec.student_id || ') | ' || v_rec.email || ' | GPA ' ||
      TO_CHAR(v_rec.gpa, 'FM0.0'));
  END LOOP;
  CLOSE c_cohort;
 
  DBMS_OUTPUT.PUT_LINE('-----------------------------');
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Average GPA of the cohort: ' ||
                         TO_CHAR(v_gpa_sum / v_count, 'FM0.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('No students in this cohort');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_cohort%ISOPEN THEN CLOSE c_cohort; END IF;   -- never leave a cursor open
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
    RAISE;
END;
/

--C2

DECLARE
  CURSOR c_emp IS
    SELECT employee_id, first_name || ' ' || last_name AS full_name, department, salary
    FROM   employees
    ORDER  BY salary DESC NULLS LAST, employee_id;
  v_emp c_emp%ROWTYPE;
BEGIN
  -- %ISOPEN is FALSE before OPEN
  DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: ' ||
    CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
  OPEN c_emp;
  DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN : ' ||
    CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
 
  LOOP
    FETCH c_emp INTO v_emp;
    EXIT WHEN c_emp%NOTFOUND;              -- safety exit if the table had fewer rows
    -- %ROWCOUNT = number of rows fetched so far, so it numbers the lines
    DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.full_name || ' | ' ||
      v_emp.department || ' | Salary: ' || TO_CHAR(v_emp.salary, 'FM999,990.00'));
    EXIT WHEN c_emp%ROWCOUNT = 5;          -- stop after the 5th row
  END LOOP;
 
  -- %ROWCOUNT is 5 here, NOT 40: it only counts the rows fetched so far.
  -- The loop stopped early, so the other 35 employees were never fetched.
  DBMS_OUTPUT.PUT_LINE('Rows fetched (%ROWCOUNT): ' || c_emp%ROWCOUNT);
  CLOSE c_emp;
  DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSE: ' ||
    CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
EXCEPTION
  WHEN OTHERS THEN
    IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
    RAISE;
END;
/

--D1

DECLARE
  -- Parameterised cursor: the same query can be reused for any course
  CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, s.student_id;   -- ungraded rows go last
  v_students NUMBER;
  v_graded   NUMBER;
  v_sum      NUMBER;
BEGIN
  -- Outer cursor FOR loop: one pass per requested course
  FOR c IN (SELECT course_id, course_code, course_name FROM courses
            WHERE course_id IN (101, 103, 110) ORDER BY course_id) LOOP
    v_students := 0;  v_graded := 0;  v_sum := 0;
    DBMS_OUTPUT.PUT_LINE('=== ' || c.course_name || ' (' || c.course_code || ') ===');
 
    -- Inner cursor FOR loop: opens, fetches and closes c_roster automatically
    FOR r IN c_roster(c.course_id) LOOP
      v_students := v_students + 1;
      IF r.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 20) ||
          ' | Score: Not graded | Grade: ' || NVL(r.grade, '-'));
      ELSE
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 20) || ' | Score: ' ||
          TO_CHAR(r.score, 'FM990.0') || ' | Grade: ' || NVL(r.grade, '-'));
      END IF;
    END LOOP;
 
    IF v_students = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Students: ' || v_students || ' | Graded: ' || v_graded ||
        ' | Average of graded scores: ' ||
        CASE WHEN v_graded > 0 THEN TO_CHAR(v_sum / v_graded, 'FM990.00') ELSE 'n/a' END);
    END IF;
  END LOOP;
END;
/
--D2

DECLARE
  v_staff    NUMBER;
  v_avg      NUMBER;
  v_dept_cnt NUMBER;
  v_total    NUMBER := 0;
  -- Two-parameter cursor: department name and minimum salary
  CURSOR c_above (p_department employees.department%TYPE,
                  p_min_salary employees.salary%TYPE) IS
    SELECT first_name || ' ' || last_name AS full_name, salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC, employee_id;
BEGIN
  FOR d IN (SELECT department_id, department_name FROM departments
            ORDER BY department_id) LOOP
    -- AVG returns NULL (not an error) when a department has no employees,
    -- so COUNT(*) is read in the same query to detect empty departments
    SELECT COUNT(*), AVG(salary) INTO v_staff, v_avg
    FROM   employees
    WHERE  department = d.department_name;
 
    DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');
    IF v_staff = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg, 'FM999,990.00'));
      v_dept_cnt := 0;
      -- Second cursor, opened with the department's own average as p_min_salary
      FOR emp IN c_above(d.department_name, v_avg) LOOP
        v_dept_cnt := v_dept_cnt + 1;
        v_total    := v_total + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || emp.full_name || ' | Salary: ' ||
          TO_CHAR(emp.salary, 'FM999,990.00') || ' | Above average by: ' ||
          TO_CHAR(emp.salary - v_avg, 'FM999,990.00'));
      END LOOP;
      IF v_dept_cnt = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  No employee earns above the average');
      END IF;
    END IF;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('-----------------------------');
  DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total);
END;
/

--E2

SET VERIFY OFF
DECLARE
  v_cur    SYS_REFCURSOR;
  v_choice VARCHAR2(20);
  v_report VARCHAR2(20);
  v_open   BOOLEAN := TRUE;
  v_id     students.student_id%TYPE;
  v_name   VARCHAR2(101);
  v_gpa    students.gpa%TYPE;
  v_date   students.enrollment_date%TYPE;
BEGIN
  -- The next line is a substitution variable: SQL Developer opens a box asking
  -- the user to type 1, 2, 3 (or anything else, e.g. ABC) before the block runs
  v_choice := '&choice';
  -- Translate the user's choice into a report name
  v_report := CASE v_choice
                WHEN '1' THEN 'HONOURS'
                WHEN '2' THEN 'PROBATION'
                WHEN '3' THEN 'NEW_INTAKE'
                ELSE v_choice              -- anything else (e.g. ABC) is unknown
              END;
  DBMS_OUTPUT.PUT_LINE('Report type: ' || v_report);
  -- All three queries live in this one block; only the chosen one is opened
  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC, student_id;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM students WHERE gpa < 3.0 ORDER BY gpa ASC, student_id;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM students WHERE enrollment_date >= DATE '2024-09-01'
      ORDER BY enrollment_date DESC, student_id;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor is NOT opened
    v_open := FALSE;
  END IF;
  IF v_open THEN
    LOOP                                   -- one common loop for all three reports
      FETCH v_cur INTO v_id, v_name, v_gpa, v_date;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
        TO_CHAR(v_gpa, 'FM0.0') || ' | ' || TO_CHAR(v_date, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || v_cur%ROWCOUNT);
    CLOSE v_cur;
  END IF;
END;
/


--F1

DECLARE
  -- FOR UPDATE OF locks the selected rows so nobody else can change them meanwhile
  CURSOR c_curve IS
    SELECT student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    ORDER  BY score, student_id
    FOR UPDATE OF score, grade;
  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_count     NUMBER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);          -- +3 points, capped at 100
    v_new_grade := CASE WHEN v_new_score >= 90 THEN 'A'
                        WHEN v_new_score >= 80 THEN 'B'
                        WHEN v_new_score >= 70 THEN 'C'
                        WHEN v_new_score >= 60 THEN 'D'
                        ELSE 'F' END;
 
    UPDATE enrollments
    SET    score = v_new_score, grade = v_new_grade
    WHERE  CURRENT OF c_curve;                       -- updates exactly the row just fetched
 
    v_count := v_count + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
      TO_CHAR(r.score, 'FM990.0') || ' (' || r.grade || ') -> ' ||
      TO_CHAR(v_new_score, 'FM990.0') || ' (' || v_new_grade || ')');
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
 
  -- FOR UPDATE protects against lost updates: another session cannot modify or
  -- delete these rows between our FETCH and our UPDATE (it must wait).
  -- The locks are released at COMMIT or ROLLBACK (not when the cursor closes).
  -- COMMIT would have made the curve permanent.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

--G2
DECLARE
  -- Outer cursor: Computer Science courses in course_code order
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;
  v_course c_courses%ROWTYPE;
  -- Inner cursor with a parameter: the enrollments of one course
  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, s.student_id;
  v_enrolled NUMBER;  v_graded NUMBER;  v_sum NUMBER;
  v_min NUMBER;       v_max NUMBER;     v_avg NUMBER;
  v_label    VARCHAR2(20);
  v_names    VARCHAR2(4000);
  v_below    NUMBER;
  v_courses  NUMBER := 0;
  v_total_below NUMBER := 0;
  v_best_code courses.course_code%TYPE;
  v_best_avg  NUMBER;
BEGIN
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
    v_courses  := v_courses + 1;
    v_enrolled := 0; v_graded := 0; v_sum := 0;
    v_min := NULL;   v_max := NULL; v_names := NULL; v_below := 0;
    -- PASS 1: enrolled, graded, min, max and sum (needed to know the average)
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
        IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
      END IF;
    END LOOP;
    IF v_graded > 0 THEN v_avg := v_sum / v_graded; ELSE v_avg := NULL; END IF;
    v_label := CASE
                 WHEN v_graded = 0  THEN 'No results yet'
                 WHEN v_avg >= 85   THEN 'Strong'
                 WHEN v_avg >= 75   THEN 'Satisfactory'
                 ELSE                    'Needs Attention'
               END;
    -- PASS 2: the average is now known, so list the students below it
    IF v_graded > 0 THEN
      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg THEN
          v_below := v_below + 1;
          v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END || r.full_name;
        END IF;
      END LOOP;
      -- keep track of the best course
      IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
        v_best_avg := v_avg;  v_best_code := v_course.course_code;
      END IF;
    END IF;
    v_total_below := v_total_below + v_below;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded || ' | Min: ' || TO_CHAR(v_min, 'FM990.0') ||
        ' | Max: ' || TO_CHAR(v_max, 'FM990.0') || ' | Average: ' || TO_CHAR(v_avg, 'FM990.00'));
    ELSE
      DBMS_OUTPUT.PUT_LINE('Graded: 0 | Min: n/a | Max: n/a | Average: n/a');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);
    DBMS_OUTPUT.PUT_LINE('Below average: ' || NVL(v_names, 'None'));
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;
  CLOSE c_courses;
  DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_code IS NOT NULL THEN
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' ||
                         TO_CHAR(v_best_avg, 'FM990.00') || ')');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Total below-average students found: ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;   -- close even on error
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
    RAISE;
END;
/
 