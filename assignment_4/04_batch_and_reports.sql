-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Script  : 04_batch_and_reports.sql  (Phase 3)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of all Active students who have
--           at least p_min_graded graded courses
-- Params  : p_min_graded IN NUMBER DEFAULT 1
--           p_changed    OUT NUMBER (how many GPAs changed)
--           p_unchanged  OUT NUMBER (how many stayed the same)
-- Rules   : R1, R7, R8, R9 (it calls pr_recalculate_gpa)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) AS
    v_old    NUMBER;
    v_new    NUMBER;
    v_graded NUMBER;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;
    FOR r IN (SELECT student_id FROM students WHERE UPPER(status) = 'ACTIVE') LOOP
        SELECT COUNT(*) INTO v_graded
        FROM enrollments
        WHERE student_id = r.student_id AND score IS NOT NULL;
        IF v_graded >= p_min_graded THEN
            pr_recalculate_gpa(r.student_id, v_old, v_new);
            IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- Tests (I added a ROLLBACK after each call so the data is not changed)
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- TEST 1: Default Parameter (p_min_graded = 1) ---');
    BEGIN
        pr_recalculate_all_gpas(
            p_changed   => v_changed,
            p_unchanged => v_unchanged
        );
        DBMS_OUTPUT.PUT_LINE('Changed GPAs: ' || v_changed);
        DBMS_OUTPUT.PUT_LINE('Unchanged GPAs: ' || v_unchanged);
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('ERROR OCCURRED!');
            DBMS_OUTPUT.PUT_LINE('Error Code: ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Error Message: ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE('Error Location:');
            DBMS_OUTPUT.PUT_LINE(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE);
    END;
    DBMS_OUTPUT.PUT_LINE(CHR(10));
    DBMS_OUTPUT.PUT_LINE('--- TEST 2: Named Notation (p_min_graded = 3) ---');
    BEGIN
        pr_recalculate_all_gpas(
            p_min_graded => 3,
            p_changed    => v_changed,
            p_unchanged  => v_unchanged
        );
        DBMS_OUTPUT.PUT_LINE('Changed GPAs: ' || v_changed);
        DBMS_OUTPUT.PUT_LINE('Unchanged GPAs: ' || v_unchanged);
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('ERROR OCCURRED!');
            DBMS_OUTPUT.PUT_LINE('Error Code: ' || SQLCODE);
            DBMS_OUTPUT.PUT_LINE('Error Message: ' || SQLERRM);
            DBMS_OUTPUT.PUT_LINE('Error Location:');
            DBMS_OUTPUT.PUT_LINE(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE);
    END;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report for each course (instructor, seats left,
--           graded count, average, A-F counts) and a department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
-- Rules   : R3 (fn_seats_left), R6 (grade bands)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
) AS
    -- Explicit outer cursor for courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department
        FROM courses
        WHERE (p_department IS NULL OR department = p_department);
    -- Inner parameterized cursor for enrollments
    CURSOR c_enrollments (cp_course_id NUMBER) IS
        SELECT score 
        FROM enrollments 
        WHERE course_id = cp_course_id;
    -- Local variables for fetching outer cursor
    v_course_id     courses.course_id%TYPE;
    v_course_code   courses.course_code%TYPE;
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_department    courses.department%TYPE;
    -- Local counters & variables
    v_graded_count  NUMBER;
    v_total_score   NUMBER;
    v_avg_score     NUMBER;
    v_count_a       NUMBER;
    v_count_b       NUMBER;
    v_count_c       NUMBER;
    v_count_d       NUMBER;
    v_count_f       NUMBER;
    -- Department total counter
    v_dept_total    NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('          COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('==================================================');
    -- Open explicit outer cursor
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_instructor, v_department;
        EXIT WHEN c_courses%NOTFOUND;
        -- Count each course processed
        v_dept_total := v_dept_total + 1;
        -- Reset counters for the current course
        v_graded_count := 0;
        v_total_score  := 0;
        v_count_a      := 0;
        v_count_b      := 0;
        v_count_c      := 0;
        v_count_d      := 0;
        v_count_f      := 0;
        -- Inner cursor loop for enrollments
        FOR r_enroll IN c_enrollments(v_course_id) LOOP
            IF r_enroll.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_total_score  := v_total_score + r_enroll.score;
                -- Grade distribution using CASE statement (Rule R6)
                CASE 
                    WHEN r_enroll.score >= 90 THEN v_count_a := v_count_a + 1;
                    WHEN r_enroll.score >= 80 THEN v_count_b := v_count_b + 1;
                    WHEN r_enroll.score >= 70 THEN v_count_c := v_count_c + 1;
                    WHEN r_enroll.score >= 60 THEN v_count_d := v_count_d + 1;
                    ELSE v_count_f := v_count_f + 1; -- Below 60
                END CASE;
            END IF;
        END LOOP;
        -- Calculate average score safely (avoiding division by zero)
        IF v_graded_count > 0 THEN
            v_avg_score := ROUND(v_total_score / v_graded_count, 2);
        ELSE
            v_avg_score := 0;
        END IF;
        -- Print course details
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor || ' | Seats Left: ' || fn_seats_left(v_course_id));
        DBMS_OUTPUT.PUT_LINE('Graded Students: ' || v_graded_count || ' | Avg Score: ' || v_avg_score);
        DBMS_OUTPUT.PUT_LINE('Grade Distribution -> A: ' || v_count_a || ', B: ' || v_count_b || ', C: ' || v_count_c || ', D: ' || v_count_d || ', F: ' || v_count_f);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    END LOOP;
    CLOSE c_courses;
    -- Print department total summary line
    DBMS_OUTPUT.PUT_LINE('Total Courses in ' || NVL(p_department, 'All Departments') || ': ' || v_dept_total);
    DBMS_OUTPUT.PUT_LINE('==================================================');
END pr_course_report;
/

BEGIN
    -- 1. Positional notation for 'Computer Science'
    DBMS_OUTPUT.PUT_LINE(CHR(10));
    pr_course_report('Computer Science');
    -- 2. Named notation for 'English'
    DBMS_OUTPUT.PUT_LINE(CHR(10));
    pr_course_report(p_department => 'English');
    -- 3. No argument (defaults to NULL / all departments)
    DBMS_OUTPUT.PUT_LINE(CHR(10));
    pr_course_report();
END;
/
