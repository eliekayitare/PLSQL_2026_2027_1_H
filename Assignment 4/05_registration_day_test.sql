-- ============================================================
-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
-- Author : Uwase Helene Lissa | ID: 29009
-- ============================================================

SET SERVEROUTPUT ON;

-- ============================================================
-- STEP 1: TEST CONDITIONS
-- ============================================================

UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

DBMS_OUTPUT.PUT_LINE('Test conditions prepared.');

-- ============================================================
-- STEP 2: SEVEN ENROLLMENT REQUESTS
-- Cursor FOR loop over the requested pairs.
-- ============================================================

DECLARE
    v_message VARCHAR2(400);
BEGIN
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== ENROLLMENT REQUESTS =====');

    FOR r_request IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual
        UNION ALL
        SELECT 1001, 101 FROM dual
        UNION ALL
        SELECT 1016, 110 FROM dual
        UNION ALL
        SELECT 1049, 104 FROM dual
        UNION ALL
        SELECT 1020, 115 FROM dual
        UNION ALL
        SELECT 9999, 101 FROM dual
        UNION ALL
        SELECT 1030, 999 FROM dual
    )
    LOOP
        pr_enroll_student(
            p_student_id => r_request.student_id,
            p_course_id  => r_request.course_id,
            p_message    => v_message
        );

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || r_request.student_id ||
            ' -> Course ' || r_request.course_id ||
            ': ' || v_message
        );
    END LOOP;
END;
/

-- ============================================================
-- STEP 3: RECORD SCORES
-- ============================================================

DECLARE
    v_message VARCHAR2(400);
    v_new_enrollment_id enrollments.enrollment_id%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== SCORE TESTS =====');

    SELECT MAX(enrollment_id)
    INTO v_new_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    -- T8
    pr_record_score(
        p_enrollment_id => v_new_enrollment_id,
        p_score         => 87.3,
        p_message       => v_message
    );

DBMS_OUTPUT.PUT_LINE(
        'T8: ' || v_message
    );

    -- T9
    pr_record_score(
        p_enrollment_id => 3,
        p_score         => 91.2,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE(
        'T9: ' || v_message
    );

    -- T10
    pr_record_score(
        p_enrollment_id => 5,
        p_score         => 105,
        p_message       => v_message
    );

DBMS_OUTPUT.PUT_LINE(
        'T10: ' || v_message
    );

    -- T11
    pr_record_score(
        p_enrollment_id => 9999,
        p_score         => 80,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE(
        'T11: ' || v_message
    );
END;
/

-- ============================================================
-- STEP 4: GPA RECALCULATION
-- ============================================================

DECLARE
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== GPA TESTS =====');

    -- T12
    pr_recalculate_gpa(
        p_student_id => 1001,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'T12 - Student 1001: old GPA=' ||
        NVL(TO_CHAR(v_old_gpa), 'NULL') ||
        ', new GPA=' ||
        NVL(TO_CHAR(v_new_gpa), 'NULL')
    );

    -- T13
    pr_recalculate_gpa(
        p_student_id => 1010,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'T13 - Student 1010: old GPA=' ||
        NVL(TO_CHAR(v_old_gpa), 'NULL') ||
        ', new GPA=' ||
        NVL(TO_CHAR(v_new_gpa), 'NULL')
    );
END;
/

-- ============================================================
-- STEP 5: COURSE REPORT
-- ============================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== COMPUTER SCIENCE REPORT =====');

    pr_course_report(
        p_department => 'Computer Science'
    );
END;
/

-- ============================================================
-- STEP 6: VERIFICATION
-- ============================================================

-- T14: Log counts for this run.
SELECT
    action,
    COUNT(*) AS log_count
FROM registrar_log
GROUP BY action
ORDER BY action;

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name IN (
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
ORDER BY object_type, object_name;

-- ============================================================
-- STEP 7: ROLLBACK
-- ============================================================

ROLLBACK;

-- ============================================================
-- T15: VERIFY THAT THE TEST CHANGES ARE UNDONE
-- ============================================================

SELECT COUNT(*) AS enrollment_count
FROM enrollments;

SELECT COUNT(*) AS registrar_log_count
FROM registrar_log;

-- Expected after ROLLBACK:
-- ENROLLMENT_COUNT = 75
-- REGISTRAR_LOG_COUNT = 0