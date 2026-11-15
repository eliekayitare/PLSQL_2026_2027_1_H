SET SERVEROUTPUT ON;

-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- FILE : 04_batch_and_reports.sql
-- PHASE 3: BATCH PROCESSING AND REPORTS
-- Author: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================


-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- PHASE 3: BATCH PROCESSING AND REPORTS WITH CURSORS

-- ============================================================


-- ============================================================
-- PHASE 3.1: PROCEDURE pr_recalculate_all_gpas
--
-- Purpose:
-- Recalculates the GPA of all active students who have at
-- least the required number of graded courses.
--
-- Parameters:
-- p_min_graded IN NUMBER DEFAULT 1
-- p_changed    OUT NUMBER
-- p_unchanged  OUT NUMBER
--
-- Returns:
-- Number of students whose GPA changed and remained the same.
--
-- Rules: R7, R8, R9
--
-- Cursor:
-- Uses a cursor FOR loop to process active students.
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS

    -- Cursor to select all active students.

    CURSOR c_active_students IS
        SELECT student_id
        FROM students
        WHERE status = 'Active';

    v_graded_count NUMBER;
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;

BEGIN

    -- Initialize the counters.

    p_changed := 0;
    p_unchanged := 0;


    -- Process each active student.

    FOR student_rec IN c_active_students LOOP

        -- Count the student's graded courses.

        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = student_rec.student_id
          AND score IS NOT NULL;


        -- Process only students meeting the minimum requirement.

        IF v_graded_count >= p_min_graded THEN

            -- Recalculate GPA using the existing procedure.

            pr_recalculate_gpa(
                student_rec.student_id,
                v_old_gpa,
                v_new_gpa
            );


            -- Count whether the GPA changed or stayed the same.

            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN

                p_changed := p_changed + 1;

            ELSE

                p_unchanged := p_unchanged + 1;

            END IF;

        END IF;

    END LOOP;

END;
/


-- ============================================================
-- TEST 3.1 (A): TEST pr_recalculate_all_gpas
--
-- Description:
-- Calls the procedure using its default minimum of one
-- graded course and displays the results.
-- ============================================================

DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;

