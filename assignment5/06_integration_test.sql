-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 5.1: Integration test P1 - P15
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- Everything runs in ONE transaction that ends with ROLLBACK,
-- so the script can be run again with the same results.
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- highest log_id before the test: rows of this test are above it
VARIABLE g_last_log_id NUMBER

BEGIN
    SELECT NVL(MAX(log_id), 0) INTO :g_last_log_id FROM registrar_log;
END;
/

DECLARE
    v_msg       VARCHAR2(200);
    v_enr_id    enrollments.enrollment_id%TYPE;
    v_score     enrollments.score%TYPE;
    v_old_gpa   NUMBER;
    v_new_gpa   NUMBER;
BEGIN
    -- the counters must only count this test
    registrar_pkg.reset_session;

    -- ---------- test conditions ----------
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('Setup: student 1049 Suspended (' || SQL%ROWCOUNT || ' row)');
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Setup: course 115 max_students = 3 (' || SQL%ROWCOUNT || ' row)');
    DBMS_OUTPUT.PUT_LINE('');

    -- ---------- enrollments ----------
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1  enroll_student(1010, 103)       : ' || v_msg);

    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2  enroll_student(1001, ''CS101'')   : ' || v_msg);

    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3  enroll_student(1016, ''CS501'')   : ' || v_msg);

    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4  enroll_student(1049, 104)       : ' || v_msg);

    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5  enroll_student(1020, ''ENG101'')  : ' || v_msg);

    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6  enroll_student(1030, ''XX999'')   : ' || v_msg);

    -- ---------- seats ----------
    DBMS_OUTPUT.PUT_LINE('P7  seats_left(103) = ' || reg_util_pkg.seats_left(103)
                         || ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

    -- ---------- scores ----------
    -- the enrollment created in P1, found with SQL
    SELECT enrollment_id
    INTO   v_enr_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8  record_score(' || v_enr_id || ', 87.3)        : ' || v_msg);

    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_score FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('P9  record_score(5, 105)            : ' || v_msg
                         || ' | score in table: ' || NVL(TO_CHAR(v_score), 'NULL'));

    -- ---------- GPA ----------
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 recalculate_gpa(1010)           : '
                         || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> '
                         || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- ---------- tuition ----------
    DBMS_OUTPUT.PUT_LINE('P11 tuition_for_student(1001)       : '
                         || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
    DBMS_OUTPUT.PUT_LINE('    tuition_for_student(1010)       : '
                         || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
    DBMS_OUTPUT.PUT_LINE('');

    -- ---------- session summary ----------
    DBMS_OUTPUT.PUT_LINE('P12 print_session_summary');
    registrar_pkg.print_session_summary;
END;
/

-- log rows written by the test, before the ROLLBACK (R8)
COLUMN action  FORMAT A16
COLUMN details FORMAT A50
SELECT log_id, action, student_id, course_id, details
FROM   registrar_log
WHERE  log_id > :g_last_log_id
ORDER  BY log_id;

-- ============================================================
-- End of the transaction: undo everything (R9: the caller,
-- this script, decides)
-- ============================================================
ROLLBACK;

-- ------------------------------------------------------------
-- P15: data is back to the starting state
-- ------------------------------------------------------------
SELECT COUNT(*) AS enrollment_rows          -- expected 75
FROM   enrollments;

SELECT COUNT(*) AS test_rows_in_log         -- expected 0
FROM   registrar_log
WHERE  log_id > :g_last_log_id;

SELECT student_id, status, gpa              -- 1049 Active again, 1010 back to 2.80
FROM   students
WHERE  student_id IN (1010, 1049)
ORDER  BY student_id;

SELECT course_id, max_students              -- original value again
FROM   courses
WHERE  course_id = 115;

-- ------------------------------------------------------------
-- README question 3: summary AFTER the ROLLBACK, BEFORE reset
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('Summary after ROLLBACK, before reset_session:');
    registrar_pkg.print_session_summary;
END;
/

-- ------------------------------------------------------------
-- P13: reset_session, then print_session_summary
-- ------------------------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('P13 reset_session, then print_session_summary');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/

-- ------------------------------------------------------------
-- P14: can_enroll is private, so this block does not compile
-- (PLS-00302: component 'CAN_ENROLL' must be declared).
-- Remove the comment marks once, take the screenshot, then put
-- them back so the script runs without error.
-- ------------------------------------------------------------
-- DECLARE
--     v_result VARCHAR2(30);
-- BEGIN
--     v_result := registrar_pkg.can_enroll(1010, 103);
--     DBMS_OUTPUT.PUT_LINE('P14 ' || v_result);
-- END;
-- /