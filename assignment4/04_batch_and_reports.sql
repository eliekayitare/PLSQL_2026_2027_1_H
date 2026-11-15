-- 04_batch_and_reports.sql (Phase 3)

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student who has
--            at least p_min_graded graded courses
-- Params   : p_min_graded IN NUMBER DEFAULT 1,
--            p_changed    OUT NUMBER,
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to recalculate the GPAs of all Active students in
-- one call. A cursor FOR loop goes through every student whose status is
-- 'Active'. For each one I count the graded courses (score IS NOT NULL, the
-- same condition R7 uses) and I only continue when the count is at least
-- p_min_graded, so the default of 1 includes everyone with a graded course
-- and 3 keeps only students with three or more. I call pr_recalculate_gpa
-- for the calculation, the update and the log, so I do not repeat that
-- logic here. If the old GPA is NULL or different from the new one, I add 1
-- to p_changed; otherwise I add 1 to p_unchanged. Students below the minimum
-- are skipped and counted in neither. Both counters start at 0, because an
-- OUT parameter has no value until it is assigned. There is no COMMIT or
-- ROLLBACK (R9), so the calling program decides whether to keep the changes.

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (p_min_graded IN  NUMBER DEFAULT 1,
p_changed OUT NUMBER,
p_unchanged OUT NUMBER)
IS
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
v_graded NUMBER;
BEGIN
p_changed := 0;
p_unchanged := 0;
FOR r IN (SELECT student_id FROM students WHERE status = 'Active') LOOP
SELECT COUNT(*) INTO v_graded
FROM enrollments
WHERE  student_id = r.student_id AND score IS NOT NULL;
IF v_graded >= p_min_graded THEN
pr_recalculate_gpa(r.student_id, v_old, v_new);
IF v_old IS NULL OR v_old <> v_new THEN
p_changed := p_changed + 1;
ELSE
p_unchanged := p_unchanged + 1;
END IF;
END IF;
END LOOP;
END pr_recalculate_all_gpas;
/

-- testing 3.1 (pr_recalculate_all_gpas): I call the procedure twice to show
-- the default value and named notation. In the first call I leave out
-- p_min_graded, so the DEFAULT of 1 is used and every Active student with at
-- least one graded course is recalculated. In the second call I use named
-- notation (p_min_graded => 3), so only Active students with three or more
-- graded courses are included. In both calls the OUT parameters p_changed and
-- p_unchanged come back in my variables v_changed and v_unchanged, and I print
-- them with DBMS_OUTPUT. I put a ROLLBACK after each call in this test block
-- (never inside the procedure, because of R9) so that the second call starts
-- from the same data as the first and the two results can be compared. The
-- ROLLBACK also leaves my tables unchanged for the other tests.
SET SERVEROUTPUT ON
DECLARE
v_changed NUMBER;
v_unchanged NUMBER;
BEGIN
pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Default : changed=' || v_changed || ', unchanged=' || v_unchanged);
ROLLBACK;
pr_recalculate_all_gpas(p_min_graded => 3,
p_changed => v_changed,
p_unchanged => v_unchanged);
DBMS_OUTPUT.PUT_LINE('Min 3   : changed=' || v_changed || ', unchanged=' || v_unchanged);
ROLLBACK;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints a report of courses with seats, graded count,
--            average score and grade distribution, plus a department total
-- Params   : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules    : R3, R6, R9
-- Author   : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to print a report for one department, or for all
-- of them when no department is given. I used two cursors: the outer one
-- (OPEN, FETCH, CLOSE) gives me the courses, and the inner one gives me the
-- enrollments of a single course. The inner cursor has a parameter,
-- p_course_id, which I fill with the course I am currently on, so each
-- course only sees its own enrollments. At the start of every course I
-- reset the counters, otherwise the numbers of one course would carry over
-- to the next. For each graded score I add to the count and the sum, and a
-- CASE on fn_letter_grade adds 1 to A, B, C, D or F, so the grade limits
-- (R6) stay in that one function. The seats left come from fn_seats_left
-- instead of a new query (R3). When a course has no graded score I print
-- 'N/A' instead of dividing by zero. The totals are added up course by
-- course and printed on the last line. The procedure only prints, and
-- there is no COMMIT or ROLLBACK (R9).
CREATE OR REPLACE PROCEDURE pr_course_report (p_department IN VARCHAR2 DEFAULT NULL)
IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor
FROM courses
WHERE  p_department IS NULL OR department = p_department
ORDER BY course_code;
CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
SELECT score
FROM enrollments
WHERE course_id = p_course_id;
v_course c_courses%ROWTYPE;
v_graded NUMBER;
v_sum NUMBER;
v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
v_tot_courses NUMBER := 0;
v_tot_graded NUMBER := 0;
v_tot_sum NUMBER := 0;
BEGIN

DBMS_OUTPUT.PUT_LINE('=== Course report: ' || NVL(p_department, 'All departments') || ' ===');
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;
v_graded := 0; v_sum := 0;
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
FOR r IN c_enr(v_course.course_id) LOOP
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum := v_sum + r.score;
CASE fn_letter_grade(r.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
ELSE v_f := v_f + 1;
END CASE;
END IF;
END LOOP;
DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
' | Instructor: ' || v_course.instructor);
DBMS_OUTPUT.PUT_LINE('   Seats left: ' || fn_seats_left(v_course.course_id) ||
' | Graded: ' || v_graded ||
' | Average: ' || CASE WHEN v_graded > 0
THEN TO_CHAR(ROUND(v_sum / v_graded, 2))
ELSE 'N/A' END);
DBMS_OUTPUT.PUT_LINE('   A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
' D=' || v_d || ' F=' || v_f);
v_tot_courses := v_tot_courses + 1;
v_tot_graded := v_tot_graded + v_graded;
v_tot_sum := v_tot_sum + v_sum;
END LOOP;
CLOSE c_courses;
DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_tot_courses || ' courses, ' || 
v_tot_graded || ' graded, average ' ||
CASE WHEN v_tot_graded > 0
THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2))
ELSE 'N/A' END);
END pr_course_report;
/

-- Task 3.2 (testing pr_course_report): I call the report three times to show the
-- three ways of passing the parameter. The first call uses positional notation,
-- so 'Computer Science' goes to p_department because it is the first (and only)
-- parameter. The second call uses named notation (p_department => 'English'),
-- where I say the parameter name explicitly. The third call gives no argument at
-- all, so the DEFAULT NULL is used and the report covers every department. I run
-- SET SERVEROUTPUT ON first so the DBMS_OUTPUT lines are shown.

SET SERVEROUTPUT ON
BEGIN
pr_course_report('Computer Science');           
pr_course_report(p_department => 'English');   
pr_course_report;                               
END;
/

