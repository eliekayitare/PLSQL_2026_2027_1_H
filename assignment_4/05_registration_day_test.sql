-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Script  : 05_registration_day_test.sql  (Phase 4)
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- Everything runs in one transaction and ends with ROLLBACK,
-- so I can run this script again and get the same results.
-- ============================================================
SET SERVEROUTPUT ON

DECLARE
    v_message       VARCHAR2(4000);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
    v_log_start_id  registrar_log.log_id%TYPE;
BEGIN
    -- marker so the log summary only counts this run
    SELECT NVL(MAX(log_id), 0)
    INTO v_log_start_id
    FROM registrar_log;

    -- Step 1: set up the test conditions
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;
    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    -- Step 2: the seven enrollment requests
    FOR r IN (
        SELECT 1 AS request_no, 1010 AS student_id, 103 AS course_id FROM dual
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
        ORDER BY 1
    )
    LOOP
        pr_enroll_student(
            p_student_id => r.student_id,
            p_course_id  => r.course_id,
            p_message    => v_message
        );
        DBMS_OUTPUT.PUT_LINE(
            'T' || r.request_no || ' Enroll '
            || r.student_id || ' in ' || r.course_id
            || ': ' || v_message
        );
    END LOOP;

    -- Step 3: record the scores (enrollment ID is looked up, not typed)
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103
      AND UPPER(status) = 'ACTIVE';

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8 Score 87.3 for 1010 in 103: ' || v_message);
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9 Score 91.2 for enrollment 3: ' || v_message);
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5: ' || v_message);
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999: ' || v_message);

    -- Step 4: recalculate the two GPAs
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 GPA for 1001: '
        || NVL(TO_CHAR(v_old_gpa), 'NULL') || ' -> ' || NVL(TO_CHAR(v_new_gpa), 'NULL'));
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 GPA for 1010: '
        || NVL(TO_CHAR(v_old_gpa), 'NULL') || ' -> ' || NVL(TO_CHAR(v_new_gpa), 'NULL'));

    -- Step 5: Computer Science report
    DBMS_OUTPUT.PUT_LINE('Step 5 Course report: Computer Science');
    pr_course_report('Computer Science');

    -- Step 6a: log rows per action for this run (T14)
    DBMS_OUTPUT.PUT_LINE('T14 Log rows for this run, grouped by action:');
    FOR r IN (
        SELECT action, COUNT(*) AS row_count
        FROM registrar_log
        WHERE log_id > v_log_start_id
        GROUP BY action
        ORDER BY action
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(r.action || ': ' || r.row_count);
    END LOOP;

    -- Step 6b: status of my functions and procedures
    DBMS_OUTPUT.PUT_LINE('Module object statuses:');
    FOR r IN (
        SELECT object_name, object_type, status
        FROM user_objects
        WHERE object_type IN ('FUNCTION', 'PROCEDURE')
          AND object_name IN (
              'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
              'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
              'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
              'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
          )
        ORDER BY object_type, object_name
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(r.object_type || ' ' || r.object_name || ': ' || r.status);
    END LOOP;

    -- Step 7: undo everything
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Test transaction rolled back.');
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END;
/

-- T15: after the ROLLBACK there should be 75 enrollments and 0 log rows
SELECT COUNT(*) AS enrollment_rows_after_rollback
FROM enrollments;

SELECT COUNT(*) AS registrar_log_rows_after_rollback
FROM registrar_log;
