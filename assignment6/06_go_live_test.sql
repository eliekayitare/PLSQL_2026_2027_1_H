SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET AUTOCOMMIT OFF
SET LINESIZE 200

DECLARE
  v_start        TIMESTAMP := SYSTIMESTAMP;
  v_n_enr0       NUMBER;
  v_n_stu0       NUMBER;
  v_n_aud0       NUMBER;
  v_max115_0     NUMBER;
  v_hash0        NUMBER;

  v_c_cs202      courses.course_id%TYPE;
  v_c_cs501      courses.course_id%TYPE;
  v_c_cs302      courses.course_id%TYPE;
  v_c_cs101      courses.course_id%TYPE;
  v_c_eng101     courses.course_id%TYPE;
  v_enr5         enrollments.enrollment_id%TYPE;
  v_enr75        enrollments.enrollment_id%TYPE;
  v_g5_enr       enrollments.enrollment_id%TYPE;
  v_sid          students.student_id%TYPE;

  v_rows         NUMBER;
  v_expected     NUMBER;
  v_mm           NUMBER;
  v_n            NUMBER;
  v_first        students.first_name%TYPE;
  v_last         students.last_name%TYPE;
  v_email        students.email%TYPE;
  v_status       students.status%TYPE;
  v_date         enrollments.enrollment_date%TYPE;
  v_score        enrollments.score%TYPE;
  v_grade        enrollments.grade%TYPE;
  v_g1_rows      NUMBER := 0;
  v_g7_rows      NUMBER := 0;
  v_i NUMBER; v_u NUMBER; v_d NUMBER;

PROCEDURE show(p_test VARCHAR2, p_pass BOOLEAN, p_msg VARCHAR2 DEFAULT NULL) IS
BEGIN
DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 4) || CASE WHEN p_pass THEN 'PASS' ELSE 'FAIL' END ||
                         CASE WHEN p_msg IS NOT NULL THEN ' | ' || p_msg END);
END show;

FUNCTION enr_hash RETURN NUMBER IS
v NUMBER;
BEGIN
SELECT NVL(SUM(ORA_HASH(enrollment_id || '|' || student_id || '|' || course_id || '|' ||
                            status || '|' || score || '|' || grade)), 0)
