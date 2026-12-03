-- ===========================================
-- PACKAGE: registrar_pkg
-- Purpose: enrollment, scores and GPA (R1-R9)
-- Public:
--   enroll_student (2 versions),
--   record_score,
--   recalculate_gpa,
--   print_session_summary,
--   reset_session
-- Private:
--   can_enroll, log_action, session variables,
--   initialization state
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

CREATE OR REPLACE PACKAGE registrar_pkg IS

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_message    OUT VARCHAR2
    );

    PROCEDURE enroll_student(
        p_student_id  IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message     OUT VARCHAR2
    );

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score         IN NUMBER,
        p_message       OUT VARCHAR2
    );

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- -------------------------------------------------
    -- Session state: private to this package instance.
    -- -------------------------------------------------
    g_session_start       TIMESTAMP WITH TIME ZONE;
    g_current_semester    courses.semester%TYPE;

    g_enrolled_count      NUMBER := 0;
    g_rejected_count      NUMBER := 0;
    g_scores_saved_count  NUMBER := 0;
    g_scores_rejected_count NUMBER := 0;
    g_gpa_updated_count  NUMBER := 0;


    -- ===========================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose: checks R1-R4 in the required order.
    -- Returns: OK or the first failing rule.
    -- ===========================================
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_status       students.status%TYPE;
        v_gpa          students.gpa%TYPE;
        v_course_code  courses.course_code%TYPE;
        v_duplicate    NUMBER;
    BEGIN
        -- 1. Student not found
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. Student not active
        IF v_status <> reg_constants_pkg.c_active_status THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. Course not found
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. Already enrolled
        SELECT COUNT(*)
        INTO v_duplicate
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_duplicate > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Course full
        IF NVL(reg_util_pkg.seats_left(p_course_id), 0) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. 500-level course GPA requirement
        IF TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+'))
              >= reg_constants_pkg.c_500_level
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_500_min_gpa
        THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;


    -- ===========================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose: inserts one registrar-log row.
    -- Rule: R8. No COMMIT/ROLLBACK.
    -- ===========================================
    PROCEDURE log_action(
        p_action     IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER DEFAULT NULL,
        p_details    IN VARCHAR2 DEFAULT NULL
    )
    IS
    BEGIN
        INSERT INTO registrar_log (
            log_id,
            action,
            student_id,
            course_id,
            details,
            logged_by,
            logged_at
        )
        VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details,
            USER,
            SYSDATE
        );
    END log_action;


    -- ===========================================
    -- PUBLIC PROCEDURE: enroll_student (ID version)
    -- Purpose: enrolls a student after can_enroll passes.
    -- Rules: R1-R4, R8-R9.
    -- ===========================================
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_message    OUT VARCHAR2
    )
    IS
        v_result       VARCHAR2(50);
        v_student_name VARCHAR2(200);
        v_course_code  courses.course_code%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = 'OK' THEN
            v_student_name := reg_util_pkg.student_name(p_student_id);

            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

            INSERT INTO enrollments (
                enrollment_id,
                student_id,
                course_id,
                enrollment_date,
                grade,
                score,
                status
            )
            VALUES (
                enrollment_seq.NEXTVAL,
                p_student_id,
                p_course_id,
                SYSDATE,
                NULL,
                NULL,
                reg_constants_pkg.c_active_status
            );

            log_action(
                reg_constants_pkg.c_action_enroll,
                p_student_id,
                p_course_id,
                'Student enrolled successfully'
            );

            g_enrolled_count := g_enrolled_count + 1;

            p_message :=
                'Enrolled: ' || v_student_name ||
                ' in ' || v_course_code ||
                ' (' || g_current_semester || ')';

        ELSE
            log_action(
                reg_constants_pkg.c_action_enroll_rej,
                p_student_id,
                p_course_id,
                v_result
            );

            g_rejected_count := g_rejected_count + 1;
            p_message := 'Rejected: ' || v_result;
        END IF;

    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            log_action(
                reg_constants_pkg.c_action_enroll_rej,
                p_student_id,
                p_course_id,
                'ALREADY ENROLLED'
            );

            g_rejected_count := g_rejected_count + 1;
            p_message := 'Rejected: ALREADY ENROLLED';

        WHEN OTHERS THEN
            g_rejected_count := g_rejected_count + 1;
            p_message := 'Rejected: ' || SQLERRM;
    END enroll_student;


    -- ===========================================
    -- PUBLIC PROCEDURE: enroll_student (code version)
    -- Purpose: resolves course code then calls the ID
    --          version so enrollment logic exists once.
    -- Rules: R1-R4, R8-R9.
    -- ===========================================
    PROCEDURE enroll_student(
        p_student_id  IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message     OUT VARCHAR2
    )
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
            INTO v_course_id
            FROM courses
            WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(
                    reg_constants_pkg.c_action_enroll_rej,
                    p_student_id,
                    NULL,
                    'COURSE NOT FOUND'
                );

                g_rejected_count := g_rejected_count + 1;
                p_message := 'Rejected: COURSE NOT FOUND';
                RETURN;
        END;

        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    END enroll_student;


    -- ===========================================
    -- PUBLIC PROCEDURE: record_score
    -- Purpose: validates, rounds and saves a score.
    -- Rules: R5, R6, R8-R9.
    -- ===========================================
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score         IN NUMBER,
        p_message       OUT VARCHAR2
    )
    IS
        v_old_score     enrollments.score%TYPE;
        v_student_id    enrollments.student_id%TYPE;
        v_course_id     enrollments.course_id%TYPE;
        v_new_score     NUMBER;
        v_new_grade     enrollments.grade%TYPE;
    BEGIN
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max
        THEN
            log_action(
                reg_constants_pkg.c_action_score_rej,
                NULL,
                NULL,
                'Enrollment ' || p_enrollment_id ||
                ': score must be between ' ||
                reg_constants_pkg.c_score_min || ' and ' ||
                reg_constants_pkg.c_score_max
            );

            g_scores_rejected_count := g_scores_rejected_count + 1;
            p_message := 'Rejected: SCORE OUT OF RANGE';
            RETURN;
        END IF;

        BEGIN
            SELECT score, student_id, course_id
            INTO v_old_score, v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(
                    reg_constants_pkg.c_action_score_rej,
                    NULL,
                    NULL,
                    'Enrollment ' || p_enrollment_id || ': enrollment not found'
                );

                g_scores_rejected_count := g_scores_rejected_count + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                RETURN;
        END;

        v_new_score := reg_util_pkg.round_score(p_score);
        v_new_grade := reg_util_pkg.letter_grade(v_new_score);

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_new_grade
        WHERE enrollment_id = p_enrollment_id;

        log_action(
            reg_constants_pkg.c_action_score,
            v_student_id,
            v_course_id,
            'Enrollment ' || p_enrollment_id ||
            ': old score=' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', new score=' || TO_CHAR(v_new_score)
        );

        g_scores_saved_count := g_scores_saved_count + 1;

        p_message :=
            'Score saved: ' || TO_CHAR(v_new_score) ||
            ' (' || v_new_grade || ')';

    EXCEPTION
        WHEN OTHERS THEN
            g_scores_rejected_count := g_scores_rejected_count + 1;
            p_message := 'Rejected: ' || SQLERRM;
    END record_score;


    -- ===========================================
    -- PUBLIC PROCEDURE: recalculate_gpa
    -- Purpose: recalculates GPA from graded scores.
    -- Rules: R7-R9.
    -- ===========================================
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    )
    IS
        v_average_score NUMBER;
        v_calculated_gpa NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT AVG(score)
        INTO v_average_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND status = reg_constants_pkg.c_active_status
          AND score IS NOT NULL;

        IF v_average_score IS NULL THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        v_calculated_gpa :=
            ROUND(
                v_average_score / reg_constants_pkg.c_gpa_divisor,
                2
            );

        p_new_gpa :=
            LEAST(
                reg_constants_pkg.c_gpa_max,
                v_calculated_gpa
            );

        IF p_new_gpa <> p_old_gpa THEN
            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            log_action(
                reg_constants_pkg.c_action_gpa_update,
                p_student_id,
                NULL,
                'Old GPA=' || TO_CHAR(p_old_gpa) ||
                ', New GPA=' || TO_CHAR(p_new_gpa)
            );

            g_gpa_updated_count := g_gpa_updated_count + 1;
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
        WHEN OTHERS THEN
            p_new_gpa := p_old_gpa;
    END recalculate_gpa;


    -- ===========================================
    -- PUBLIC PROCEDURE: print_session_summary
    -- Purpose: displays current session counters.
    -- Rules: session state only; no database changes.
    -- ===========================================
    PROCEDURE print_session_summary
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' ||
            TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));

        DBMS_OUTPUT.PUT_LINE('Enrolled: ' ||
            g_enrolled_count);

        DBMS_OUTPUT.PUT_LINE('Rejected: ' ||
            g_rejected_count);

        DBMS_OUTPUT.PUT_LINE('Scores saved: ' ||
            g_scores_saved_count);

        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' ||
            g_scores_rejected_count);

        DBMS_OUTPUT.PUT_LINE('GPA updates: ' ||
            g_gpa_updated_count);
    END print_session_summary;


    -- ===========================================
    -- PUBLIC PROCEDURE: reset_session
    -- Purpose: resets only package session counters.
    -- Rules: no database transaction control.
    -- ===========================================
    PROCEDURE reset_session
    IS
    BEGIN
        g_enrolled_count := 0;
        g_rejected_count := 0;
        g_scores_saved_count := 0;
        g_scores_rejected_count := 0;
        g_gpa_updated_count := 0;
    END reset_session;


    -- ===========================================
    -- PACKAGE INITIALIZATION
    -- Runs once when the package is first instantiated
    -- in a database session.
    -- ===========================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    BEGIN
        SELECT semester
        INTO g_current_semester
        FROM courses
        WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_semester := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE(
        'registrar_pkg loaded for ' || g_current_semester
    );
END registrar_pkg;
/