BEGIN

    pr_recalculate_all_gpas(
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('--- DEFAULT GPA RECALCULATION ---');

    DBMS_OUTPUT.PUT_LINE(
        'GPAs Changed: ' || v_changed
    );

    DBMS_OUTPUT.PUT_LINE(
        'GPAs Unchanged: ' || v_unchanged
    );

END;
/


-- ============================================================
-- TEST 3.1 (B): TEST USING NAMED NOTATION
--
-- Description:
-- Calls the procedure with a minimum of three graded
-- courses using named parameter notation.
-- ============================================================

DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;

BEGIN

    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('--- MINIMUM THREE GRADED COURSES ---');

    DBMS_OUTPUT.PUT_LINE(
        'GPAs Changed: ' || v_changed
    );

    DBMS_OUTPUT.PUT_LINE(
        'GPAs Unchanged: ' || v_unchanged
    );

END;
/


-- ============================================================
-- PHASE 3.2: PROCEDURE pr_course_report
--
-- Purpose:
-- Generates a detailed report for courses in a department
-- or for all departments when no department is provided.
--
-- Parameter:
-- p_department IN VARCHAR2 DEFAULT NULL
--
-- Returns:
-- Course information, instructor, remaining seats,
-- number graded, average score and grade distribution.
--
-- Cursors:
-- 1. Explicit outer cursor for courses.
-- 2. Parameterized inner cursor for enrollments.
--
-- Rules: R3, R6, R7, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS

    -- Outer cursor: retrieves courses in the selected department.

    CURSOR c_courses IS
        SELECT
            course_id,
            course_code,
            course_name,
            instructor
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY course_code;


    -- Inner parameterized cursor: retrieves enrollments
    -- belonging to the current course.

    CURSOR c_enrollments (
        p_course_id courses.course_id%TYPE
    )
    IS
        SELECT
            score,
            grade
        FROM enrollments
        WHERE course_id = p_course_id;


    -- Variables used to receive course information
    -- fetched by the outer cursor.

    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;


    -- Variables for course-level calculations.

    v_seats_left NUMBER;
    v_graded NUMBER;
    v_total_enrollments NUMBER;
    v_total_score NUMBER;
    v_average NUMBER;

    v_A NUMBER;
    v_B NUMBER;
    v_C NUMBER;
    v_D NUMBER;
    v_F NUMBER;


    -- Variables for department-level totals.

    v_total_courses NUMBER := 0;
    v_department_enrollments NUMBER := 0;
    v_department_graded NUMBER := 0;
    v_department_score NUMBER := 0;

    v_department_A NUMBER := 0;
    v_department_B NUMBER := 0;
    v_department_C NUMBER := 0;
    v_department_D NUMBER := 0;
    v_department_F NUMBER := 0;

    v_department_average NUMBER;

BEGIN

    DBMS_OUTPUT.PUT_LINE('==========================================');

    DBMS_OUTPUT.PUT_LINE('          AUCA COURSE REPORT');

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || NVL(p_department, 'ALL DEPARTMENTS')
    );

    DBMS_OUTPUT.PUT_LINE('==========================================');


    -- Open the explicit outer cursor.

    OPEN c_courses;


    -- Fetch each course from the outer cursor.

    LOOP

        FETCH c_courses INTO
            v_course_id,
            v_course_code,
            v_course_name,
            v_instructor;

        EXIT WHEN c_courses%NOTFOUND;


        -- Initialize course-level counters.

        v_seats_left := fn_seats_left(v_course_id);

        v_graded := 0;
        v_total_enrollments := 0;
        v_total_score := 0;
        v_average := NULL;

        v_A := 0;
        v_B := 0;
        v_C := 0;
        v_D := 0;
        v_F := 0;


        -- Open the inner cursor for the current course.

        FOR enrollment_rec IN c_enrollments(v_course_id) LOOP

            v_total_enrollments := v_total_enrollments + 1;


            -- Calculate the average using graded scores only.

            IF enrollment_rec.score IS NOT NULL THEN

                v_graded := v_graded + 1;

                v_total_score :=
                    v_total_score + enrollment_rec.score;

            END IF;


            -- Count the letter grade using CASE.

            CASE enrollment_rec.grade

                WHEN 'A' THEN
                    v_A := v_A + 1;

                WHEN 'B' THEN
                    v_B := v_B + 1;

                WHEN 'C' THEN
                    v_C := v_C + 1;

                WHEN 'D' THEN
                    v_D := v_D + 1;

                WHEN 'F' THEN
                    v_F := v_F + 1;

                ELSE
                    NULL;

            END CASE;

        END LOOP;


        -- Calculate the average score when grades exist.

        IF v_graded > 0 THEN

            v_average := ROUND(
                v_total_score / v_graded,
                2
            );

        END IF;


        -- Display the report for the current course.

        DBMS_OUTPUT.PUT_LINE('------------------------------------------');

        DBMS_OUTPUT.PUT_LINE(
            'Course Code: ' || v_course_code
        );

        DBMS_OUTPUT.PUT_LINE(
            'Course Name: ' || v_course_name
        );

        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || v_instructor
        );

        DBMS_OUTPUT.PUT_LINE(
            'Seats Left: ' || v_seats_left
        );

        DBMS_OUTPUT.PUT_LINE(
            'Total Enrollments: ' || v_total_enrollments
        );

        DBMS_OUTPUT.PUT_LINE(
            'Number Graded: ' || v_graded
        );

        DBMS_OUTPUT.PUT_LINE(
            'Average Score: ' || NVL(TO_CHAR(v_average), 'N/A')
        );

        DBMS_OUTPUT.PUT_LINE(
            'Grade Distribution: A=' || v_A ||
            ', B=' || v_B ||
            ', C=' || v_C ||
            ', D=' || v_D ||
            ', F=' || v_F
        );


        -- Add current course results to department totals.

        v_total_courses := v_total_courses + 1;

        v_department_enrollments :=
            v_department_enrollments + v_total_enrollments;

        v_department_graded :=
            v_department_graded + v_graded;

        v_department_score :=
            v_department_score + v_total_score;

        v_department_A := v_department_A + v_A;
        v_department_B := v_department_B + v_B;
        v_department_C := v_department_C + v_C;
        v_department_D := v_department_D + v_D;
        v_department_F := v_department_F + v_F;

    END LOOP;


    -- Close the outer cursor after processing all courses.

    CLOSE c_courses;


    -- Calculate the overall department average.

    IF v_department_graded > 0 THEN

        v_department_average := ROUND(
            v_department_score / v_department_graded,
            2
        );

    END IF;


    -- Display the department summary.

    DBMS_OUTPUT.PUT_LINE('==========================================');

    DBMS_OUTPUT.PUT_LINE('       DEPARTMENT TOTAL');

    DBMS_OUTPUT.PUT_LINE('==========================================');

    DBMS_OUTPUT.PUT_LINE(
        'Total Courses: ' || v_total_courses
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Enrollments: ' || v_department_enrollments
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Graded: ' || v_department_graded
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department Average: ' ||
        NVL(TO_CHAR(v_department_average), 'N/A')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Grade Distribution: A=' || v_department_A ||
        ', B=' || v_department_B ||
        ', C=' || v_department_C ||
        ', D=' || v_department_D ||
        ', F=' || v_department_F
    );

    DBMS_OUTPUT.PUT_LINE('==========================================');

END;
/


-- ============================================================
-- TEST 3.2 (A): COURSE REPORT USING POSITIONAL NOTATION
--
-- Description:
-- Displays courses belonging to Computer Science.
-- ============================================================

BEGIN

    DBMS_OUTPUT.PUT_LINE(
        'REPORT FOR COMPUTER SCIENCE'
    );

    pr_course_report('Computer Science');

END;
/


-- ============================================================
-- TEST 3.2 (B): COURSE REPORT USING NAMED NOTATION
--
-- Description:
-- Displays courses belonging to English.
-- ============================================================

BEGIN

    DBMS_OUTPUT.PUT_LINE(
        'REPORT FOR ENGLISH'
    );

    pr_course_report(
        p_department => 'English'
    );

END;
/


-- ============================================================
-- TEST 3.2 (C): COURSE REPORT WITHOUT ARGUMENT
--
-- Description:
-- Displays courses from all departments because the
-- default department parameter is NULL.
-- ============================================================

BEGIN

    DBMS_OUTPUT.PUT_LINE(
        'REPORT FOR ALL DEPARTMENTS'
    );

    pr_course_report;

END;
/


-- ============================================================
-- FINAL TEST: CHECK VALIDITY OF PHASE 3 PROCEDURES
--
-- Description:
-- Confirms that both procedures were created successfully.
-- ============================================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type = 'PROCEDURE'
  AND object_name IN (
      'PR_RECALCULATE_ALL_GPAS',
      'PR_COURSE_REPORT'
  )
ORDER BY object_name;


-- ============================================================
-- END OF PHASE 3
-- TWO CORE PROCEDURES CREATED
-- ============================================================
