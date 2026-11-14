-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Phase 3: Batch Processing and Reports with Cursors
-- Author :IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at
--           least p_min_graded graded courses
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER  (GPAs that changed)
--           p_unchanged  OUT NUMBER  (GPAs that stayed the same)
-- Rules   : R1 (Active only), R7 + R8 (via pr_recalculate_gpa), R9
-- Author  :IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    CURSOR c_students IS
        SELECT s.student_id,
               (SELECT COUNT(e.score)
                FROM   enrollments e
                WHERE  e.student_id = s.student_id) AS graded_count
        FROM   students s
        WHERE  s.status = 'Active'
        ORDER  BY s.student_id;

    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r_student IN c_students LOOP
        IF r_student.graded_count >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

            IF (v_old_gpa = v_new_gpa)
               OR (v_old_gpa IS NULL AND v_new_gpa IS NULL) THEN
                p_unchanged := p_unchanged + 1;
            ELSE
                p_changed := p_changed + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints, per course, the instructor, seats left, number
--           graded, average score and A-F distribution, followed by a
--           total line for each department
-- Params  : p_department IN courses.department%TYPE DEFAULT NULL
--           (NULL = all departments)
-- Rules   : R3 (via fn_seats_left), R6 (via fn_letter_grade)
-- Author  :IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
)
IS
    -- outer cursor: explicit OPEN / FETCH / CLOSE
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department
        FROM   courses
        WHERE  p_department IS NULL
        OR     department = p_department
        ORDER  BY department, course_code;

    -- inner cursor with a parameter
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    r_course   c_courses%ROWTYPE;
    v_dept     courses.department%TYPE;
    v_courses  NUMBER := 0;

    -- per-course counters
    v_graded   NUMBER;
    v_sum      NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

    -- per-department counters
    t_seats    NUMBER;
    t_graded   NUMBER;
    t_sum      NUMBER;
    t_a NUMBER; t_b NUMBER; t_c NUMBER; t_d NUMBER; t_f NUMBER;
    t_courses  NUMBER;

    PROCEDURE print_dept_total IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 78, '-'));
        DBMS_OUTPUT.PUT_LINE('TOTAL ' || v_dept || ': ' || t_courses || ' course(s)'
            || ' | seats left ' || t_seats
            || ' | graded ' || t_graded
            || ' | avg ' || NVL(TO_CHAR(ROUND(t_sum / NULLIF(t_graded, 0), 2)), 'n/a')
            || ' | A ' || t_a || ' B ' || t_b || ' C ' || t_c
            || ' D ' || t_d || ' F ' || t_f);
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 78, '='));
    END print_dept_total;
BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 78, '='));

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO r_course;
        EXIT WHEN c_courses%NOTFOUND;

        -- department break: close the previous department, open the next
        IF v_dept IS NULL OR v_dept != r_course.department THEN
            IF v_dept IS NOT NULL THEN
                print_dept_total;
            END IF;
            v_dept    := r_course.department;
            t_courses := 0; t_seats := 0; t_graded := 0; t_sum := 0;
            t_a := 0; t_b := 0; t_c := 0; t_d := 0; t_f := 0;
            DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept);
        END IF;

        v_graded := 0; v_sum := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        FOR r_enr IN c_enrollments(r_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum    := v_sum + r_enr.score;
                CASE fn_letter_grade(r_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    ELSE          v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('  ' || r_course.course_code || ' - ' || r_course.course_name
                             || ' (' || r_course.instructor || ')');
        DBMS_OUTPUT.PUT_LINE('     seats left ' || fn_seats_left(r_course.course_id)
            || ' | graded ' || v_graded
            || ' | avg ' || NVL(TO_CHAR(ROUND(v_sum / NULLIF(v_graded, 0), 2)), 'n/a')
            || ' | A ' || v_a || ' B ' || v_b || ' C ' || v_c
            || ' D ' || v_d || ' F ' || v_f);

        v_courses := v_courses + 1;
        t_courses := t_courses + 1;
        t_seats   := t_seats + NVL(fn_seats_left(r_course.course_id), 0);
        t_graded  := t_graded + v_graded;
        t_sum     := t_sum + v_sum;
        t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
        t_d := t_d + v_d; t_f := t_f + v_f;
    END LOOP;
    CLOSE c_courses;

    IF v_courses = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No courses found for department ' || p_department);
    ELSE
        print_dept_total;
    END IF;
END pr_course_report;
/

-- ============================================================
-- Phase 3 tests
-- ============================================================

-- 3.1 default p_min_graded (= 1), then undo
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1 graded) : changed ' || v_changed
                         || ', unchanged ' || v_unchanged);
END;
/
ROLLBACK;

-- 3.1 named notation p_min_graded => 3, then undo
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('p_min_graded => 3      : changed ' || v_changed
                         || ', unchanged ' || v_unchanged);
END;
/
ROLLBACK;

-- 3.2 positional notation
BEGIN
    pr_course_report('Computer Science');
END;
/

-- 3.2 named notation
BEGIN
    pr_course_report(p_department => 'English');
END;
/

-- 3.2 no argument (all departments)
BEGIN
    pr_course_report;
END;
/