-- PHASE 2: CORE PROCEDURES

-- ============================================================
-- PROCEDURE: pr_log_action
-- Purpose : Inserts one row into REGISTRAR_LOG.
-- Params  : p_action IN VARCHAR2
--           p_student_id IN students.student_id%TYPE
--           p_course_id IN courses.course_id%TYPE DEFAULT NULL
--           p_details IN VARCHAR2 DEFAULT NULL
-- Returns : None
-- Rules   : R8, R9
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE DEFAULT NULL,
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
END;
/

-- ============================================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5.
-- Params  : p_score IN OUT NUMBER
-- Returns : Same parameter contains rounded score
-- Rules   : R5
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before rounding: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After rounding : ' || v_score);
END;
/

-- ============================================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolls an eligible student in a course.
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id IN courses.course_id%TYPE
--           p_message OUT VARCHAR2
-- Returns : Message through p_message
-- Rules   : R1, R2, R3, R4, R8, R9
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(50);
v_student_name VARCHAR2(200);
    v_course_code courses.course_code%TYPE;
BEGIN
v_result := fn_can_enroll(p_student_id, p_course_id);

IF v_result = 'OK' THEN

v_student_name := fn_student_name(p_student_id);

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
            'Active'
        );

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled successfully'
        );

        p_message :=
            'Enrolled: ' || v_student_name || ' in ' || v_course_code;

    ELSE

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        p_message := 'Rejected: ' || v_result;
    END IF;

EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            'ALREADY ENROLLED'
        );

        p_message := 'Rejected: ALREADY ENROLLED';

    WHEN OTHERS THEN
        
        p_message := 'Rejected: ' || SQLERRM;
END;
/

-- ============================================================
-- PROCEDURE: pr_record_score
-- Purpose : Validates, rounds and saves an enrollment score.
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
--           p_score IN NUMBER
--           p_message OUT VARCHAR2
-- Returns : Message through p_message
-- Rules   : R5, R6, R8, R9
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_score        NUMBER := p_score;
    v_old_score    enrollments.score%TYPE;
    v_student_id   enrollments.student_id%TYPE;
    v_course_id    enrollments.course_id%TYPE;
    v_new_grade    enrollments.grade%TYPE;
BEGIN
    IF p_score < 0 OR p_score > 100 THEN

        pr_log_action(
            'SCORE_REJECTED',
            NULL,
            NULL,
            'Enrollment ' || p_enrollment_id ||
            ': score must be between 0 and 100'
        );

        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;
    BEGIN
        SELECT
            student_id,
            course_id,
            score
        INTO
            v_student_id,
            v_course_id,
            v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment ' || p_enrollment_id || ' not found'
            );

            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;
    pr_round_score(v_score);
    v_new_grade := fn_letter_grade(v_score);

    UPDATE enrollments
    SET
        score = v_score,
        grade = v_new_grade
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 1 THEN

        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Enrollment ' || p_enrollment_id ||
            ': old score=' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', new score=' || TO_CHAR(v_score)
        );

        p_message :=
            'Score saved: ' || TO_CHAR(v_score) ||
            ' (' || v_new_grade || ')';

    ELSE

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment ' || p_enrollment_id || ' could not be updated'
        );

        p_message := 'Rejected: enrollment not found';
    END IF;

EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Rejected: ' || SQLERRM;
END;
/

-- ============================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates a student's GPA from graded scores.
-- Params  : p_student_id IN students.student_id%TYPE
--           p_old_gpa OUT students.gpa%TYPE
--           p_new_gpa OUT students.gpa%TYPE
-- Returns : Old/new GPA through OUT parameters
-- Rules   : R7, R8, R9
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_average_score NUMBER;
BEGIN
    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;
    v_average_score := fn_student_average(p_student_id);
    IF v_average_score IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    p_new_gpa := ROUND(LEAST(4, v_average_score / 25), 2);
    IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'Old GPA=' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
            ', New GPA=' || TO_CHAR(p_new_gpa)
        );
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END;
/