SET SERVEROUTPUT ON;

-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- FILE : 03_procedures.sql
-- PHASE 2: CORE PROCEDURES
-- Author: NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================


-- ============================================================
-- PHASE 2.1: PROCEDURE pr_log_action
--
-- Purpose:
-- Records every action performed by the Registrar Module
-- inside the REGISTRAR_LOG table.
--
-- Parameters:
-- p_action     IN
-- p_student_id IN
-- p_course_id  IN DEFAULT NULL
-- p_details    IN DEFAULT NULL
--
-- Returns: No return value.
-- Rules: R8, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details IN registrar_log.details%TYPE DEFAULT NULL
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
-- PHASE 2.2: PROCEDURE pr_round_score
--
-- Purpose:
-- Rounds a numerical score to the nearest 0.5.
--
-- Parameter:
-- p_score IN OUT NUMBER
--
-- Returns:
-- The rounded score through the same IN OUT parameter.
--
-- Rules: R5, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;

END;
/


-- ============================================================
-- TEST pr_round_score
--
-- Purpose:
-- Tests whether the procedure correctly rounds 87.3 to 87.5.
-- ============================================================

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Original Score: ' || v_score);

    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('Rounded Score: ' || v_score);
END;
/


-- ============================================================
-- PHASE 2.3: PROCEDURE pr_enroll_student
--
-- Purpose:
-- Enrolls a student in a course after checking all
-- enrollment requirements.
--
-- Parameters:
-- p_student_id IN
-- p_course_id  IN
-- p_message    OUT VARCHAR2
--
-- Returns:
-- Enrollment confirmation or rejection message.
--
-- Rules: R1, R2, R3, R4, R8, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(100);
    v_student_name VARCHAR2(150);
    v_course_code courses.course_code%TYPE;

BEGIN

    -- Check whether the student can enroll.

    v_result := fn_can_enroll(
        p_student_id,
        p_course_id
    );


    -- If all requirements are satisfied, enroll the student.

    IF v_result = 'OK' THEN

        -- Get the student's full name.

        v_student_name := fn_student_name(p_student_id);


        -- Get the course code.

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;


        -- Insert the new enrollment.

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status,
            grade,
            score
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active',
            NULL,
            NULL
        );


        -- Record the successful enrollment.

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student successfully enrolled'
        );


        -- Return the enrollment confirmation.

        p_message := 'Enrolled: ' ||
                     v_student_name ||
                     ' in ' ||
                     v_course_code;

    ELSE

        -- Record the rejected enrollment.

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );


        -- Return the rejection reason.

        p_message := 'Rejected: ' || v_result;

    END IF;

END;
/


-- ============================================================
-- PHASE 2.4: PROCEDURE pr_record_score
--
-- Purpose:
-- Records a student's score, rounds it to the nearest 0.5,
-- calculates the letter grade and updates the enrollment.
--
-- Parameters:
-- p_enrollment_id IN
-- p_score         IN
-- p_message       OUT VARCHAR2
--
-- Returns:
-- Score confirmation or rejection message.
--
-- Rules: R5, R6, R8, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_old_score enrollments.score%TYPE;
    v_new_score NUMBER;
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_grade enrollments.grade%TYPE;

BEGIN

    -- Find the enrollment and retrieve the old score.

    BEGIN

        SELECT
            score,
            student_id,
            course_id
        INTO
            v_old_score,
            v_student_id,
            v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN

            -- Record the rejected request.

            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment ID ' || p_enrollment_id ||
                ' not found'
            );

            p_message := 'Rejected: enrollment not found';

            RETURN;

    END;


    -- Check whether the score is within the required range.

    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN

        -- Record the rejected score.

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

        p_message := 'Rejected: score must be between 0 and 100';

        RETURN;

    END IF;


    -- Copy the original score into a variable.

    v_new_score := p_score;


    -- Round the score using pr_round_score.

    pr_round_score(v_new_score);


    -- Determine the letter grade using fn_letter_grade.

    v_grade := fn_letter_grade(v_new_score);


    -- Update the enrollment with the new score and grade.

    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;


    -- Check whether the enrollment was updated.

    IF SQL%ROWCOUNT = 0 THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found'
        );

        p_message := 'Rejected: enrollment not found';

    ELSE

        -- Record the successful score change.

        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', New score: ' || TO_CHAR(v_new_score)
        );


        -- Return the score confirmation.

        p_message := 'Score saved: ' ||
                     TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';

    END IF;

END;
/


-- ============================================================
-- PHASE 2.5: PROCEDURE pr_recalculate_gpa
--
-- Purpose:
-- Recalculates a student's GPA using the average of
-- graded scores divided by 25.
--
-- Parameters:
-- p_student_id IN
-- p_old_gpa    OUT
-- p_new_gpa    OUT
--
-- Returns:
-- Previous GPA and newly calculated GPA.
--
-- Rules: R7, R8, R9
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ============================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT students.gpa%TYPE,
    p_new_gpa OUT students.gpa%TYPE
)
IS
    v_average NUMBER;

BEGIN

    -- Retrieve the student's current GPA.

    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;


    -- Calculate the average of the student's graded scores.

    v_average := fn_student_average(p_student_id);


    -- If there are no graded courses, keep the current GPA.

    IF v_average IS NULL THEN

        p_new_gpa := p_old_gpa;

        RETURN;

    END IF;


    -- Calculate the new GPA using Rule R7.

    p_new_gpa := ROUND(
        LEAST(v_average / 25, 4),
        2
    );


    -- Update the GPA only when it has changed.

    IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;


        -- Record the GPA change.

        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
            ', New GPA: ' || TO_CHAR(p_new_gpa)
        );

    END IF;

END;
/


-- ============================================================
-- END OF PHASE 2
-- FIVE CORE PROCEDURES CREATED
-- ============================================================




-- ============================================================
-- TEST: CHECK VALIDITY OF PHASE 2 PROCEDURES
-- Description:
-- Displays the compilation status of all five procedures.
-- ============================================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type = 'PROCEDURE'
  AND object_name IN (
      'PR_LOG_ACTION',
      'PR_ROUND_SCORE',
      'PR_ENROLL_STUDENT',
      'PR_RECORD_SCORE',
      'PR_RECALCULATE_GPA'
  )
ORDER BY object_name;
