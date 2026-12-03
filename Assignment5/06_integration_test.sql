-- =====================================================================
-- FILE    : 06_integration_test.sql              (Phase 5.1)
-- Purpose : prove that Registrar Module 2.0 still follows R1-R10.
--           Everything runs in ONE transaction that ends with ROLLBACK.
-- Run as  : lecturer @ XEPDB1 - SQL Developer "Run Script" (F5)
--           (needs SQL*Plus commands VARIABLE / PROMPT)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON
SET FEEDBACK ON

VARIABLE v_log_before NUMBER
VARIABLE v_enr_before NUMBER

-- ---------------------------------------------------------------------
-- Snapshot before the test (used by P15)
-- ---------------------------------------------------------------------
BEGIN
    SELECT NVL(MAX(log_id), 0) INTO :v_log_before FROM registrar_log;
    SELECT COUNT(*)            INTO :v_enr_before FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('Before test: enrollments = ' || :v_enr_before
                         || ', last log_id = ' || :v_log_before);
    registrar_pkg.reset_session;     -- start the test with clean counters
END;
/

-- ---------------------------------------------------------------------
-- Prepare test conditions (part of the same transaction)
-- ---------------------------------------------------------------------
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- ---------------------------------------------------------------------
PROMPT ===== P1: enroll_student(1010, 103) =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1  expected: Enrolled');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg LIKE 'Enrolled:%' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P2: enroll_student(1001, 'CS101') =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2  expected: Rejected: ALREADY ENROLLED');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Rejected: ALREADY ENROLLED' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P3: enroll_student(1016, 'CS501') =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3  expected: Rejected: GPA TOO LOW');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Rejected: GPA TOO LOW' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P4: enroll_student(1049, 104) =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4  expected: Rejected: STUDENT NOT ACTIVE');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Rejected: STUDENT NOT ACTIVE' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P5: enroll_student(1020, 'ENG101') =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5  expected: Rejected: COURSE FULL');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Rejected: COURSE FULL' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P6: enroll_student(1030, 'XX999') =====
DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6  expected: Rejected: COURSE NOT FOUND');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Rejected: COURSE NOT FOUND' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P7: seats_left(103) and seats_left('CS202') =====
SELECT reg_util_pkg.seats_left(103)     AS seats_by_id,
       reg_util_pkg.seats_left('CS202') AS seats_by_code,
       CASE WHEN reg_util_pkg.seats_left(103) = 14
             AND reg_util_pkg.seats_left('CS202') = 14
            THEN 'PASS' ELSE 'FAIL' END AS p7_result
  FROM dual;

PROMPT ===== P8: record_score(P1 enrollment, 87.3) =====
DECLARE
    v_msg    VARCHAR2(400);
    v_enr_id enrollments.enrollment_id%TYPE;
BEGIN
    -- find the enrollment created in P1 instead of typing its id
    SELECT enrollment_id INTO v_enr_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8  enrollment_id from P1 = ' || v_enr_id);
    DBMS_OUTPUT.PUT_LINE('    expected: Score saved: 87.5 (B)');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg = 'Score saved: 87.5 (B)' THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P9: record_score(5, 105) =====
DECLARE
    v_msg    VARCHAR2(400);
    v_before enrollments.score%TYPE;
    v_after  enrollments.score%TYPE;
BEGIN
    SELECT score INTO v_before FROM enrollments WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_after  FROM enrollments WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('P9  expected: Rejected, score unchanged');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('    score before = ' || v_before || ', after = ' || v_after);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_msg LIKE 'Rejected%' AND v_before = v_after
                                        THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P10: recalculate_gpa(1010) =====
DECLARE
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('P10 expected: 2.80 -> 3.05');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_old = 2.8 AND v_new = 3.05 THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P11: tuition_for_student(1001) and (1010) =====
DECLARE
    v_1001 VARCHAR2(40);
    v_1010 VARCHAR2(40);
BEGIN
    v_1001 := reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001));
    v_1010 := reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010));
    DBMS_OUTPUT.PUT_LINE('P11 expected: RWF 2,100,000 and RWF 1,500,000');
    DBMS_OUTPUT.PUT_LINE('    actual  : ' || v_1001 || ' and ' || v_1010);
    DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_1001 = 'RWF 2,100,000' AND v_1010 = 'RWF 1,500,000'
                                        THEN 'PASS' ELSE 'FAIL' END);
END;
/

PROMPT ===== P12: print_session_summary =====
PROMPT Expected: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1
BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- Log rows written by the test (still visible inside the transaction)
SELECT log_id, action, student_id, course_id, details
  FROM registrar_log
 WHERE log_id > :v_log_before
 ORDER BY log_id;

-- ---------------------------------------------------------------------
PROMPT ===== P14: private routine called from outside =====
-- Expected: PLS-00302: component 'CAN_ENROLL' must be declared
-- Remove the comment marks to run it once, take the screenshot,
-- then put the comment marks back.
-- BEGIN
--     DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- ---------------------------------------------------------------------
-- End of the transaction: undo everything
-- ---------------------------------------------------------------------
ROLLBACK;

PROMPT ===== P15: after ROLLBACK =====
SELECT COUNT(*) AS enrollments_now,
       :v_enr_before AS enrollments_before,
       CASE WHEN COUNT(*) = 75 THEN 'PASS' ELSE 'FAIL' END AS p15_enrollments
  FROM enrollments;

SELECT COUNT(*) AS test_rows_in_log,
       CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS p15_log
  FROM registrar_log
 WHERE log_id > :v_log_before;

-- test conditions are also undone
SELECT student_id, status, gpa FROM students WHERE student_id IN (1010, 1049);
SELECT course_id, course_code, max_students FROM courses WHERE course_id = 115;

-- ---------------------------------------------------------------------
PROMPT ===== README question 3: summary after ROLLBACK (before reset) =====
BEGIN
    registrar_pkg.print_session_summary;
END;
/

PROMPT ===== P13: reset_session, then print_session_summary =====
PROMPT Expected: all counters 0
BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/
