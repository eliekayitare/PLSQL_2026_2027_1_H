-- ===========================================
-- PACKAGE: report_pkg
-- Purpose: tuition functions and reporting routines.
-- Public:
--   tuition_for_student,
--   tuition_for_credits,
--   student_transcript,
--   course_report
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION tuition_for_student(
        p_student_id NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ===========================================
    -- FUNCTION: tuition_for_credits
    -- Purpose: applies R10 tuition rate to credits.
    -- ===========================================
    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- ===========================================
    -- FUNCTION: tuition_for_student
    -- Purpose: sums Active enrollment credits and
    --          delegates multiplication to tuition_for_credits.
    -- Rule: R10.
    -- ===========================================
    FUNCTION tuition_for_student(
        p_student_id NUMBER
    ) RETURN NUMBER
    IS
        v_total_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c
            ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_active_status;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;


    -- ===========================================
    -- PROCEDURE: student_transcript
    -- Purpose: prints one line per enrollment followed
    --          by GPA, credits and tuition.
    -- Cursor technique: cursor FOR loop.
    -- ===========================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    )
    IS
        v_gpa students.gpa%TYPE;
        v_total_credits NUMBER;
    BEGIN
        SELECT gpa
        INTO v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE(
            'Transcript for ' ||
            reg_util_pkg.student_name(p_student_id)
        );

        DBMS_OUTPUT.PUT_LINE(
            '----------------------------------------------'
        );

        FOR r IN (
            SELECT
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade
            FROM enrollments e
            JOIN courses c
                ON c.course_id = e.course_id
            WHERE e.student_id = p_student_id
              AND e.status = reg_constants_pkg.c_active_status
            ORDER BY c.course_code
        )
        LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' | ' ||
                r.course_name || ' | Credits: ' ||
                r.credits || ' | Score: ' ||
                CASE
                    WHEN r.score IS NULL THEN 'Not graded'
                    ELSE TO_CHAR(r.score)
                END ||
                ' | Grade: ' ||
                NVL(r.grade, 'Not graded')
            );
        END LOOP;

        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c
            ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_active_status;

        DBMS_OUTPUT.PUT_LINE('GPA: ' ||
            TO_CHAR(v_gpa, 'FM990.00'));

        DBMS_OUTPUT.PUT_LINE('Total credits: ' ||
            v_total_credits);

        DBMS_OUTPUT.PUT_LINE('Tuition: ' ||
            reg_util_pkg.format_rwf(
                tuition_for_credits(v_total_credits)
            ));

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
    END student_transcript;


    -- ===========================================
    -- PROCEDURE: course_report
    -- Purpose: explicit outer cursor + parameterized
    --          inner cursor; prints seats and grade distribution.
    -- ===========================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    )
    IS
        CURSOR c_courses IS
            SELECT
                course_id,
                course_code,
                course_name,
                department
            FROM courses
            WHERE p_department IS NULL
               OR department = p_department
            ORDER BY course_code;

        CURSOR c_enrollments(
            p_course_id courses.course_id%TYPE
        ) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id
              AND status = reg_constants_pkg.c_active_status;

        v_course c_courses%ROWTYPE;
        v_enrollment c_enrollments%ROWTYPE;

        v_a NUMBER := 0;
        v_b NUMBER := 0;
        v_c NUMBER := 0;
        v_d NUMBER := 0;
        v_f NUMBER := 0;
        v_ungraded NUMBER := 0;
    BEGIN
        OPEN c_courses;

        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            OPEN c_enrollments(v_course.course_id);

            LOOP
                FETCH c_enrollments INTO v_enrollment;
                EXIT WHEN c_enrollments%NOTFOUND;

                IF v_enrollment.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    CASE reg_util_pkg.letter_grade(v_enrollment.score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        WHEN 'F' THEN v_f := v_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' - ' ||
                v_course.course_name ||
                ' | Seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );

            DBMS_OUTPUT.PUT_LINE(
                '  A=' || v_a ||
                ' B=' || v_b ||
                ' C=' || v_c ||
                ' D=' || v_d ||
                ' F=' || v_f ||
                ' Ungraded=' || v_ungraded
            );
        END LOOP;

        CLOSE c_courses;

    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;

            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;

            RAISE;
    END course_report;

END report_pkg;
/