INTO   v FROM enrollments;
RETURN v;
END enr_hash;
BEGIN
DBMS_OUTPUT.PUT_LINE('================ GO-LIVE TEST ' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ' ================');

  
  SELECT course_id INTO v_c_cs202  FROM courses WHERE course_code = 'CS202';
  SELECT course_id INTO v_c_cs501  FROM courses WHERE course_code = 'CS501';
  SELECT course_id INTO v_c_cs302  FROM courses WHERE course_code = 'CS302';
  SELECT course_id INTO v_c_cs101  FROM courses WHERE course_code = 'CS101';
  SELECT course_id INTO v_c_eng101 FROM courses WHERE course_code = 'ENG101';

  SELECT e.enrollment_id INTO v_enr5
  FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
  WHERE  e.student_id = 1002 AND c.course_code = 'CS301';

  SELECT e.enrollment_id INTO v_enr75
  FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
  WHERE  e.student_id = 1015 AND c.course_code = 'MATH201';

  SELECT COUNT(*) INTO v_n_enr0 FROM enrollments;
  SELECT COUNT(*) INTO v_n_stu0 FROM students;
  SELECT COUNT(*) INTO v_n_aud0 FROM enrollment_audit;
  SELECT max_students INTO v_max115_0 FROM courses WHERE course_id = v_c_eng101;
  v_hash0 := enr_hash;
  DBMS_OUTPUT.PUT_LINE('Before: enrollments=' || v_n_enr0 || ' students=' || v_n_stu0 ||
                       ' ENG101 max_students=' || v_max115_0 || ' audit rows=' || v_n_aud0);

  -- G1
  BEGIN
    SELECT COUNT(*) INTO v_expected FROM enrollments WHERE score IS NOT NULL;
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_g1_rows := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_mm
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    NVL(grade, '~') <> CASE WHEN score >= 90 THEN 'A' WHEN score >= 80 THEN 'B'
                                   WHEN score >= 70 THEN 'C' WHEN score >= 60 THEN 'D' ELSE 'F' END;
    show('G1', v_g1_rows = v_expected AND v_mm = 0,
         v_g1_rows || ' rows updated (expected ' || v_expected || '); grade mismatches now ' || v_mm);
  EXCEPTION WHEN OTHERS THEN show('G1', FALSE, SQLERRM);
  END;

  -- G2
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id INTO v_sid;
    SELECT first_name, last_name, email, status INTO v_first, v_last, v_email, v_status
    FROM   students WHERE student_id = v_sid;
    show('G2', v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
         'stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
  EXCEPTION WHEN OTHERS THEN show('G2', FALSE, SQLERRM);
  END;

  -- G3
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, 'Bad', 'Email', 'jane.doe-at-email');
    show('G3', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN show('G3', TRUE, SQLERRM);
      ELSE show('G3', FALSE, SQLERRM); END IF;
  END;

  -- G4
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    show('G4', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN show('G4', TRUE, SQLERRM);
      ELSE show('G4', FALSE, SQLERRM); END IF;
  END;

  -- G5 (explicit NULLs, otherwise the column defaults would hide the trigger)
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, 1010, v_c_cs202, NULL, NULL)
    RETURNING enrollment_id INTO v_g5_enr;
    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments WHERE enrollment_id = v_g5_enr;
    show('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
         'enrollment ' || v_g5_enr || ' has date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_status);
  EXCEPTION WHEN OTHERS THEN show('G5', FALSE, SQLERRM);
  END;

  -- G6
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, v_c_cs501);
    show('G6', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN show('G6', TRUE, SQLERRM);
      ELSE show('G6', FALSE, SQLERRM); END IF;
  END;

  -- G7
  BEGIN
    SELECT COUNT(*) INTO v_expected FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_g7_rows FROM enrollments WHERE student_id = 1049 AND status = 'Dropped';
    SELECT COUNT(*) INTO v_n       FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    show('G7', v_g7_rows = v_expected AND v_n = 0,
         v_g7_rows || ' enrollment(s) set to Dropped (expected ' || v_expected || '), active left: ' || v_n);
  EXCEPTION WHEN OTHERS THEN show('G7', FALSE, SQLERRM);
  END;

  -- G8
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, v_c_cs302);
    show('G8', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN show('G8', TRUE, SQLERRM);
      ELSE show('G8', FALSE, SQLERRM); END IF;
  END;

  -- G9
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = v_c_eng101 AND status = 'Active';
    UPDATE courses SET max_students = 3 WHERE course_id = v_c_eng101;
    show('G9', SQL%ROWCOUNT = 1 AND v_n = 3, 'allowed; ENG101 has ' || v_n || ' Active enrollments');
  EXCEPTION WHEN OTHERS THEN show('G9', FALSE, SQLERRM);
  END;

  -- G10
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1020, v_c_eng101);
    show('G10', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      SELECT COUNT(*) INTO v_n FROM enrollments WHERE student_id = 1020 AND course_id = v_c_eng101;
      IF SQLCODE = trg_support_pkg.c_err_course_full AND v_n = 0 THEN
        show('G10', TRUE, SQLERRM || ' (insert undone)');
      ELSE
        show('G10', FALSE, SQLERRM || ' rows left=' || v_n);
      END IF;
  END;

  -- G11
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = v_c_eng101;
    show('G11', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN show('G11', TRUE, SQLERRM);
      ELSE show('G11', FALSE, SQLERRM); END IF;
  END;

  -- G12
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_enr;
    SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5_enr;
    show('G12', v_score = 87.5 AND v_grade = 'B', 'stored as ' || v_score || ', grade ' || v_grade);
  EXCEPTION WHEN OTHERS THEN show('G12', FALSE, SQLERRM);
  END;

  -- G13
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = v_enr5;
    show('G13', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN show('G13', TRUE, SQLERRM);
      ELSE show('G13', FALSE, SQLERRM); END IF;
  END;

  -- G14
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = v_enr5;
    show('G14', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_grade_change THEN show('G14', TRUE, SQLERRM);
      ELSE show('G14', FALSE, SQLERRM); END IF;
  END;

  -- G15
  BEGIN
    DELETE FROM courses WHERE course_id = v_c_cs101;
    show('G15', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN show('G15', TRUE, SQLERRM);
      ELSE show('G15', FALSE, SQLERRM); END IF;
  END;

  -- G16
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = v_enr75;
      show('G16', FALSE, 'no error was raised');
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN show('G16', TRUE, SQLERRM);
        ELSE show('G16', FALSE, SQLERRM); END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  END;

  -- G17
  BEGIN
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO   v_i, v_u, v_d
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;
    show('G17', v_i = 1 AND v_u = v_g1_rows + v_g7_rows + 1 AND v_d = 0,
         'I=' || v_i || ' U=' || v_u || ' D=' || v_d ||
         ' (expected I=1, U=' || (v_g1_rows + v_g7_rows + 1) || ', D=0)');
  EXCEPTION WHEN OTHERS THEN show('G17', FALSE, SQLERRM);
  END;

  -- audit report, still inside the transaction
  DBMS_OUTPUT.PUT_LINE('---------------- report_pkg.audit_report ----------------');
  report_pkg.audit_report(p_since => v_start);

  -- G18
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('---------------- after ROLLBACK ----------------');
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments;
    show('G18a', v_n = v_n_enr0, v_n || ' enrollments (before: ' || v_n_enr0 || ')');
    SELECT COUNT(*) INTO v_n FROM students;
    show('G18b', v_n = v_n_stu0, v_n || ' students (before: ' || v_n_stu0 || ')');
    SELECT max_students INTO v_n FROM courses WHERE course_id = v_c_eng101;
    show('G18c', v_n = v_max115_0, 'ENG101 has ' || v_n || ' seats (before: ' || v_max115_0 || ')');
    SELECT COUNT(*) INTO v_n FROM enrollment_audit;
    show('G18d', v_n = v_n_aud0, v_n || ' audit rows (before: ' || v_n_aud0 || ')');
    show('G18e', enr_hash = v_hash0, 'checksum of all enrollment rows is unchanged');
  END;
END;
/

SELECT (SELECT COUNT(*) FROM enrollments)       AS enrollments,
       (SELECT COUNT(*) FROM students)          AS students,
       (SELECT max_students FROM courses WHERE course_code = 'ENG101') AS eng101_seats,
       (SELECT COUNT(*) FROM enrollment_audit)  AS audit_rows
FROM   dual;
SELECT COUNT(*) AS jane_doe_rows FROM students WHERE email = 'jane.doe@email.com';