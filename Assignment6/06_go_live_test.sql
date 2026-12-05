-- =====================================================================
-- 06_go_live_test.sql   (Phase 5.1)
-- Plain SQL attacks on the tables (no registrar_pkg). One transaction,
-- no COMMIT, ROLLBACK at the end. No DDL in this script.
-- ASSUMPTIONS: ids are not identity columns, so new ids use MAX+1;
-- STUDENTS has no other NOT NULL columns beyond those inserted.
-- Author : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON

VARIABLE b_enr   NUMBER
VARIABLE b_stu   NUMBER
VARIABLE b_c115  NUMBER
VARIABLE b_aud   NUMBER
VARIABLE b_g5    NUMBER

ROLLBACK;   -- start from a clean transaction

-- Snapshot of the original state (used by G18)
BEGIN
  SELECT COUNT(*) INTO :b_enr FROM enrollments;
  SELECT COUNT(*) INTO :b_stu FROM students;
  SELECT max_students INTO :b_c115 FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO :b_aud FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('Snapshot: enrollments=' || :b_enr || ', students=' || :b_stu
                       || ', course115 max=' || :b_c115 || ', audit rows=' || :b_aud);
END;
/

-- G1: SET score = score on all graded rows -> 71 rows; mismatches = 0
DECLARE
  v_rows NUMBER; v_bad NUMBER;
BEGIN
  UPDATE enrollments SET score = score WHERE score IS NOT NULL;
  v_rows := SQL%ROWCOUNT;
  SELECT COUNT(*) INTO v_bad FROM (
    SELECT e.grade AS stored_grade,
           CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                ELSE 'F' END AS correct_grade
    FROM enrollments e WHERE e.score IS NOT NULL)
  WHERE DECODE(stored_grade, correct_grade, 1, 0) = 0;
  DBMS_OUTPUT.PUT_LINE('G1 ' || CASE WHEN v_rows = 71 AND v_bad = 0 THEN 'PASS' ELSE 'FAIL' END
                       || ': rows updated=' || v_rows || ', mismatches=' || v_bad);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1 FAIL: ' || SQLERRM);
END;
/

-- G2: messy student -> Jane / Doe / jane.doe@email.com / Active
DECLARE
  v_id NUMBER; r students%ROWTYPE;
BEGIN
  SELECT MAX(student_id) + 1 INTO v_id FROM students;
  INSERT INTO students (student_id, first_name, last_name, email)
  VALUES (v_id, '  jane ', ' DOE', 'Jane.Doe@Email.com');
  SELECT * INTO r FROM students WHERE student_id = v_id;
  DBMS_OUTPUT.PUT_LINE('G2 ' ||
    CASE WHEN r.first_name = 'Jane' AND r.last_name = 'Doe'
          AND r.email = 'jane.doe@email.com' AND r.status = 'Active'
         THEN 'PASS' ELSE 'FAIL' END
    || ': ' || r.first_name || '/' || r.last_name || '/' || r.email || '/' || r.status);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2 FAIL: ' || SQLERRM);
END;
/

-- G3: invalid e-mail -> -20101
DECLARE v_id NUMBER;
BEGIN
  SELECT MAX(student_id) + 1 INTO v_id FROM students;
  INSERT INTO students (student_id, first_name, last_name, email)
  VALUES (v_id, 'Jane', 'Doe', 'jane.doe-at-email');
  DBMS_OUTPUT.PUT_LINE('G3 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
    DBMS_OUTPUT.PUT_LINE('G3 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G3 FAIL: ' || SQLERRM); END IF;
END;
/

-- G4: invalid status -> -20101
BEGIN
  UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
  DBMS_OUTPUT.PUT_LINE('G4 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
    DBMS_OUTPUT.PUT_LINE('G4 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G4 FAIL: ' || SQLERRM); END IF;
END;
/

-- G5: defaults (today's date, Active)
DECLARE r enrollments%ROWTYPE;
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1010, 103);
  SELECT * INTO r FROM enrollments
  WHERE student_id = 1010 AND course_id = 103
  ORDER BY enrollment_id DESC FETCH FIRST 1 ROW ONLY;
  :b_g5 := r.enrollment_id;
  DBMS_OUTPUT.PUT_LINE('G5 ' ||
    CASE WHEN TRUNC(r.enrollment_date) = TRUNC(SYSDATE) AND r.status = 'Active'
         THEN 'PASS' ELSE 'FAIL' END
    || ': enrollment ' || r.enrollment_id || ', date=' || TO_CHAR(r.enrollment_date, 'YYYY-MM-DD')
    || ', status=' || r.status);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5 FAIL: ' || SQLERRM);
END;
/

-- G6: GPA too low for course 110 (500-level) -> -20109
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1016, 110);
  DBMS_OUTPUT.PUT_LINE('G6 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
    DBMS_OUTPUT.PUT_LINE('G6 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G6 FAIL: ' || SQLERRM); END IF;
END;
/

-- G7: suspending student 1049 drops his/her Active enrollment(s)
DECLARE v_before NUMBER; v_after NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_before FROM enrollments WHERE student_id = 1049 AND status = 'Active';
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  SELECT COUNT(*) INTO v_after  FROM enrollments WHERE student_id = 1049 AND status = 'Active';
  DBMS_OUTPUT.PUT_LINE('G7 ' ||
    CASE WHEN v_before - v_after = 1 AND v_after = 0 THEN 'PASS' ELSE 'FAIL' END
    || ': Active before=' || v_before || ', after=' || v_after);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7 FAIL: ' || SQLERRM);
END;
/

-- G8: student 1049 (now Suspended) cannot enrol -> -20102
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1049, 105);
  DBMS_OUTPUT.PUT_LINE('G8 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
    DBMS_OUTPUT.PUT_LINE('G8 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G8 FAIL: ' || SQLERRM); END IF;
END;
/

-- G9: course 115 max_students = 3 allowed (3 Active enrollments)
DECLARE v_rows NUMBER;
BEGIN
  UPDATE courses SET max_students = 3 WHERE course_id = 115;
  v_rows := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('G9 ' || CASE WHEN v_rows = 1 THEN 'PASS' ELSE 'FAIL' END
                       || ': rows updated=' || v_rows);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9 FAIL: ' || SQLERRM);
END;
/

-- G10: course 115 is now full -> -20103 and the insert is undone
DECLARE v_before NUMBER; v_after NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_before FROM enrollments;
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1020, 115);
    DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error raised');
  EXCEPTION WHEN OTHERS THEN
    SELECT COUNT(*) INTO v_after FROM enrollments;
    IF SQLCODE = trg_support_pkg.c_err_course_full AND v_after = v_before THEN
      DBMS_OUTPUT.PUT_LINE('G10 PASS (insert undone): ' || SQLERRM);
    ELSE DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM); END IF;
  END;
