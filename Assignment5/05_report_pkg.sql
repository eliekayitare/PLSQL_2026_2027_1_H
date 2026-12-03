
-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : Reports and tuition (R6, R10)
-- Public  : tuition_for_student,
--           tuition_for_credits,
--           student_transcript,
--           course_report
-- Author  : Cyuzuzo Nyayiha Arsene
-- ID      : 20251SEN176
-- ===========================================

CREATE OR REPLACE PACKAGE report_pkg AS

    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/


CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ===========================================
    -- FUNCTION: tuition_for_credits
    -- Purpose : Calculate tuition from credits
    -- Params  : p_credits IN NUMBER
    -- Rules   : R10
    -- ===========================================
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0)
               * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    -- ===========================================
    -- FUNCTION: tuition_for_student
    -- Purpose : Calculate active enrollment tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R10
    -- ===========================================
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_credits
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;


    -- ===========================================
    -- PROCEDURE: student_transcript
    -- Purpose : Print student enrollment transcript
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6, R10
    -- ===========================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    ) IS
        v_gpa students.gpa%TYPE;
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT gpa INTO v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE(
            '===== STUDENT TRANSCRIPT ====='
        );
        DBMS_OUTPUT.PUT_LINE(
            'Student: ' || reg_util_pkg.student_name(p_student_id)
        );

        FOR r IN (
            SELECT c.course_code, c.course_name,
                   c.credits, e.score, e.grade
            FROM enrollments e
            JOIN courses c ON c.course_id = e.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' | ' ||
                r.course_name || ' | Credits: ' ||
                r.credits || ' | Score: ' ||
                CASE WHEN r.score IS NULL
                     THEN 'Not graded'
                     ELSE TO_CHAR(r.score)
                END || ' | Grade: ' ||
                NVL(r.grade, 'Not graded')
            );

       
        END LOOP;

        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);
        DBMS_OUTPUT.PUT_LINE(
            'Total active credits: ' || v_total_credits
        );
        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' ||
            reg_util_pkg.format_rwf(
                tuition_for_student(p_student_id)
            )
        );
        DBMS_OUTPUT.PUT_LINE('==============================');

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('STUDENT NOT FOUND');
    END student_transcript;


    -- ===========================================
    -- PROCEDURE: course_report
    -- Purpose : Print courses and grade distribution
    -- Params  : p_department IN VARCHAR2
    -- Rules   : R3, R6
    -- ===========================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    ) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name,
                   department
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(p_department)
            ORDER BY course_code;

        CURSOR c_enrollments(p_course_id NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_course_id;

        v_course c_courses%ROWTYPE;
        v_grade VARCHAR2(1);
        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            '===== COURSE REPORT ====='
        );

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

            FOR r IN c_enrollments(v_course.course_id) LOOP
                v_grade := reg_util_pkg.letter_grade(r.score);

                CASE
                    WHEN v_grade = 'A' THEN v_a := v_a + 1;
                    WHEN v_grade = 'B' THEN v_b := v_b + 1;
                    WHEN v_grade = 'C' THEN v_c := v_c + 1;
                    WHEN v_grade = 'D' THEN v_d := v_d + 1;
                    WHEN v_grade = 'F' THEN v_f := v_f + 1;
                    ELSE v_ungraded := v_ungraded + 1;
                END CASE;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' - ' ||
                v_course.course_name
            );
            DBMS_OUTPUT.PUT_LINE(
                'Seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );
            DBMS_OUTPUT.PUT_LINE(
                'A=' || v_a || ' B=' || v_b ||
                ' C=' || v_c || ' D=' || v_d ||
                ' F=' || v_f ||
                ' Ungraded=' || v_ungraded
            );
        END LOOP;

        CLOSE c_courses;
        DBMS_OUTPUT.PUT_LINE(
            '========================='
        );
    END course_report;

END report_pkg;
/






