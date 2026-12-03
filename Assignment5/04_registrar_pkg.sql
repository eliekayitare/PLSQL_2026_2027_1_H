
-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : Enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions),
--           record_score, recalculate_gpa,
--           print_session_summary, reset_session
-- Author  : Cyuzuzo Nyayiha Arsene
-- ID      : 20251SEN176
-- ===========================================

CREATE OR REPLACE PACKAGE registrar_pkg AS

    -- Enroll a student using a course ID.
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id   IN NUMBER,
        p_message     OUT VARCHAR2
    );

    -- Enroll a student using a course code.
    PROCEDURE enroll_student(
        p_student_id  IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message     OUT VARCHAR2
    );

    -- Record and validate a student's score.
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score         IN NUMBER,
        p_message       OUT VARCHAR2
    );

    -- Recalculate a student's GPA.
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    );

    -- Display activity counters for this session.
    PROCEDURE print_session_summary;

    -- Reset the session activity counters.
    PROCEDURE reset_session;

END registrar_pkg;
/





-- ===========================================
-- PACKAGE BODY : registrar_pkg
-- Question 3.2 - Private routines
-- ===========================================

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables.
    -- These will be used in Question 3.4.
    v_enrolled_count       NUMBER := 0;
    v_rejected_count       NUMBER := 0;
    v_scores_saved_count   NUMBER := 0;
    v_scores_rejected_count NUMBER := 0;
    v_gpa_updated_count    NUMBER := 0;

    v_session_start TIMESTAMP;
    v_semester courses.semester%TYPE;


    -- =======================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose: Check enrollment eligibility.
    -- Parameters: Student ID and course ID.
    -- Rules: R1, R2, R3, R4.
    -- =======================================

    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2 IS

        v_student_status students.status%TYPE;
        v_student_gpa students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_duplicate_count NUMBER;
        v_course_level NUMBER;

    BEGIN
        -- Rule 1: Student must exist.
        BEGIN
            SELECT status, gpa
            INTO v_student_status, v_student_gpa
            FROM students
            WHERE student_id = p_student_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- Rule 2: Student must be active.
        IF v_student_status IS NULL
           OR v_student_status <>
              reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Rule 3: Course must exist.
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- Rule 4: Prevent duplicate enrollments.
        SELECT COUNT(*)
        INTO v_duplicate_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_duplicate_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- Rule 5: Course must have free seats.
        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- Rule 6: GPA requirement for 500-level courses.
        v_course_level := TO_NUMBER(
            REGEXP_SUBSTR(v_course_code, '[0-9]+')
        );

        IF v_course_level >= 500
           AND (
               v_student_gpa IS NULL
               OR v_student_gpa <
                  reg_constants_pkg.c_gpa_500_min
           ) THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';

    END can_enroll;


    -- =======================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose: Save Registrar activity logs.
    -- Parameters: Action, student, course, details.
    -- Rule: R8. No COMMIT or ROLLBACK (R9).
    -- =======================================

    PROCEDURE log_action(
        p_action IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_details IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO registrar_log (
            log_id,
            action,
            student_id,
            course_id,
            details
        )
        VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            SUBSTR(p_details, 1, 400)
        );
    END log_action;

    -- =======================================
    -- PUBLIC: Enroll using course ID
    -- Purpose: Enroll an eligible student.
    -- Rules: R1, R2, R3, R4, R8, R9.
    -- =======================================
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_result VARCHAR2(100);
        v_name VARCHAR2(200);
        v_code courses.course_code%TYPE;
        v_sem courses.semester%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result <> 'OK' THEN
            p_message := v_result;
            v_rejected_count := v_rejected_count + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id, p_course_id, v_result
            );
            RETURN;
        END IF;

        SELECT course_code, semester
        INTO v_code, v_sem
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id, student_id, course_id,
            enrollment_date, status
        )
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1
             FROM enrollments),
            p_student_id, p_course_id, SYSDATE,
            reg_constants_pkg.c_enrollment_active
        );

        v_name := reg_util_pkg.student_name(p_student_id);

        p_message := 'Enrolled: ' || v_name ||
                     ' in ' || v_code || ' (' || v_sem || ')';

        v_enrolled_count := v_enrolled_count + 1;

        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id, p_course_id, p_message
        );
    END enroll_student;


    -- =======================================
    -- PUBLIC: Enroll using course code
    -- Purpose: Resolve code and reuse ID version.
    -- Rules: R1-R4, R8, R9.
    -- =======================================
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    ) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(TRIM(course_code)) =
              UPPER(TRIM(p_course_code));

        enroll_student(p_student_id, v_course_id, p_message);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_message := 'COURSE NOT FOUND';
            v_rejected_count := v_rejected_count + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id, NULL, p_message
            );
    END enroll_student;


    -- =======================================
    -- PUBLIC: Record score
    -- Purpose: Validate, round, and save score.
    -- Rules: R5, R6, R8, R9.
    -- =======================================
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id enrollments.course_id%TYPE;
        v_rounded NUMBER;
        v_grade VARCHAR2(1);
    BEGIN
        SELECT student_id, course_id
        INTO v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            p_message := 'SCORE REJECTED';
            v_scores_rejected_count :=
                v_scores_rejected_count + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                v_student_id, v_course_id,
                'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
            );
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' ||
                     TO_CHAR(v_rounded) ||
                     ' (Grade ' || v_grade || ')';

        v_scores_saved_count := v_scores_saved_count + 1;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id, v_course_id, p_message
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_message := 'ENROLLMENT NOT FOUND';
            v_scores_rejected_count :=
                v_scores_rejected_count + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL, NULL,
                'Enrollment not found: ' || p_enrollment_id
            );
    END record_score;


    -- =======================================
    -- PUBLIC: Recalculate GPA
    -- Purpose: Update GPA from graded scores.
    -- Rules: R7, R8, R9.
    -- =======================================
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    ) IS
        v_avg_score NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT AVG(score)
        INTO v_avg_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_avg_score IS NULL THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            reg_constants_pkg.c_gpa_max,
            ROUND(
                v_avg_score / reg_constants_pkg.c_gpa_divisor,
                2
            )
        );

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
            v_gpa_updated_count := v_gpa_updated_count + 1;

            log_action(
                reg_constants_pkg.c_log_gpa_update,
                p_student_id, NULL,
                'GPA changed from ' ||
                NVL(TO_CHAR(p_old_gpa), 'NULL') ||
                ' to ' || TO_CHAR(p_new_gpa)
            );
        END IF;
    END recalculate_gpa;

 
    -- =======================================
    -- PUBLIC: Print session summary
    -- Purpose: Display activity counters for
    --          the current database session.
    -- Parameters: None.
    -- Rule: Session state requirement.
    -- =======================================
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            '===== REGISTRAR SESSION SUMMARY ====='
        );

        DBMS_OUTPUT.PUT_LINE(
            'Session started: ' ||
            TO_CHAR(
                v_session_start,
                'YYYY-MM-DD HH24:MI:SS'
            )
        );

        DBMS_OUTPUT.PUT_LINE(
            'Current semester: ' ||
            NVL(v_semester, 'Not available')
        );

        DBMS_OUTPUT.PUT_LINE(
            'Enrolled: ' || v_enrolled_count
        );

        DBMS_OUTPUT.PUT_LINE(
            'Rejected enrollments: ' ||
            v_rejected_count
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores saved: ' ||
            v_scores_saved_count
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores rejected: ' ||
            v_scores_rejected_count
        );

        DBMS_OUTPUT.PUT_LINE(
            'GPA updates: ' ||
            v_gpa_updated_count
        );

        DBMS_OUTPUT.PUT_LINE(
            '====================================='
        );
    END print_session_summary;


    -- =======================================
    -- PUBLIC: Reset session counters
    -- Purpose: Clear activity counters without
    --          changing database records.
    -- Parameters: None.
    -- Rule: Session state requirement.
    -- =======================================
    PROCEDURE reset_session IS
    BEGIN
        v_enrolled_count := 0;
        v_rejected_count := 0;
        v_scores_saved_count := 0;
        v_scores_rejected_count := 0;
        v_gpa_updated_count := 0;

        DBMS_OUTPUT.PUT_LINE(
            'Registrar session counters reset.'
        );
    END reset_session;


    -- =======================================
    -- PACKAGE INITIALIZATION
    -- Runs once when this package is first
    -- referenced in a database session.
    -- =======================================
BEGIN
    v_session_start := SYSTIMESTAMP;

    -- Read the current semester from COURSES.
    SELECT MAX(semester)
    INTO v_semester
    FROM courses;

    DBMS_OUTPUT.PUT_LINE(
        'registrar_pkg loaded for ' ||
        NVL(v_semester, 'Unknown semester')
    );




END registrar_pkg;
/








