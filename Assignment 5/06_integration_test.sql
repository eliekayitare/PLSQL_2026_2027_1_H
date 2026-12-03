-- ===========================================
-- FILE: 06_integration_test.sql
-- PHASE: 5 - Integration Test
-- Purpose: executes P1-P15 in one transaction and
--          ends with ROLLBACK.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================


SET SERVEROUTPUT ON;

DECLARE
    v_message             VARCHAR2(400);
    v_p1_enrollment_id    enrollments.enrollment_id%TYPE;
    v_before_score        enrollments.score%TYPE;
    v_after_score         enrollments.score%TYPE;
    v_old_gpa             students.gpa%TYPE;
    v_new_gpa             students.gpa%TYPE;
    v_log_before          NUMBER;
    v_enrollment_count    NUMBER;
    v_test_log_count      NUMBER;
    v_tuition_1001        NUMBER;
    v_tuition_1010        NUMBER;

BEGIN

    -- Transaction setup
    SELECT NVL(MAX(log_id), 0)
    INTO v_log_before
    FROM registrar_log;

    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    -- P1: Enroll student using course ID
    DBMS_OUTPUT.PUT_LINE('=== P1 ===');

    registrar_pkg.enroll_student(
        p_student_id => 1010,
        p_course_id  => 103,
        p_message    => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    SELECT MAX(enrollment_id)
    INTO v_p1_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    DBMS_OUTPUT.PUT_LINE(
        'P1 enrollment_id found by SQL: ' ||
        NVL(TO_CHAR(v_p1_enrollment_id), 'NULL')
    );

    -- P2: Enroll student using course code
    DBMS_OUTPUT.PUT_LINE('=== P2 ===');

    registrar_pkg.enroll_student(
        p_student_id  => 1001,
        p_course_code => 'CS101',
        p_message     => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P3: Test another course enrollment
    DBMS_OUTPUT.PUT_LINE('=== P3 ===');

    registrar_pkg.enroll_student(
        p_student_id  => 1016,
        p_course_code => 'CS501',
        p_message     => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P4: Test suspended student
    DBMS_OUTPUT.PUT_LINE('=== P4 ===');

    registrar_pkg.enroll_student(
        p_student_id => 1049,
        p_course_id  => 104,
        p_message    => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P5: Test enrollment using ENG101
    DBMS_OUTPUT.PUT_LINE('=== P5 ===');

    registrar_pkg.enroll_student(
        p_student_id  => 1020,
        p_course_code => 'ENG101',
        p_message     => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P6: Test invalid course code
    DBMS_OUTPUT.PUT_LINE('=== P6 ===');

    registrar_pkg.enroll_student(
        p_student_id  => 1030,
        p_course_code => 'XX999',
        p_message     => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P7: Test seats_left function
    DBMS_OUTPUT.PUT_LINE('=== P7 ===');

    DBMS_OUTPUT.PUT_LINE(
        'seats_left(103) = ' ||
        reg_util_pkg.seats_left(103)
    );

    DBMS_OUTPUT.PUT_LINE(
        'seats_left(''CS202'') = ' ||
        reg_util_pkg.seats_left('CS202')
    );

    -- P8: Record a valid score
    DBMS_OUTPUT.PUT_LINE('=== P8 ===');

    registrar_pkg.record_score(
        p_enrollment_id => v_p1_enrollment_id,
        p_score         => 87.3,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);

    -- P9: Test an invalid score
    DBMS_OUTPUT.PUT_LINE('=== P9 ===');

    SELECT score
    INTO v_before_score
    FROM enrollments
    WHERE enrollment_id = 5;

    registrar_pkg.record_score(
        p_enrollment_id => 5,
        p_score         => 105,
        p_message       => v_message
    );

    SELECT score
    INTO v_after_score
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE(
        'Enrollment 5 score before=' ||
        NVL(TO_CHAR(v_before_score), 'NULL') ||
        ', after=' ||
        NVL(TO_CHAR(v_after_score), 'NULL')
    );

    -- P10: Recalculate student GPA
    DBMS_OUTPUT.PUT_LINE('=== P10 ===');

    registrar_pkg.recalculate_gpa(
        p_student_id => 1010,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010 GPA: ' ||
        TO_CHAR(v_old_gpa, 'FM990.00') ||
        ' -> ' ||
        TO_CHAR(v_new_gpa, 'FM990.00')
    );

    -- P11: Calculate student tuition
    DBMS_OUTPUT.PUT_LINE('=== P11 ===');

    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);

    DBMS_OUTPUT.PUT_LINE(
        'Student 1001 tuition: ' ||
        reg_util_pkg.format_rwf(v_tuition_1001)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010 tuition: ' ||
        reg_util_pkg.format_rwf(v_tuition_1010)
    );

    -- P12: Print session summary
    DBMS_OUTPUT.PUT_LINE('=== P12 ===');

    registrar_pkg.print_session_summary;

    -- P13: Reset and print session summary
    DBMS_OUTPUT.PUT_LINE('=== P13 ===');

    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;

    -- P14: Document private function access test
    DBMS_OUTPUT.PUT_LINE('=== P14 ===');

    DBMS_OUTPUT.PUT_LINE(
        'Expected external-call test: registrar_pkg.can_enroll(1010, 103)'
    );

    DBMS_OUTPUT.PUT_LINE(
        'This call is not executed because can_enroll is private.'
    );

    DBMS_OUTPUT.PUT_LINE(
        'A private package function cannot be called directly from outside the package.'
    );

    -- P15: Rollback and verify test data
    DBMS_OUTPUT.PUT_LINE('=== P15 ===');

    ROLLBACK;

    SELECT COUNT(*)
    INTO v_enrollment_count
    FROM enrollments;

    SELECT COUNT(*)
    INTO v_test_log_count
    FROM registrar_log
    WHERE log_id > v_log_before;

    DBMS_OUTPUT.PUT_LINE(
        'ENROLLMENTS after ROLLBACK: ' ||
        v_enrollment_count
    );

    DBMS_OUTPUT.PUT_LINE(
        'Test REGISTRAR_LOG rows after ROLLBACK: ' ||
        v_test_log_count
    );

    DBMS_OUTPUT.PUT_LINE(
        'Expected: ENROLLMENTS = 75 and test log rows = 0'
    );

END;
/
