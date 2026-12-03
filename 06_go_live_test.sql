SET SERVEROUTPUT ON
DECLARE
  v_start TIMESTAMP := SYSTIMESTAMP;
  v_base  NUMBER;
  v_sid   NUMBER;
  v_g5    NUMBER;
  v_cnt   NUMBER;
  v_a VARCHAR2(60); v_b VARCHAR2(60); v_c VARCHAR2(60); v_d VARCHAR2(60);
  v_n1 NUMBER; v_n2 NUMBER;

  PROCEDURE expect_error(p_test VARCHAR2, p_sql VARCHAR2, p_code PLS_INTEGER) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE(p_test || ': FAIL - no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        DBMS_OUTPUT.PUT_LINE(p_test || ': PASS - ' || SQLERRM);
      ELSE
        DBMS_OUTPUT.PUT_LINE(p_test || ': FAIL - ' || SQLERRM);
      END IF;
  END expect_error;
BEGIN
  SELECT NVL(MAX(audit_id), 0) INTO v_base FROM enrollment_audit;
  SELECT MAX(student_id) + 1 INTO v_sid FROM students;

  -- G1
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    DBMS_OUTPUT.PUT_LINE('G1: ' || SQL%ROWCOUNT || ' rows updated');
    SELECT COUNT(*) INTO v_cnt FROM enrollments
    WHERE score IS NOT NULL
    AND NVL(grade,'?') <> CASE WHEN score >= 90 THEN 'A' WHEN score >= 80 THEN 'B'
                               WHEN score >= 70 THEN 'C' WHEN score >= 60 THEN 'D' ELSE 'F' END;
    DBMS_OUTPUT.PUT_LINE('G1: grade mismatches now = ' || v_cnt);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM);
  END;

  -- G2
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_sid, '  jane ', ' DOE', 'Jane.Doe@Email.com');
    SELECT first_name, last_name, email, status INTO v_a, v_b, v_c, v_d
    FROM students WHERE student_id = v_sid;
    DBMS_OUTPUT.PUT_LINE('G2: stored as ' || v_a || ' / ' || v_b || ' / ' || v_c || ' / ' || v_d);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2: FAIL - ' || SQLERRM);
  END;

  -- G3, G4
  expect_error('G3', 'INSERT INTO students (student_id, first_name, last_name, email) VALUES ('
               || (v_sid + 1) || ', ''Jane'', ''Doe'', ''jane.doe-at-email'')',
               trg_support_pkg.c_err_invalid_student);
  expect_error('G4', 'UPDATE students SET status = ''Expelled'' WHERE student_id = 1001',
               trg_support_pkg.c_err_invalid_student);

  -- G5
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103);
    SELECT enrollment_id INTO v_g5 FROM enrollments WHERE student_id = 1010 AND course_id = 103;
    SELECT TO_CHAR(enrollment_date, 'YYYY-MM-DD'), status INTO v_a, v_b
    FROM enrollments WHERE enrollment_id = v_g5;
    DBMS_OUTPUT.PUT_LINE('G5: inserted enrollment ' || v_g5 || ' date ' || v_a || ' status ' || v_b);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM);
  END;

  -- G6
  expect_error('G6', 'INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES '
               || '(enrollment_seq.NEXTVAL, 1016, 110)', trg_support_pkg.c_err_gpa_too_low);

  -- G7
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE student_id = 1049 AND status = 'Dropped';
    DBMS_OUTPUT.PUT_LINE('G7: Dropped enrollments of student 1049 = ' || v_cnt);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM);
  END;

  -- G8
  expect_error('G8', 'INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES '
               || '(enrollment_seq.NEXTVAL, 1049, 105)', trg_support_pkg.c_err_student_not_active);

  -- G9
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G9: PASS - allowed, ' || SQL%ROWCOUNT || ' row updated');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM);
  END;

  -- G10 (and check the insert was undone)
  expect_error('G10', 'INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES '
               || '(enrollment_seq.NEXTVAL, 1020, 115)', trg_support_pkg.c_err_course_full);
  SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE student_id = 1020 AND course_id = 115;
  DBMS_OUTPUT.PUT_LINE('G10: rows left for 1020 in 115 = ' || v_cnt || ' (insert undone)');

  -- G11
  expect_error('G11', 'UPDATE courses SET max_students = 2 WHERE course_id = 115',
               trg_support_pkg.c_err_capacity_too_low);

  -- G12
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
    SELECT score, grade INTO v_n1, v_a FROM enrollments WHERE enrollment_id = v_g5;
    DBMS_OUTPUT.PUT_LINE('G12: stored ' || v_n1 || ' grade ' || v_a);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
  END;

  -- G13, G14 (G14 sets a grade that differs from the current one)
  expect_error('G13', 'UPDATE enrollments SET score = 105 WHERE enrollment_id = 5',
               trg_support_pkg.c_err_invalid_score);
  expect_error('G14', 'UPDATE enrollments SET grade = CASE WHEN grade = ''A'' THEN ''B'' ELSE ''A'' END '
               || 'WHERE enrollment_id = 5', trg_support_pkg.c_err_grade_change);

  -- G15
  expect_error('G15', 'DELETE FROM courses WHERE course_id = 101',
               trg_support_pkg.c_err_course_in_use);

  -- G16
  trg_support_pkg.set_maintenance_mode(TRUE);
  expect_error('G16', 'DELETE FROM enrollments WHERE enrollment_id = 75',
               trg_support_pkg.c_err_maintenance_mode);
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- G17
  DBMS_OUTPUT.PUT_LINE('G17: audit rows for this run:');
  FOR r IN (SELECT action, COUNT(*) AS c FROM enrollment_audit
            WHERE audit_id > v_base GROUP BY action ORDER BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('  ' || r.action || ' = ' || r.c);
  END LOOP;

  -- audit report before the end
  report_pkg.audit_report(v_start);

  ROLLBACK;

  -- G18
  SELECT COUNT(*) INTO v_n1 FROM enrollments;
  SELECT COUNT(*) INTO v_n2 FROM students;
  DBMS_OUTPUT.PUT_LINE('G18: enrollments = ' || v_n1 || ', students = ' || v_n2);
  SELECT max_students INTO v_n1 FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_cnt FROM enrollment_audit WHERE audit_id > v_base;
  DBMS_OUTPUT.PUT_LINE('G18: course 115 max_students = ' || v_n1 || ', audit rows left = ' || v_cnt);
END;
/