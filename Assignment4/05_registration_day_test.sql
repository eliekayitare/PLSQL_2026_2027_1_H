-- ============================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- COURSE: INSY 8311 - DATABASE DEVELOPMENT WITH PL/SQL
-- ASSIGNMENT 4: THE AUCA REGISTRAR MODULE
-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
--
-- Student Name: NYIRIHIRWE Mike Oneal
-- Student ID  : 20251SEN107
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
