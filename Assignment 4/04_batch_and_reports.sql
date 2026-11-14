-- PHASE 3: BATCH PROCESSING AND REPORTS WITH CURSORS
-- ============================================================

-- ============================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : Recalculates GPAs for Active students who have at
--           least p_min_graded graded courses.
-- Params  : p_min_graded IN NUMBER DEFAULT 1
--           p_changed OUT NUMBER
--           p_unchanged OUT NUMBER
-- Returns : Counts through OUT parameters
-- Rules   : R7, R8, R9
-- Cursor  : Cursor FOR loop
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
p_changed := 0;
p_unchanged := 0;
    FOR r_student IN (
        SELECT s.student_id
        FROM students s
        WHERE s.status = 'Active'
          AND (
              SELECT COUNT(*)
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.score IS NOT NULL
          ) >= p_min_graded
        ORDER BY s.student_id
    )
    LOOP

        pr_recalculate_gpa(
            r_student.student_id,
            v_old_gpa,
            v_new_gpa
        );

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END;
/


-- ============================================================
-- PROCEDURE: pr_course_report
-- Purpose : Prints a course report using explicit outer and
--           parameterized inner cursors.
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Returns : Printed report through DBMS_OUTPUT
-- Rules   : R3, R6, R9
-- Cursor  : Explicit outer cursor + parameterized inner cursor
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    CURSOR c_courses IS
        SELECT
            course_id,
            course_code,
            course_name,
            instructor,
            department
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY course_code;


    CURSOR c_enrollments (
        p_course_id courses.course_id%TYPE
    ) IS
        SELECT
            enrollment_id,
            score,
            grade
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = 'Active'
        ORDER BY enrollment_id;
v_course  c_courses%ROWTYPE;
    v_enrollment   c_enrollments%ROWTYPE;

    v_graded_count NUMBER;
    v_score_total  NUMBER;
    v_average      NUMBER;
    v_a_count NUMBER;
    v_b_count NUMBER;
    v_c_count NUMBER;
    v_d_count NUMBER;
    v_f_count NUMBER;
    
    v_total_courses NUMBER := 0;
    v_total_graded  NUMBER := 0;
    v_total_score   NUMBER := 0;
    v_total_a       NUMBER := 0;
    v_total_b       NUMBER := 0;
    v_total_c       NUMBER := 0;
    v_total_d       NUMBER := 0;
    v_total_f       NUMBER := 0;

BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================');
    DBMS_OUTPUT.PUT_LINE(
        'COURSE REPORT - ' ||
        NVL(p_department, 'ALL DEPARTMENTS')
    );
    DBMS_OUTPUT.PUT_LINE('================================================');

    OPEN c_courses;

    LOOP

        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;
        v_total_courses := v_total_courses + 1;
        v_graded_count := 0;
        v_score_total := 0;
        v_a_count := 0;
        v_b_count := 0;
        v_c_count := 0;
        v_d_count := 0;
        v_f_count := 0;
       
        OPEN c_enrollments(v_course.course_id);
        LOOP
            FETCH c_enrollments INTO v_enrollment;
            EXIT WHEN c_enrollments%NOTFOUND;

            IF v_enrollment.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_score_total := v_score_total + v_enrollment.score;
                CASE v_enrollment.grade
                    WHEN 'A' THEN
                        v_a_count := v_a_count + 1;
                    WHEN 'B' THEN
                        v_b_count := v_b_count + 1;
                    WHEN 'C' THEN
                        v_c_count := v_c_count + 1;
                    WHEN 'D' THEN
                        v_d_count := v_d_count + 1;
                    WHEN 'F' THEN
                        v_f_count := v_f_count + 1;
                END CASE;
            END IF;
        END LOOP;

        CLOSE c_enrollments;

        IF v_graded_count > 0 THEN
            v_average := ROUND(
                v_score_total / v_graded_count,
                2
            );
        ELSE
            v_average := NULL;
        END IF;

        v_total_graded := v_total_graded + v_graded_count;
        v_total_score := v_total_score + v_score_total;
        v_total_a := v_total_a + v_a_count;
        v_total_b := v_total_b + v_b_count;
        v_total_c := v_total_c + v_c_count;
        v_total_d := v_total_d + v_d_count;
        v_total_f := v_total_f + v_f_count;

        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course.course_code ||
            ' - ' || v_course.course_name
        );

        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || v_course.instructor
        );

        DBMS_OUTPUT.PUT_LINE(
            'Seats left: ' || fn_seats_left(v_course.course_id)
        );

        DBMS_OUTPUT.PUT_LINE(
            'Graded: ' || v_graded_count
        );
        
        DBMS_OUTPUT.PUT_LINE(
            'Average score: ' || NVL(TO_CHAR(v_average), 'N/A')
        );

        DBMS_OUTPUT.PUT_LINE(
            'Grades: A=' || v_a_count ||
            ' B=' || v_b_count ||
            ' C=' || v_c_count ||
            ' D=' || v_d_count ||
            ' F=' || v_f_count
        );

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
    END LOOP;
    CLOSE c_courses;

    IF v_total_graded > 0 THEN
        v_average := ROUND(
            v_total_score / v_total_graded,
            2
        );
    ELSE
        v_average := NULL;
    END IF;

    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL');
    DBMS_OUTPUT.PUT_LINE('Courses: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Graded: ' || v_total_graded);
    DBMS_OUTPUT.PUT_LINE(
        'Average score: ' || NVL(TO_CHAR(v_average), 'N/A')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Grades: A=' || v_total_a ||
        ' B=' || v_total_b ||
        ' C=' || v_total_c ||
        ' D=' || v_total_d ||
        ' F=' || v_total_f
    );
    DBMS_OUTPUT.PUT_LINE('================================================');

EXCEPTION
    WHEN OTHERS THEN
        IF c_enrollments%ISOPEN THEN
            CLOSE c_enrollments;
        END IF;

        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;

        RAISE;
END;
/

SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE(
        'Default p_min_graded: changed=' || v_changed ||
        ', unchanged=' || v_unchanged
    );

    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed    => v_changed,
        p_unchanged  => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE(
        'p_min_graded=3: changed=' || v_changed ||
        ', unchanged=' || v_unchanged
    );
END;
/

BEGIN
    pr_course_report('Computer Science');
END;
/

BEGIN
    pr_course_report(
        p_department => 'English'
    );
END;
/

BEGIN
    pr_course_report;
END;
/