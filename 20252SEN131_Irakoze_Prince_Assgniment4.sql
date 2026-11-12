
-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- PHASE 0: SETUP AND SQL BASELINE
-- PHASE 1: HELPER FUNCTIONS
--
-- Student Name: [Irakoze Prince]
-- Student ID  : [20252SEN131]
-- ============================================================


-- ============================================================
-- PHASE 0.1: CREATE REGISTRAR_LOG TABLE
-- Description:
-- This table stores all actions performed by the Registrar
-- Module, including enrollments, rejected requests, score
-- changes and GPA updates.
-- ============================================================

CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,

    CONSTRAINT chk_registrar_action CHECK (
        action IN (
            'ENROLL',
            'ENROLL_REJECTED',
            'SCORE',
            'SCORE_REJECTED',
            'GPA_UPDATE'
        )
    )
);


-- ============================================================
-- PHASE 0.1: CREATE REGISTRAR_LOG_SEQ SEQUENCE
-- Description:
-- Automatically generates unique IDs for the registrar log.
-- ============================================================

CREATE SEQUENCE registrar_log_seq
START WITH 1
INCREMENT BY 1
NOCACHE;


-- ============================================================
-- PHASE 0.2: CAPACITY OVERVIEW
-- Description:
-- Displays every course, its maximum capacity, number of
-- active enrollments, remaining seats and fill rate.
-- Courses without enrollments are also displayed.
-- ============================================================

SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(
        CASE
            WHEN e.status = 'Active' THEN 1
        END
    ) AS active_enrollments,

    c.max_students -
    COUNT(
        CASE
            WHEN e.status = 'Active' THEN 1
        END
    ) AS seats_left,

    ROUND(
        COUNT(
            CASE
                WHEN e.status = 'Active' THEN 1
            END
        ) / NULLIF(c.max_students, 0) * 100,
        1
    ) AS fill_rate

FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id

GROUP BY
    c.course_code,
    c.course_name,
    c.max_students

ORDER BY fill_rate DESC NULLS LAST;


-- ============================================================
-- PHASE 0.2: GPA CHECK
-- Description:
-- Compares each student's stored GPA with the GPA calculated
-- from graded scores using Rule R7.
-- Displays students whose GPA differs by more than 0.5.
-- ============================================================

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,

    ROUND(
        LEAST(AVG(e.score) / 25, 4),
        2
    ) AS calculated_gpa

FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id

WHERE e.score IS NOT NULL

GROUP BY
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa

HAVING ABS(
    s.gpa - LEAST(AVG(e.score) / 25, 4)
) > 0.5;


-- ============================================================
-- PHASE 0.2: STUDENTS WAITING FOR GRADES
-- Description:
-- Finds students who have at least one enrollment without
-- a score and counts their ungraded courses.
-- Uses EXISTS as required by the assignment.
-- ============================================================

SELECT
    s.student_id,
    s.first_name,
    s.last_name,

    (
        SELECT COUNT(*)
        FROM enrollments e
        WHERE e.student_id = s.student_id
          AND e.score IS NULL
    ) AS ungraded_courses

FROM students s

WHERE EXISTS (
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
      AND e.score IS NULL
);


-- ============================================================
-- PHASE 1.1: FUNCTION fn_letter_grade
-- Purpose:
-- Converts a student's numerical score into a letter grade.
-- Parameters: p_score IN NUMBER
-- Returns: VARCHAR2 (A, B, C, D, F) or NULL.
-- Rules: R6
-- ============================================================

CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;

    ELSIF p_score >= 90 THEN
        RETURN 'A';

    ELSIF p_score >= 80 THEN
        RETURN 'B';

    ELSIF p_score >= 70 THEN
        RETURN 'C';

    ELSIF p_score >= 60 THEN
        RETURN 'D';

    ELSE
        RETURN 'F';
    END IF;
END;
/


