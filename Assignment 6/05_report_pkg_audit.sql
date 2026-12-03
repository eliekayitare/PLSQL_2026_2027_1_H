-- ===========================================
-- FILE: 05_report_pkg_audit.sql
-- PHASE: 4 - Audit Report
-- Purpose: recreates report_pkg from Assignment 5 and
--          adds audit_report using an explicit outer cursor
--          and parameterized inner 29009
-- ===========================================

SET SERVEROUTPUT ON

PROMPT =========================================================
PROMPT PHASE 4 - REPORT_PKG WITH AUDIT_REPORT
PROMPT =========================================================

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

    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    FUNCTION tuition_for_credits(
        p_credits NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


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

        DBMS_OUTPUT.PUT_LINE(
            'GPA: ' || TO_CHAR(v_gpa, 'FM990.00')
        );
        DBMS_OUTPUT.PUT_LINE(
            'Total credits: ' || v_total_credits
        );
        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' ||
            reg_util_pkg.format_rwf(
                tuition_for_credits(v_total_credits)
            )
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE(
                'Student not found: ' || p_student_id
            );
    END student_transcript;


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

        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;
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


    -- ===========================================
    -- PROCEDURE: audit_report
    -- Purpose: reports audit rows since p_since.
    -- Cursor requirement:
    --   1. Explicit outer cursor with OPEN/FETCH/CLOSE.
    --   2. Parameterized inner cursor with cursor FOR loop.
    -- ===========================================
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    )
    IS
        CURSOR c_enrollment_ids IS
            SELECT DISTINCT enrollment_id
            FROM enrollment_audit
            WHERE changed_at >= p_since
            ORDER BY enrollment_id;

        CURSOR c_audit_rows(
            p_enrollment_id enrollment_audit.enrollment_id%TYPE
        ) IS
            SELECT
                action,
                old_status,
                new_status,
                old_score,
                new_score,
                old_grade,
                new_grade,
                changed_by,
                changed_at
            FROM enrollment_audit
            WHERE enrollment_id = p_enrollment_id
              AND changed_at >= p_since
            ORDER BY changed_at, audit_id;

        v_enrollment_id enrollment_audit.enrollment_id%TYPE;
        v_student_id    enrollment_audit.student_id%TYPE;
        v_course_id     enrollment_audit.course_id%TYPE;
        v_student_name  VARCHAR2(200);
        v_course_code   VARCHAR2(20);

        v_insert_count  NUMBER := 0;
        v_update_count  NUMBER := 0;
        v_delete_count  NUMBER := 0;

        v_old_score_text VARCHAR2(30);
        v_new_score_text VARCHAR2(30);
        v_old_grade_text VARCHAR2(10);
        v_new_grade_text VARCHAR2(10);
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            'Audit report since ' ||
            TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS')
        );
        DBMS_OUTPUT.PUT_LINE(
            '=================================================='
        );

        OPEN c_enrollment_ids;

        LOOP
            FETCH c_enrollment_ids INTO v_enrollment_id;
            EXIT WHEN c_enrollment_ids%NOTFOUND;

            SELECT
                MAX(student_id),
                MAX(course_id)
            INTO
                v_student_id,
                v_course_id
            FROM enrollment_audit
            WHERE enrollment_id = v_enrollment_id
              AND changed_at >= p_since;

            v_student_name := reg_util_pkg.student_name(v_student_id);

            BEGIN
                SELECT course_code
                INTO v_course_code
                FROM courses
                WHERE course_id = v_course_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_course_code := 'Unknown course';
            END;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enrollment_id ||
                ' | ' || v_student_name ||
                ' | ' || v_course_code
            );

            FOR r IN c_audit_rows(v_enrollment_id)
            LOOP
                v_old_score_text :=
                    CASE
                        WHEN r.old_score IS NULL THEN 'NULL'
                        ELSE TO_CHAR(r.old_score)
                    END;

                v_new_score_text :=
                    CASE
                        WHEN r.new_score IS NULL THEN 'NULL'
                        ELSE TO_CHAR(r.new_score)
                    END;

                v_old_grade_text := NVL(r.old_grade, 'NULL');
                v_new_grade_text := NVL(r.new_grade, 'NULL');

                DBMS_OUTPUT.PUT_LINE(
                    '  ' || r.action ||
                    ' | score ' || v_old_score_text ||
                    ' -> ' || v_new_score_text ||
                    ' | grade ' || v_old_grade_text ||
                    ' -> ' || v_new_grade_text ||
                    ' | by ' || r.changed_by ||
                    ' at ' || TO_CHAR(
                        r.changed_at,
                        'HH24:MI:SS'
                    )
                );

                CASE r.action
                    WHEN 'I' THEN
                        v_insert_count := v_insert_count + 1;
                    WHEN 'U' THEN
                        v_update_count := v_update_count + 1;
                    WHEN 'D' THEN
                        v_delete_count := v_delete_count + 1;
                END CASE;
            END LOOP;
        END LOOP;

        CLOSE c_enrollment_ids;

        DBMS_OUTPUT.PUT_LINE(
            '--------------------------------------------------'
        );
        DBMS_OUTPUT.PUT_LINE(
            'Inserts: ' || v_insert_count
        );
        DBMS_OUTPUT.PUT_LINE(
            'Updates: ' || v_update_count
        );
        DBMS_OUTPUT.PUT_LINE(
            'Deletes: ' || v_delete_count
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollment_ids%ISOPEN THEN
                CLOSE c_enrollment_ids;
            END IF;
            RAISE;
    END audit_report;

END report_pkg;
/

PROMPT
PROMPT report_pkg recreated with audit_report.
