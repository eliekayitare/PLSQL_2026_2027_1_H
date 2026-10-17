set serveroutput on

-- =====================================================
-- TASK A1: Top students ranked by average score
-- Students: Ange, Chrissie ID: 20251SEN323, 20251SEN068
-- =====================================================
-- In this query we joined students to their enrollments and used WHERE to keep 
-- only graded rows, we grouped by student so COUNT,AVG and MAX give one result
-- per student, then used HAVING to keep averages of 85 or above.
-- RANK () OVER ranks the students by averrage score, and ORDER BY sorts by it.

select s.first_name || ' ' || s.last_name AS full_name, COUNT(e.score) AS graded_course,
ROUND(AVG(e.score), 1) AS avg_score, MAX(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank_by_avg
FROM students s JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rank_by_avg;

-- =======================================================
-- TASK A2: Course Fill rate using a numeric FOR loop
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- ========================================================
-- In this block we used a numeric FOR loop to go through the course ids from
-- 101 to 115. For each course we used SELECT INTO to fetch the code, credits
-- and maximum students, then counted its enrollments and worked out the fill
-- rate as a percentage. A CASE expression labels each course as Low Demand
-- (below 20%), Moderate Demand (below 50%) or High Demand, and an IF/ELSIF
-- adds one to the matching counter. DBMS_OUTPUT prints one line per course
-- and the three totals after the loop.


set serveroutput on;
declare
v_code courses.course_code%TYPE;
v_credits courses.credits%TYPE;
v_max courses.max_students%TYPE;
v_enrolled NUMBER;
v_fill NUMBER;
v_label VARCHAR2(20);
v_low NUMBER := 0;
v_moderate NUMBER := 0;
v_high NUMBER := 0;
begin
FOR i IN 101..115 LOOP
SELECT course_code, credits, max_students
INTO v_code, v_credits, v_max
FROM courses WHERE course_id = i;

select count(*)
into v_enrolled
from enrollments
where course_id = i;
v_fill := ROUND(v_enrolled / v_max * 100, 1);

v_label := CASE
WHEN v_fill < 20 THEN 'Low Demand'
WHEN v_fill < 50 THEN 'Moderate Demand'
ELSE 'High Demand'
end;

IF v_label = 'Low Demand' THEN
v_low := v_low + 1;
ELSIF v_label = 'Moderate Demand' THEN
v_moderate := v_moderate + 1;
ELSE
v_high := v_high + 1;
END IF;
dbms_output.put_line(v_code || ' | Credits: ' || v_credits || ' | Enrolled: ' || 
v_enrolled || '/' || v_max || ' | Fill: ' || v_fill || '% | ' || 
v_label);
end loop;
dbms_output.put_line('Low Demand: ' || v_low);
dbms_output.put_line('Moderate Demand: ' || v_moderate);
dbms_output.put_line('High Demand: ' || v_high);
end;
/

-- ========================================================
-- TASK B1: Implicit cursor attributes after an UPDATE
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- =========================================================
-- In this block we ran an UPDATE that sets the status of graded enrollments
-- to 'Completed' using a subquery so only courses in the Mathematics
-- department are affected. Right after the UPDATE we used the implicit cursor
-- attributes: SQL%FOUND tells us whether at least one row was changed and
-- SQL%ROWCOUNT tells us how many rows. We then used ROLLBACK to undo the
-- update so the data in the table stays unchanged.

set serveroutput on;
begin
UPDATE enrollments
SET status = 'Completed'
WHERE score IS NOT NULL
AND course_id IN(SELECT course_id from courses where department = 'Mathematics');
IF SQL%FOUND THEN
dbms_output.put_line(SQL%ROWCOUNT || 'enrollment(s) marked as Completed');
ELSE
dbms_output.put_line('No enrollments updated');
end if;
ROLLBACK;
dbms_output.put_line('Changes rolled back');
end;
/

-- ==============================================
-- TASK B2: SQL%NOTFOUND after a DELETE
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- ==============================================
-- In this block we stored a student id and a course id in variables declared
-- with %TYPE, then ran a DELETE for that one enrollment. Straight after the
-- DELETE we checked SQL%NOTFOUND: if it is TRUE no row matched, so we print
-- that no enrollment was found, otherwise we print that it was removed.
-- ROLLBACK at the end restores the row so nothing is deleted permanently.

set serveroutput on;
declare 
v_student_id enrollments.student_id%TYPE := 1050;
v_course_id enrollments.course_id%TYPE := 105;
BEGIN
DELETE FROM enrollments 
WHERE student_id = v_student_id
AND course_id = v_course_id;
IF SQL%NOTFOUND THEN
dbms_output.put_line('No enrollment found for student' || v_student_id || ' in course ' || 
v_course_id);
ELSE
dbms_output.put_line('Enrollment removed');
end if;
ROLLBACK;
END;
/


-- ==================================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Students: Ange, Chrissie | 20251SEN323, 20251SEN068
-- ==================================================
-- In this block we declared an explicit cursor that selects the students who
-- enrolled on 2024-09-01, ordered by GPA from highest to lowest. We used
-- %ROWTYPE so one record variable holds a whole row. The cursor is handled
-- manually: OPEN it, FETCH row by row inside a LOOP, EXIT WHEN %NOTFOUND, and
-- CLOSE it. In the loop we count the students and add up their GPAs so we can
-- print the total and the average after the loop (only if at least one row was
-- found). The EXCEPTION section closes the cursor if it is still open and
-- prints the error message.

set serveroutput on;
DECLARE
CURSOR c_cohort24 IS
SELECT student_id, first_name || ' ' || last_name AS full_name,
email, gpa FROM students
WHERE enrollment_date = DATE '2024-09-01'
ORDER BY gpa DESC;

r_student c_cohort24%ROWTYPE;
v_count NUMBER := 0;
v_gpa_sum NUMBER := 0;
begin
open c_cohort24;
loop
fetch c_cohort24 into r_student;
exit when c_cohort24%notfound;
v_count := v_count + 1;
v_gpa_sum := v_gpa_sum + r_student.gpa;
dbms_output.put_line(v_count || '. ' || r_student.full_name || ' (' || r_student.student_id || ') 
| ' || r_student.email || ' | GPA ' || to_char(r_student.gpa, 'FM0.0'));
end loop;
close c_cohort24;
dbms_output.put_line('Total students: ' || v_count);
if v_count > 0 then
dbms_output.put_line('Average GPA: ' || to_char(v_gpa_sum / v_count, 'FM0.00'));
else
dbms_output.put_line('No students found in this cohort');
end if;
exception
when others then
IF c_cohort24 %ISOPEN THEN
CLOSE c_cohort24;
end if;
dbms_output.put_line('Error: ' || SQLERRM);
END;
/

-- ==========================================================
-- TASK C2: Cursor attributes(%ISOPEN, %ROWCOUNT)
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- ==========================================================
-- In this block we declared a cursor that lists employees by salary from
-- highest to lowest and used it to show how the explicit cursor attributes
-- behave. %ISOPEN is checked (through a CASE that sets v_state) before OPEN,
-- after OPEN and after CLOSE, so the output shows CLOSED, OPEN, CLOSED.
-- Inside the loop %ROWCOUNT gives the number of rows fetched so far, which we
-- print as the rank, and the loop exits when %ROWCOUNT reaches 5 so only the
-- top five earners are shown. %ROWCOUNT is printed once more after the loop
-- and the cursor is closed. The EXCEPTION section closes the cursor if an
-- error happens while it is open.

SET SERVEROUTPUT ON;
DECLARE
cursor c_employee IS
SELECT first_name || ' ' || last_name AS full_name,
salary FROM employees ORDER BY salary DESC;

r_emp c_employee%ROWTYPE;
v_state VARCHAR2(10);
BEGIN
v_state := CASE WHEN c_employee%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END;
dbms_output.put_line('Before OPEN: cursor is ' || v_state);
OPEN c_employee;
v_state := CASE WHEN c_employee%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END;
dbms_output.put_line('After OPEN: cursor is ' || v_state);
LOOP
FETCH c_employee INTO r_emp;
EXIT WHEN c_employee%NOTFOUND;
dbms_output.put_line(c_employee%ROWCOUNT || '. ' || R_EMP.FULL_NAME || ' | Salary: ' ||
r_emp.salary);
EXIT WHEN c_employee%ROWCOUNT = 5;
END LOOP;
dbms_output.put_line('ROWCOUNT after loop: ' || c_employee%ROWCOUNT);
CLOSE c_employee;
v_state := CASE WHEN c_employee%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END;
dbms_output.put_line('After CLOSE: cursor is ' || v_state);
EXCEPTION
WHEN OTHERS THEN
IF c_employee%isopen then
close c_employee;
end if;
dbms_output.put_line('Error: ' || SQLERRM);
END;
/

-- =======================================================
-- TASK D1: Course Roster (cursor with a parameter + cursor FOR loop)
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- =======================================================
-- In this block we declared a cursor with a parameter (p_course_id) so the
-- same cursor can give the roster of any course. It joins enrollments to
-- students and sorts by score from highest to lowest, with NULLS LAST so
-- ungraded students appear at the end. A collection (t_ids) holds the three
-- course ids 101, 103 and 110, and an outer FOR loop goes through them. For
-- each course we fetched the course name with SELECT INTO, then used a cursor
-- FOR loop, which opens, fetches and closes the cursor automatically, to
-- print each student. Students without a score are shown as 'Not graded',
-- while the others are added to the graded count and the sum. After each
-- roster we print the number of students, how many are graded and the
-- average of the graded scores, with messages for empty or ungraded courses.

SET SERVEROUTPUT ON;
DECLARE
cursor c_roster (p_course_id courses.course_id%TYPE) IS
select s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
from enrollments e
join students s on s.student_id = e.student_id
where e.course_id = p_course_id
order by e.score desc nulls last;
type t_ids IS TABLE OF NUMBER;
v_ids t_ids := t_ids(101, 103, 110);
v_name courses.course_name%TYPE;
v_total NUMBER;
v_graded NUMBER;
v_sum NUMBER;
BEGIN
FOR i IN 1..v_ids.COUNT LOOP
SELECT course_name INTO v_name
FROM courses
WHERE course_id = v_ids(i);
dbms_output.put_line('===' || v_name || ' (Course ' || v_ids(i) || ') ===');
v_total := 0; v_graded := 0; v_sum := 0;
FOR r IN c_roster(v_ids(i))LOOP
v_total:= v_total + 1;

IF r.score IS NULL THEN
dbms_output.put_line(r.full_name || ' | Not graded');
else
v_graded := v_graded + 1;
v_sum := v_sum + r.score;
dbms_output.put_line(r.full_name || ' | Score: ' || r.score || ' | Grade: ' || r.grade);
end if;
end loop;
if v_total = 0 THEN
dbms_output.put_line('No students enrolled');
ELSE
dbms_output.put_line('Students: ' || v_total || ' | Graded: ' || v_graded);
IF v_graded > 0 THEN
dbms_output.put_line('Average of graded scores: ' || ROUND(v_sum / v_graded, 1));
ELSE
dbms_output.put_line('Average of graded scores: ' || 'no graded scores yet');
end if;
end if;
dbms_output.put_line('');
end loop;
end;
/

-- ========================================================
-- TASK D2: Staff Above Their Department Average
-- Students: Ange, Chrissie | ID:20251SEN323, 20251SEN068
-- ========================================================
-- In this block we declared a cursor with two parameters, a department name
-- and a minimum salary, that returns the employees of that department who
-- earn more than the minimum, highest salary first. An outer cursor FOR loop
-- goes through every department in alphabetical order. For each one we used
-- SELECT INTO with COUNT and AVG to get the number of staff and the average
-- salary. If the department is empty we print a message, otherwise we open
-- the parameterised cursor and pass the department name and its average as
-- the minimum salary, so only staff above average are listed together with
-- how far above average they are. We count the listed employees per
-- department, print a message if none qualify and print the overall total
-- at the end.

set serveroutput on;
DECLARE
CURSOR c_above (p_department employees.department%TYPE,
p_min_salary employees.salary%TYPE) IS
SELECT first_name || ' ' || last_name AS full_name,
salary
FROM employees
WHERE department = p_department
AND salary > p_min_salary
ORDER BY salary DESC;

v_staff NUMBER;
v_avg NUMBER;
v_listed NUMBER;
v_total NUMBER := 0;
BEGIN
FOR d IN (SELECT department_name
FROM departments
ORDER BY department_name) LOOP

DBMS_OUTPUT.PUT_LINE('=== ' || d.department_name || ' ===');

SELECT COUNT(*), AVG(salary)
INTO v_staff, v_avg
FROM employees
WHERE department = d.department_name;

IF v_staff = 0 THEN
DBMS_OUTPUT.PUT_LINE('No staff in this department');
ELSE
DBMS_OUTPUT.PUT_LINE('Average salary: ' || ROUND(v_avg, 2));
v_listed := 0;

FOR e IN c_above(d.department_name, v_avg) LOOP
v_listed := v_listed + 1;
DBMS_OUTPUT.PUT_LINE(e.full_name || ' | Salary: ' || e.salary ||
' | Above average by: ' ||
ROUND(e.salary - v_avg, 2));
END LOOP;

IF v_listed = 0 THEN
DBMS_OUTPUT.PUT_LINE('No employee earns above the average');
END IF;
v_total := v_total + v_listed;
END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/
-- =================================================
-- TASK E1: One Cursor, Three Reports (SYS_REFCURSOR)
-- Students: Ange, Chrissie | ID: 20252SEN323, 20251SEN068
-- =================================================
-- In this block we used one SYS_REFCURSOR variable to serve three different
-- reports. The variable v_report chooses the report: IF/ELSIF decides which
-- query is attached to the cursor with OPEN ... FOR. HONOURS lists students
-- with a GPA of 3.7 or more, PROBATION lists those below 3.0, and NEW_INTAKE
-- lists students enrolled from 2024-09-01. All three queries return the same
-- four columns, so one set of variables and one FETCH loop can read any of
-- them. If the report name is unknown we print a message, and the cursor is
-- only read when %ISOPEN is TRUE. After the loop we print %ROWCOUNT and close
-- the cursor and the EXCEPTION section closes it if an error occurs.

SET SERVEROUTPUT ON;
DECLARE
c_report SYS_REFCURSOR;
v_report VARCHAR2(20) := 'HONOURS';   
v_id students.student_id%TYPE;
v_name VARCHAR2(100);
v_gpa students.gpa%TYPE;
v_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
OPEN c_report FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM   students
WHERE  gpa >= 3.7
ORDER BY gpa DESC;
ELSIF v_report = 'PROBATION' THEN
OPEN c_report FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM   students
WHERE  gpa < 3.0
ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN c_report FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
FROM   students
WHERE  enrollment_date >= DATE '2024-09-01'
ORDER BY enrollment_date DESC;
ELSE
DBMS_OUTPUT.PUT_LINE('Unknown report type');
END IF;

IF c_report%ISOPEN THEN
DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);
LOOP
FETCH c_report INTO v_id, v_name, v_gpa, v_date;
EXIT WHEN c_report%NOTFOUND;
DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
TO_CHAR(v_date, 'YYYY-MM-DD'));
END LOOP;
DBMS_OUTPUT.PUT_LINE('Rows: ' || c_report%ROWCOUNT);
CLOSE c_report;
END IF;