-- ============================================================
-- PHASE 1.2: FUNCTION fn_student_name
-- Purpose:
-- Retrieves a student's first name and last name.
-- Parameters: p_student_id IN students.student_id%TYPE
-- Returns: VARCHAR2 (student's full name).
-- If the student does not exist, returns Unknown student.
-- Rules: None
-- ============================================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_name VARCHAR2(150);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/


-- ============================================================
-- PHASE 1.3: FUNCTION fn_seats_left
-- Purpose:
-- Calculates the number of remaining seats in a course.
-- Parameters: p_course_id IN courses.course_id%TYPE
-- Returns: NUMBER (remaining seats) or NULL.
-- Rules: R3
-- ============================================================

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_max_students NUMBER;
    v_active_count NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max_students - v_active_count;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/


-- ============================================================
-- PHASE 1.4: FUNCTION fn_student_average
-- Purpose:
-- Calculates the average of a student's graded scores.
-- Parameters: p_student_id IN students.student_id%TYPE
-- Returns: NUMBER (average score rounded to 2 decimal places).
-- Returns NULL when the student has no graded courses.
-- Rules: R7
-- ============================================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/


-- ============================================================
-- PHASE 1.5: FUNCTION fn_can_enroll
-- Purpose:
-- Checks whether a student is eligible to enroll in a course.
-- Parameters:
-- p_student_id IN students.student_id%TYPE
-- p_course_id IN courses.course_id%TYPE
-- Returns: VARCHAR2 ('OK' or the first failed rule).
-- Rules: R1, R2, R3 and R4.
-- ============================================================

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count NUMBER;
BEGIN

    -- Check whether the student exists.

    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;


    -- Rule R1: Only active students may enroll.

    IF NVL(v_status, 'UNKNOWN') <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;


    -- Check whether the course exists.

    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;


    -- Rule R2: Prevent duplicate enrollments.

    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;


    -- Rule R3: Check available course capacity.

    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;


    -- Rule R4: 500-level courses require GPA of at least 3.0.

    IF SUBSTR(
           REGEXP_SUBSTR(v_course_code, '[0-9]+'),
           1,
           1
       ) = '5'
       AND NVL(v_gpa, 0) < 3.0
    THEN
        RETURN 'GPA TOO LOW';
    END IF;


    -- All enrollment requirements have been satisfied.

    RETURN 'OK';

END;
/


-- ============================================================
-- PHASE 1: TEST ALL FIVE HELPER FUNCTIONS
-- Description:
-- These SELECT statements call every function at least once
-- using real records from the database.
-- ============================================================


-- TEST 1: Test fn_letter_grade.

SELECT
    course_code,
    fn_letter_grade(87.3) AS letter_grade
FROM courses;


-- TEST 2: Test fn_student_name.

SELECT
    student_id,
    fn_student_name(student_id) AS student_name
FROM students;


-- TEST 3: Test fn_seats_left.

SELECT
    course_id,
    course_code,
    fn_seats_left(course_id) AS seats_left
FROM courses;


-- TEST 4: Test fn_student_average.

SELECT
    student_id,
    fn_student_average(student_id) AS average_score
FROM students;


-- TEST 5: Test fn_can_enroll.

SELECT DISTINCT
    e.student_id,
    e.course_id,
    fn_can_enroll(
        e.student_id,
        e.course_id
    ) AS enrollment_status

FROM enrollments e;


-- ============================================================
-- END OF PHASE 0 AND PHASE 1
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



-- Variables used to receive course information
-- fetched by the outer cursor.

v_course_id courses.course_id%TYPE;
v_course_code courses.course_code%TYPE;
v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;



-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
--
-- Student Name: [Your Full Name]
-- Student ID  : [Your Student ID]
--
-- Purpose:
-- Tests the Registrar Module through a simulated
-- Registration Day involving enrollments, scores, GPA
-- recalculation, reports, logging and rollback.
--
-- Rules: R1, R2, R3, R4, R5, R6, R7, R8, R9
-- ============================================================

SET SERVEROUTPUT ON;


-- ============================================================
-- PHASE 4: REGISTRATION DAY TEST
--
-- Description:
-- This anonymous PL/SQL block executes all registration
-- operations in a single transaction.
--
-- The transaction ends with ROLLBACK so that the original
-- database records are restored after testing.
-- ============================================================

DECLARE

    -- Variable for enrollment messages.

    v_message VARCHAR2(4000);


    -- Variable for the new enrollment ID.

    v_new_enrollment_id enrollments.enrollment_id%TYPE;


    -- Variables for GPA recalculation.

    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;


    -- Variables for log verification.

    v_log_start_id NUMBER;
    v_log_count NUMBER;


    -- Cursor containing the seven enrollment requests.

    CURSOR c_enrollment_requests IS

        SELECT 1 AS request_no,
               1010 AS student_id,
               103 AS course_id
        FROM dual

        UNION ALL

        SELECT 2, 1001, 101 FROM dual

        UNION ALL

        SELECT 3, 1016, 110 FROM dual

        UNION ALL

        SELECT 4, 1049, 104 FROM dual

        UNION ALL

        SELECT 5, 1020, 115 FROM dual

        UNION ALL

        SELECT 6, 9999, 101 FROM dual

        UNION ALL

        SELECT 7, 1030, 999 FROM dual

        ORDER BY 1;


BEGIN

    DBMS_OUTPUT.PUT_LINE('========================================');

    DBMS_OUTPUT.PUT_LINE(' AUCA REGISTRATION DAY TEST');

    DBMS_OUTPUT.PUT_LINE('========================================');


    -- ========================================================
    -- STEP 1: PREPARE TEST CONDITIONS
    --
    -- Description:
    -- Suspend student 1049 and reduce the maximum capacity
    -- of course 115 to three students.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 1: TEST CONDITIONS');

    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;


    -- Save the current maximum log ID.
    -- This allows us to identify only logs created by this test.

    SELECT NVL(MAX(log_id), 0)
    INTO v_log_start_id
    FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('Test conditions prepared successfully.');


    -- ========================================================
    -- STEP 2: PROCESS SEVEN ENROLLMENT REQUESTS
    --
    -- Description:
    -- Uses a cursor FOR loop to process seven student
    -- enrollment requests through pr_enroll_student.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 2: ENROLLMENT REQUESTS');

    FOR request_rec IN c_enrollment_requests LOOP

        pr_enroll_student(
            request_rec.student_id,
            request_rec.course_id,
            v_message
        );

        DBMS_OUTPUT.PUT_LINE(
            'Request ' || request_rec.request_no ||
            ': Student ' || request_rec.student_id ||
            ', Course ' || request_rec.course_id
        );

        DBMS_OUTPUT.PUT_LINE(v_message);

    END LOOP;


    -- ========================================================
    -- STEP 3: RECORD STUDENT SCORES
    --
    -- Description:
    -- Records four scores using pr_record_score.
    --
    -- 1. Score 87.3 for student 1010 in course 103.
    -- 2. Score 91.2 for enrollment 3.
    -- 3. Score 105 for enrollment 5.
    -- 4. Score 80 for enrollment 9999.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 3: RECORD SCORES');


    -- TEST T8:
    -- Find the new enrollment ID automatically.

    SELECT enrollment_id
    INTO v_new_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103
      AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE('T8: Score for student 1010 in course 103');

    pr_record_score(
        v_new_enrollment_id,
        87.3,
        v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- TEST T9:
    -- Record score 91.2 for enrollment 3.

    DBMS_OUTPUT.PUT_LINE('T9: Score for enrollment 3');

    pr_record_score(
        3,
        91.2,
        v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- TEST T10:
    -- Try to record invalid score 105 for enrollment 5.

    DBMS_OUTPUT.PUT_LINE('T10: Invalid score for enrollment 5');

    pr_record_score(
        5,
        105,
        v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- TEST T11:
    -- Try to record score 80 for nonexistent enrollment 9999.

    DBMS_OUTPUT.PUT_LINE('T11: Score for enrollment 9999');

    pr_record_score(
        9999,
        80,
        v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- ========================================================
    -- STEP 4: RECALCULATE STUDENT GPAs
    --
    -- Description:
    -- Recalculates the GPAs of students 1001 and 1010
    -- using pr_recalculate_gpa.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 4: GPA RECALCULATION');


    -- TEST T12:
    -- Recalculate GPA for student 1001.

    DBMS_OUTPUT.PUT_LINE('T12: GPA of student 1001');

    pr_recalculate_gpa(
        1001,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Old GPA: ' || NVL(TO_CHAR(v_old_gpa), 'NULL')
    );

    DBMS_OUTPUT.PUT_LINE(
        'New GPA: ' || NVL(TO_CHAR(v_new_gpa), 'NULL')
    );


    -- TEST T13:
    -- Recalculate GPA for student 1010.

    DBMS_OUTPUT.PUT_LINE('T13: GPA of student 1010');

    pr_recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Old GPA: ' || NVL(TO_CHAR(v_old_gpa), 'NULL')
    );

    DBMS_OUTPUT.PUT_LINE(
        'New GPA: ' || NVL(TO_CHAR(v_new_gpa), 'NULL')
    );


    -- ========================================================
    -- STEP 5: GENERATE COMPUTER SCIENCE COURSE REPORT
    --
    -- Description:
    -- Calls pr_course_report to display the courses,
    -- enrollment information and grade distribution
    -- for the Computer Science department.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 5: COURSE REPORT');

    pr_course_report('Computer Science');


    -- ========================================================
    -- STEP 6: VERIFY REGISTRAR LOG RECORDS
    --
    -- Description:
    -- Counts the log records generated during this test.
    -- The results are grouped by action.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 6: LOG VERIFICATION');

    FOR log_rec IN (

        SELECT 'ENROLL' AS action FROM dual

        UNION ALL

        SELECT 'ENROLL_REJECTED' FROM dual

        UNION ALL

        SELECT 'SCORE' FROM dual

        UNION ALL

        SELECT 'SCORE_REJECTED' FROM dual

        UNION ALL

        SELECT 'GPA_UPDATE' FROM dual

    ) LOOP

        SELECT COUNT(*)
        INTO v_log_count
        FROM registrar_log
        WHERE log_id > v_log_start_id
          AND action = log_rec.action;

        DBMS_OUTPUT.PUT_LINE(
            log_rec.action || ': ' || v_log_count
        );

    END LOOP;


    -- ========================================================
    -- STEP 6.2: CHECK VALIDITY OF ALL FUNCTIONS
    -- AND PROCEDURES
    --
    -- Description:
    -- Displays the compilation status of all required
    -- functions and procedures in the database.
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'DATABASE OBJECT STATUS');

    FOR object_rec IN (

        SELECT object_name, object_type, status
        FROM user_objects

        WHERE object_type IN ('FUNCTION', 'PROCEDURE')

          AND object_name IN (

              'FN_LETTER_GRADE',
              'FN_STUDENT_NAME',
              'FN_SEATS_LEFT',
              'FN_STUDENT_AVERAGE',
              'FN_CAN_ENROLL',

              'PR_LOG_ACTION',
              'PR_ROUND_SCORE',
              'PR_ENROLL_STUDENT',
              'PR_RECORD_SCORE',
              'PR_RECALCULATE_GPA',

              'PR_RECALCULATE_ALL_GPAS',
              'PR_COURSE_REPORT'

          )

        ORDER BY object_type, object_name

    ) LOOP

        DBMS_OUTPUT.PUT_LINE(
            object_rec.object_type || ' : ' ||
            object_rec.object_name || ' : ' ||
            object_rec.status
        );

    END LOOP;


    -- ========================================================
    -- STEP 7: ROLLBACK AND CLEANUP
    --
    -- Description:
    -- Rolls back all changes made during the Registration
    -- Day test, including enrollment records, score changes,
    -- GPA updates, log entries and test conditions.
    --
    -- Rule: R9
    -- ========================================================

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'STEP 7: ROLLBACK');

    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE(
        'All Registration Day test changes rolled back.'
    );


    -- ========================================================
    -- STEP 7.2: VERIFY THAT TEST LOGS WERE REMOVED
    --
    -- Description:
    -- Confirms that no registrar log records from this
    -- test remain after rollback.
    -- ========================================================

    SELECT COUNT(*)
    INTO v_log_count
    FROM registrar_log
    WHERE log_id > v_log_start_id;

    DBMS_OUTPUT.PUT_LINE(
        'Test log records remaining after rollback: ' ||
        v_log_count
    );


    DBMS_OUTPUT.PUT_LINE('========================================');

    DBMS_OUTPUT.PUT_LINE(' REGISTRATION DAY TEST COMPLETED');

    DBMS_OUTPUT.PUT_LINE('========================================');

END;
/


-- ============================================================
-- FINAL VERIFICATION 1: CHECK ENROLLMENT RECORDS
--
-- Description:
-- Confirms that the original database has 75 enrollment
-- records after the rollback.
-- ============================================================

SELECT
    COUNT(*) AS total_enrollments
FROM enrollments;


-- ============================================================
-- FINAL VERIFICATION 2: CHECK REGISTRAR LOG
--
-- Description:
-- Displays the total number of log records remaining
-- after the Registration Day test.
-- ============================================================

SELECT
    COUNT(*) AS remaining_log_records
FROM registrar_log;


-- ============================================================
-- FINAL VERIFICATION 3: CHECK TEST CONDITIONS
--
-- Description:
-- Confirms that student 1049 has returned to the original
-- status and course 115 has returned to its original
-- maximum capacity after rollback.
-- ============================================================

SELECT
    student_id,
    status
FROM students
WHERE student_id = 1049;


SELECT
    course_id,
    max_students
FROM courses
WHERE course_id = 115;


-- ============================================================
-- END OF PHASE 4
-- AUCA REGISTRATION DAY INTEGRATION TEST
-- ============================================================







