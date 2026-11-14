-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Phase 4: Registration Day Integration Test
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- Runs in ONE transaction and ends with ROLLBACK, so it can be
-- run again and again with the same results.
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN action      FORMAT A16
COLUMN object_name FORMAT A25
COLUMN object_type FORMAT A10
COLUMN status      FORMAT A8

-- highest log_id before this run; rows of this run have a larger id
VARIABLE g_last_log_id NUMBER

BEGIN
    SELECT NVL(MAX(log_id), 0) INTO :g_last_log_id FROM registrar_log;
END;
/

DECLARE
    v_msg     VARCHAR2(200);
    v_enr_id  enrollments.enrollment_id%TYPE;
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;

    -- Step 2: the seven enrollment requests
    CURSOR c_requests IS
        SELECT test_id, student_id, course_id
        FROM  (SELECT 1 AS req_no, 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
               SELECT 2, 'T2', 1001, 101 FROM dual UNION ALL
               SELECT 3, 'T3', 1016, 110 FROM dual UNION ALL
               SELECT 4, 'T4', 1049, 104 FROM dual UNION ALL
               SELECT 5, 'T5', 1020, 115 FROM dual UNION ALL
               SELECT 6, 'T6', 9999, 101 FROM dual UNION ALL
               SELECT 7, 'T7', 1030, 999 FROM dual)
        ORDER BY req_no;
BEGIN
    -- Step 1: test conditions
    DBMS_OUTPUT.PUT_LINE('=== Step 1: test conditions ===');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('Student 1049 set to Suspended (' || SQL%ROWCOUNT || ' row)');
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Course 115 max_students set to 3 (' || SQL%ROWCOUNT || ' row)');

    -- Step 2: enrollment requests
    DBMS_OUTPUT.PUT_LINE('=== Step 2: enrollment requests ===');
    FOR r IN c_requests LOOP
        pr_enroll_student(r.student_id, r.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE(r.test_id || ' Enroll ' || r.student_id || ' in '
                             || r.course_id || ' -> ' || v_msg);
    END LOOP;

    -- Step 3: scores
    DBMS_OUTPUT.PUT_LINE('=== Step 3: scores ===');
    SELECT enrollment_id
    INTO   v_enr_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('T8  Score 87.3 for enrollment ' || v_enr_id || ' -> ' || v_msg);
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('T9  Score 91.2 for enrollment 3 -> ' || v_msg);
    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5 -> ' || v_msg);
    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999 -> ' || v_msg);

    -- Step 4: GPA
    DBMS_OUTPUT.PUT_LINE('=== Step 4: GPA ===');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 GPA of 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 GPA of 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00')
                         || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- Step 5: report
    DBMS_OUTPUT.PUT_LINE('=== Step 5: report ===');
    pr_course_report('Computer Science');
END;
/

-- Step 6: verification (T14) - log rows of this run per action
SELECT action, COUNT(*) AS log_rows
FROM   registrar_log
WHERE  log_id > :g_last_log_id
GROUP  BY action
ORDER  BY action;

-- Step 6: all module objects are VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                       'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- Step 7: clean up (T15)
ROLLBACK;

SELECT COUNT(*) AS enrollment_rows FROM enrollments;

SELECT COUNT(*) AS test_rows_left_in_log
FROM   registrar_log
WHERE  log_id > :g_last_log_id;