END;
/

-- G11: max_students = 2 is below the 3 Active enrollments -> -20107
BEGIN
  UPDATE courses SET max_students = 2 WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
    DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM); END IF;
END;
/

-- G12: score 87.3 on the G5 enrollment -> 87.5 / B
DECLARE r enrollments%ROWTYPE;
BEGIN
  UPDATE enrollments SET score = 87.3 WHERE enrollment_id = :b_g5;
  SELECT * INTO r FROM enrollments WHERE enrollment_id = :b_g5;
  DBMS_OUTPUT.PUT_LINE('G12 ' ||
    CASE WHEN r.score = 87.5 AND r.grade = 'B' THEN 'PASS' ELSE 'FAIL' END
    || ': score=' || r.score || ', grade=' || r.grade);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
END;
/

-- G13: score 105 -> -20104
BEGIN
  UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
    DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM); END IF;
END;
/

-- G14: grade changed on its own -> -20105
BEGIN
  UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
    DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM); END IF;
END;
/

-- G15: course 101 still has enrollments -> -20106
BEGIN
  DELETE FROM courses WHERE course_id = 101;
  DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
    DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM); END IF;
END;
/

-- G16: maintenance mode on -> DELETE rejected (-20108) -> mode off
BEGIN
  trg_support_pkg.set_maintenance_mode(TRUE);
  BEGIN
    DELETE FROM enrollments WHERE enrollment_id = 75;
    DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
      DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
    ELSE DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM); END IF;
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

-- G17: audit rows by action for this run (expect I=1, U=73, D=0)
DECLARE v_i NUMBER := 0; v_u NUMBER := 0; v_d NUMBER := 0;
BEGIN
  SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 ELSE 0 END), 0),
         NVL(SUM(CASE action WHEN 'U' THEN 1 ELSE 0 END), 0),
         NVL(SUM(CASE action WHEN 'D' THEN 1 ELSE 0 END), 0)
  INTO v_i, v_u, v_d FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('G17 ' ||
    CASE WHEN v_i = 1 AND v_u = 73 AND v_d = 0 THEN 'PASS' ELSE 'FAIL' END
    || ': I=' || v_i || ', U=' || v_u || ', D=' || v_d);
END;
/
SELECT action, COUNT(*) AS audit_rows FROM enrollment_audit GROUP BY action ORDER BY action;

-- Audit report before the end of the transaction
BEGIN report_pkg.audit_report; END;
/

ROLLBACK;

-- G18: the data is back to its original state
DECLARE
  v_enr NUMBER; v_stu NUMBER; v_c115 NUMBER; v_aud NUMBER; v_maint VARCHAR2(5);
BEGIN
  SELECT COUNT(*) INTO v_enr FROM enrollments;
  SELECT COUNT(*) INTO v_stu FROM students;
  SELECT max_students INTO v_c115 FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_aud FROM enrollment_audit;
  v_maint := CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END;
  DBMS_OUTPUT.PUT_LINE('G18 ' ||
    CASE WHEN v_enr = :b_enr AND v_stu = :b_stu AND v_c115 = :b_c115
          AND v_aud = :b_aud AND v_maint = 'OFF' THEN 'PASS' ELSE 'FAIL' END
    || ': enrollments=' || v_enr || ', students=' || v_stu
    || ', course115 max=' || v_c115 || ', audit rows=' || v_aud
    || ', maintenance=' || v_maint);
END;
/