EXCEPTION
WHEN OTHERS THEN
IF c_report%ISOPEN THEN
CLOSE c_report;
END IF;
DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ======================================================
-- TASK F1: Score curve For Introduction to Programming
-- Students: Ange, Chrissie | ID: 20251SEN323, 20251SEN068
-- ======================================================
-- In this block we declared a cursor with FOR UPDATE OF score, grade, which
-- locks the selected rows (graded enrollments of course 101 with a score
-- below 80) so they can be changed safely through the cursor. In the cursor
-- FOR loop we add 3 points to each score, using LEAST so it never goes above
-- 100 and a CASE expression works out the new letter grade from the new
-- score. UPDATE ... WHERE CURRENT OF c_curve changes the row the cursor is
-- currently on. For every student we print the old score and grade next to
-- the new ones and we count the curved enrollments. ROLLBACK at the end
-- undoes all the changes so the real data is not altered

    SET SERVEROUTPUT ON;
DECLARE
CURSOR c_curve IS
SELECT student_id, score, grade
FROM   enrollments
WHERE  course_id = 101
AND score IS NOT NULL
AND score < 80
FOR UPDATE OF score, grade;

v_new_score enrollments.score%TYPE;
v_new_grade enrollments.grade%TYPE;
v_count NUMBER := 0;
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

DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score || 
' (' || r.grade || ') -> ' || v_new_score ||
' (' || v_new_grade || ')');
END LOOP;

DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- =====================================================
-- TASK G1: Computer Science Course Performance Report
-- Students: Ange, Chrissie | ID: 20251SEM323, 20251SEN068
-- ======================================================
-- In this block we combined two cursors. The outer cursor lists the Computer
-- Science courses in course code order and is handled manually with OPEN,
-- FETCH and CLOSE. The inner cursor takes a course id as a parameter and
-- returns the students enrolled in that course with their scores. For each
-- course we ran the inner cursor twice: the first pass counts the enrolled
-- and graded students and finds the sum, minimum and maximum score, which
-- gives the average. A CASE expression then labels the course as Strong
-- (85 or more), Satisfactory (75 or more), Needs Attention, or No results yet
-- when nothing is graded. We also keep track of the course with the highest
-- average. The second pass can only start once the average is known, and it
-- prints the students scoring below that average and counts them. After the
-- last course a summary prints the number of courses, the course with the
-- highest average and the total number of below-average students. The
-- EXCEPTION section closes the outer cursor if an error occurs.


set serveroutput on;
DECLARE
-- outer cursor: Computer Science courses in course_code order
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor, max_students
FROM  courses
WHERE department = 'Computer Science'
ORDER BY course_code;

