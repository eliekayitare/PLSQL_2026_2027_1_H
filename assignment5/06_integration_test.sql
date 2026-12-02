-- ===========================================
-- 06_integration_test.sql (Phase 5)
-- REGISTRAR PACKAGES INTEGRATION TEST
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068
-- ===========================================
SET SERVEROUTPUT ON

ROLLBACK;
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;

UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id = 115;

DECLARE
v_msg VARCHAR2(200);
v_enr NUMBER;
v_old NUMBER;
v_new NUMBER;
BEGIN
registrar_pkg.reset_session;

registrar_pkg.enroll_student(1010, 103, v_msg);       DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);
registrar_pkg.enroll_student(1001, 'CS101', v_msg);   DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);
registrar_pkg.enroll_student(1016, 'CS501', v_msg);   DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);
registrar_pkg.enroll_student(1049, 104, v_msg);       DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);
registrar_pkg.enroll_student(1020, 'ENG101', v_msg);  DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);
registrar_pkg.enroll_student(1030, 'XX999', v_msg);   DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);

DBMS_OUTPUT.PUT_LINE('P7 : ' || reg_util_pkg.seats_left(103) || ' and ' ||
reg_util_pkg.seats_left('CS202'));

SELECT enrollment_id INTO v_enr
FROM   enrollments
WHERE  student_id = 1010 AND course_id = 103;
registrar_pkg.record_score(v_enr, 87.3, v_msg); DBMS_OUTPUT.PUT_LINE('P8 : ' || v_msg);
registrar_pkg.record_score(5, 105, v_msg); DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg);

registrar_pkg.recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('P10: ' || v_old || ' -> ' || v_new);
DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' ||
 reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
 ' and 1010 = ' ||
 reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

DBMS_OUTPUT.PUT_LINE('P12: session summary');
registrar_pkg.print_session_summary;
registrar_pkg.reset_session;
DBMS_OUTPUT.PUT_LINE('P13: session summary after reset_session');
registrar_pkg.print_session_summary;
END;
/

 --DECLARE
 --v_test VARCHAR2(30);
 --BEGIN
 --v_test := registrar_pkg.can_enroll(1010, 103);
 --END;
--/


ROLLBACK;
SELECT COUNT(*) AS enrollments_after FROM enrollments;
SELECT COUNT(*) AS log_rows_after    FROM registrar_log;
