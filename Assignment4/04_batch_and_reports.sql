-- PHASE3
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at
-- least p_min_graded graded courses
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
-- p_changed OUT NUMBER
--   p_unchanged OUT NUMBER
-- Rules: R7, R8 (both via pr_recalculate_gpa), R9
-- Author: Ikirezi Ange Monia | ID: 20251SEN323
-- ===============================================
-- This procedure recalculates the GPA of active students who meet the minimum number of graded courses
-- I used a cursor to go through active students and called pr_recalculate_gpa for each eligible student
-- I also counted how many GPAs changed and remained unchanged
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas ( p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged  OUT NUMBER )
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;
 
    FOR r_student IN (
        SELECT s.student_id,
               (SELECT COUNT(*)
                FROM   enrollments e
                WHERE  e.student_id = s.student_id
                AND    e.score IS NOT NULL) AS graded_count
        FROM   students s
        WHERE  s.status = 'Active'
        ORDER  BY s.student_id
    ) LOOP
        IF r_student.graded_count >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);
 
            IF (v_old_gpa IS NULL AND v_new_gpa IS NULL)
               OR v_old_gpa = v_new_gpa THEN
                p_unchanged := p_unchanged + 1;
            ELSE
                p_changed := p_changed + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/
SHOW ERRORS
-- ==============================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a per-course report (instructor, seats left, graded,
-- average score, grade distribution) and department totals
-- Params: p_department IN departments.department_name%TYPE DEFAULT NULL
-- (NULL = all departments)
-- Rules: R3 (via fn_seats_left), R6 (via fn_letter_grade)
-- Author: Ikirezi Ange Monia | ID: 20251SEN323
-- ===============================================
-- This procedure generates a report showing course instructors, available seats, graded students, average scores, and grade distribution
-- I used an outer cursor to process courses and an inner cursor to check their scores
-- I also calculated department totals and allowed the report to display one department or all departments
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
SHOW ERRORS
-- =========================================
-- Test calls
--========================================
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
-- 1) default p_min_graded (1); OUT params passed by name
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;
 
-- 2) named notation at least 3 graded courses
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('p_min_graded => 3     : changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;
END;
/
 
-- ---------------------------------------------------------------------
-- Tests for pr_course_report
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
pr_course_report('Computer Science');           
pr_course_report(p_department => 'English');   
pr_course_report;                               
END;
/