-- inner cursor with a parameter: the enrollments of one course
CURSOR c_enroll (p_course_id enrollments.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
e.score
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY e.score DESC NULLS LAST;

r_course c_courses%ROWTYPE;

v_enrolled NUMBER;
v_graded NUMBER;
v_sum NUMBER;
v_min NUMBER;
v_max NUMBER;
v_avg NUMBER;
v_label VARCHAR2(20);
v_below NUMBER;

v_courses NUMBER := 0;
v_total_below NUMBER := 0;
v_best_avg NUMBER;
v_best_code courses.course_code%TYPE;
BEGIN
OPEN c_courses;
LOOP
FETCH c_courses INTO r_course;
EXIT WHEN c_courses%NOTFOUND;

v_courses := v_courses + 1;
v_enrolled := 0;
v_graded := 0;
v_sum := 0;
v_min := NULL;
v_max := NULL;
v_avg := NULL;
v_below := 0;

    -- first pass: collect the figures
FOR r IN c_enroll(r_course.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum := v_sum + r.score;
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
END IF;

v_label := CASE
WHEN v_graded = 0 THEN 'No results yet'
WHEN v_avg >= 85  THEN 'Strong'
WHEN v_avg >= 75  THEN 'Satisfactory'
ELSE 'Needs Attention'
END;
-- keep the course with the highest average
IF v_avg IS NOT NULL AND (v_best_avg IS NULL OR v_avg > v_best_avg) THEN
v_best_avg  := v_avg;
v_best_code := r_course.course_code;
END IF;

DBMS_OUTPUT.PUT_LINE('=== ' || r_course.course_code || ' - ' ||
r_course.course_name || ' ===');
DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor);
DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || '/' ||
r_course.max_students || ' | Graded: ' || v_graded);

IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max ||
' | Average: ' || ROUND(v_avg, 1));
ELSE
DBMS_OUTPUT.PUT_LINE('Min/Max/Average: no graded scores');
END IF;
DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);

-- second pass: print the students below the average
IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('Below average:');
FOR r IN c_enroll(r_course.course_id) LOOP
IF r.score IS NOT NULL AND r.score < v_avg THEN
v_below := v_below + 1;
DBMS_OUTPUT.PUT_LINE('  - ' || r.full_name || ' (' || r.score || ')');
END IF;
END LOOP;
IF v_below = 0 THEN
DBMS_OUTPUT.PUT_LINE('  (none)');
END IF;
END IF;

v_total_below := v_total_below + v_below;
DBMS_OUTPUT.PUT_LINE('');
END LOOP;
CLOSE c_courses;

-- summary after the last course
DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
IF v_best_code IS NOT NULL THEN
DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' ||
ROUND(v_best_avg, 1) || ')');
ELSE
DBMS_OUTPUT.PUT_LINE('Highest average: no graded courses');
END IF;
DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);

EXCEPTION
WHEN OTHERS THEN
IF c_courses%ISOPEN THEN
CLOSE c_courses;
END IF;
DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/
