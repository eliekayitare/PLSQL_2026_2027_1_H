-- ============================================================
-- FILE    : 06_go_live_test.sql                  (Phase 5.1)
-- Purpose : attack the tables with PLAIN SQL (no registrar_pkg)
--           and prove that the triggers enforce R1-R11.
--           G1-G17 run in ONE transaction, each in its own inner
--           block; then ROLLBACK and G18 proves with SQL that the
--           data is back to its original state.
-- Note    : no ALTER TRIGGER / DDL in this script - DDL would
--           COMMIT the test transaction (see 07 for management).
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET LINESIZE 200
SET PAGESIZE 100
SET FEEDBACK ON
SET AUTOCOMMIT OFF

VARIABLE b_audit_before NUMBER
VARIABLE b_max_student  NUMBER
VARIABLE b_mismatch_before NUMBER

PROMPT
PROMPT ===== Starting point =====
BEGIN
  SELECT NVL(MAX(audit_id), 0)   INTO :b_audit_before FROM enrollment_audit;
  SELECT MAX(student_id)         INTO :b_max_student  FROM students;
  -- the Phase 0 grade-mismatch query, as a count
  SELECT COUNT(*) INTO :b_mismatch_before
    FROM enrollments e
   WHERE e.score IS NOT NULL
     AND NVL(e.grade, '-') <> CASE WHEN e.score >= 90 THEN 'A'
                                   WHEN e.score >= 80 THEN 'B'
                                   WHEN e.score >= 70 THEN 'C'
                                   WHEN e.score >= 60 THEN 'D'
                                   ELSE 'F' END;
  DBMS_OUTPUT.PUT_LINE('Highest audit_id before the test : ' || :b_audit_before);
  DBMS_OUTPUT.PUT_LINE('Highest student_id before        : ' || :b_max_student);
  DBMS_OUTPUT.PUT_LINE('Grade mismatches before          : ' || :b_mismatch_before);
END;
/

PROMPT
PROMPT ===== Go-Live tests G1 - G17 (one transaction) =====
DECLARE
  v_start     TIMESTAMP := SYSTIMESTAMP;
  v_rows      NUMBER;
  v_count     NUMBER;
  v_new_id    NUMBER;
  v_g5_id     enrollments.enrollment_id%TYPE;
  v_first     students.first_name%TYPE;
  v_last      students.last_name%TYPE;
  v_email     students.email%TYPE;
  v_status    students.status%TYPE;
  v_date      enrollments.enrollment_date%TYPE;
  v_score     enrollments.score%TYPE;
  v_grade     enrollments.grade%TYPE;
  v_i         NUMBER;
  v_u         NUMBER;
  v_d         NUMBER;

  PROCEDURE result(p_test VARCHAR2, p_ok BOOLEAN, p_detail VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5)
                         || CASE WHEN p_ok THEN 'PASS ' ELSE 'FAIL ' END
                         -- first line only: SQLERRM also carries the
                         -- ORA-06512 / ORA-04088 call stack of the trigger
                         || REGEXP_SUBSTR(p_detail, '[^' || CHR(10) || ']+'));
  END result;

  FUNCTION mismatches RETURN NUMBER IS
    n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO n
      FROM enrollments e
     WHERE e.score IS NOT NULL
       AND NVL(e.grade, '-') <> CASE WHEN e.score >= 90 THEN 'A'
                                     WHEN e.score >= 80 THEN 'B'
                                     WHEN e.score >= 70 THEN 'C'
                                     WHEN e.score >= 60 THEN 'D'
                                     ELSE 'F' END;
    RETURN n;
  END mismatches;
BEGIN
  -- G1: touch every score; the score trigger re-derives the grades
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows  := SQL%ROWCOUNT;
    v_count := mismatches;
    result('G1', v_rows = 71 AND v_count = 0,
           v_rows || ' rows updated; grade mismatches now ' || v_count);
  EXCEPTION
    WHEN OTHERS THEN result('G1', FALSE, SQLERRM);
  END;

  -- G2: names and e-mail cleaned, status defaulted
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_new_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_new_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

    SELECT first_name, last_name, email, status
      INTO v_first, v_last, v_email, v_status
      FROM students WHERE student_id = v_new_id;
    result('G2', v_first = 'Jane' AND v_last = 'Doe'
                 AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
           'stored as ' || v_first || ' / ' || v_last || ' / '
           || v_email || ' / ' || v_status);
  EXCEPTION
    WHEN OTHERS THEN result('G2', FALSE, SQLERRM);
  END;

  -- G3: invalid e-mail
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_new_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_new_id, 'Jane', 'Doe', 'jane.doe-at-email');
    result('G3', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        result('G3', TRUE, SQLERRM);
      ELSE
        result('G3', FALSE, SQLERRM);
      END IF;
  END;

  -- G4: invalid status
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    result('G4', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        result('G4', TRUE, SQLERRM);
      ELSE
        result('G4', FALSE, SQLERRM);
      END IF;
  END;

  -- G5: enrollment without date or status
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_new_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_new_id, 1010, 103);

    -- find the new row with SQL
    SELECT enrollment_id, enrollment_date, status
      INTO v_g5_id, v_date, v_status
      FROM enrollments
     WHERE student_id = 1010 AND course_id = 103;
    result('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
           'enrollment ' || v_g5_id || ' inserted on '
           || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
  EXCEPTION
    WHEN OTHERS THEN result('G5', FALSE, SQLERRM);
  END;

  -- G6: 500-level course, GPA 2.7
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_new_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_new_id, 1016, 110);
    result('G6', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
        result('G6', TRUE, SQLERRM);
      ELSE
        result('G6', FALSE, SQLERRM);
      END IF;
  END;

  -- G7: student stops being Active -> cascade
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_count
      FROM enrollments
     WHERE student_id = 1049 AND status = 'Dropped';
    result('G7', v_count = 1, v_count || ' enrollment(s) of 1049 now Dropped');
  EXCEPTION
    WHEN OTHERS THEN result('G7', FALSE, SQLERRM);
  END;

  -- G8: student 1049 is no longer Active
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_new_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_new_id, 1049, 105);
    result('G8', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
        result('G8', TRUE, SQLERRM);
      ELSE
        result('G8', FALSE, SQLERRM);
      END IF;
  END;

  -- G9: shrink course 115 to exactly its Active enrollments
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    result('G9', SQL%ROWCOUNT = 1, 'allowed, max_students of 115 is now 3');
  EXCEPTION
    WHEN OTHERS THEN result('G9', FALSE, SQLERRM);
  END;

  -- G10: course 115 is now full
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_new_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_new_id, 1020, 115);
    result('G10', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DECLARE
        v_code PLS_INTEGER    := SQLCODE;   -- capture before running more SQL
        v_msg  VARCHAR2(4000) := REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+');
      BEGIN
        SELECT COUNT(*) INTO v_count
          FROM enrollments WHERE student_id = 1020 AND course_id = 115;
        IF v_code = trg_support_pkg.c_err_course_full AND v_count = 0 THEN
          result('G10', TRUE, v_msg || ' (insert undone, rows left: ' || v_count || ')');
        ELSE
          result('G10', FALSE, v_msg);
        END IF;
      END;
  END;

  -- G11: below the current Active enrollments
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    result('G11', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
        result('G11', TRUE, SQLERRM);
      ELSE
        result('G11', FALSE, SQLERRM);
      END IF;
  END;

  -- G12: score on the G5 enrollment is rounded, grade derived
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;
    SELECT score, grade INTO v_score, v_grade
      FROM enrollments WHERE enrollment_id = v_g5_id;
    result('G12', v_score = 87.5 AND v_grade = 'B',
           'enrollment ' || v_g5_id || ' stored as ' || v_score || ', grade ' || v_grade);
  EXCEPTION
    WHEN OTHERS THEN result('G12', FALSE, SQLERRM);
  END;

  -- G13: score out of range
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    result('G13', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
        result('G13', TRUE, SQLERRM);
      ELSE
        result('G13', FALSE, SQLERRM);
      END IF;
  END;

  -- G14: grade changed on its own
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    result('G14', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
        result('G14', TRUE, SQLERRM);
      ELSE
        result('G14', FALSE, SQLERRM);
      END IF;
  END;

  -- G15: course with enrollments
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    result('G15', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
        result('G15', TRUE, SQLERRM);
      ELSE
        result('G15', FALSE, SQLERRM);
      END IF;
  END;

  -- G16: maintenance mode
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments WHERE enrollment_id = 75;
    trg_support_pkg.set_maintenance_mode(FALSE);
    result('G16', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      DECLARE
        v_code PLS_INTEGER    := SQLCODE;
        v_msg  VARCHAR2(4000) := REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+');
      BEGIN
        trg_support_pkg.set_maintenance_mode(FALSE);   -- always switch it off again
        IF v_code = trg_support_pkg.c_err_maintenance_mode THEN
          result('G16', TRUE, v_msg);
        ELSE
          result('G16', FALSE, v_msg);
        END IF;
      END;
  END;

  -- G17: audit rows written by this run
  BEGIN
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
      INTO v_i, v_u, v_d
      FROM enrollment_audit
     WHERE audit_id > :b_audit_before;
    result('G17', v_i = 1 AND v_u = 73 AND v_d = 0,
           'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
  EXCEPTION
    WHEN OTHERS THEN result('G17', FALSE, SQLERRM);
  END;

  -- the audit report for everything this run changed
  DBMS_OUTPUT.PUT_LINE(' ');
  report_pkg.audit_report(v_start);
END;
/

PROMPT
PROMPT ===== ROLLBACK the whole test transaction =====
ROLLBACK;

PROMPT
PROMPT ===== G18 after ROLLBACK: data back to its original state =====
COLUMN check_name FORMAT A34
COLUMN actual     FORMAT A12
COLUMN expected   FORMAT A12
COLUMN verdict    FORMAT A7
SELECT check_name, actual, expected,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS verdict
  FROM (
    SELECT 'enrollments'                  AS check_name,
           TO_CHAR(COUNT(*))              AS actual, '75' AS expected FROM enrollments
    UNION ALL
    SELECT 'students', TO_CHAR(COUNT(*)), '50' FROM students
    UNION ALL
    SELECT 'course 115 max_students', TO_CHAR(max_students), '35'
      FROM courses WHERE course_id = 115
    UNION ALL
    SELECT 'audit rows from this run', TO_CHAR(COUNT(*)), '0'
      FROM enrollment_audit WHERE audit_id > :b_audit_before
    UNION ALL
    SELECT 'student 1049 status', status, 'Active'
      FROM students WHERE student_id = 1049
    UNION ALL
    SELECT 'enrollments of 1049 Dropped', TO_CHAR(COUNT(*)), '0'
      FROM enrollments WHERE student_id = 1049 AND status = 'Dropped'
    UNION ALL
    SELECT 'enrollment 5 score / grade', TO_CHAR(score) || ' / ' || grade, '80 / B'
      FROM enrollments WHERE enrollment_id = 5
    UNION ALL
    SELECT 'students added by the test', TO_CHAR(COUNT(*)), '0'
      FROM students WHERE student_id > :b_max_student
    UNION ALL
    SELECT 'grade mismatches (as before)', TO_CHAR(COUNT(*)), TO_CHAR(:b_mismatch_before)
      FROM enrollments e
     WHERE e.score IS NOT NULL
       AND NVL(e.grade, '-') <> CASE WHEN e.score >= 90 THEN 'A'
                                     WHEN e.score >= 80 THEN 'B'
                                     WHEN e.score >= 70 THEN 'C'
                                     WHEN e.score >= 60 THEN 'D'
                                     ELSE 'F' END
  );

BEGIN
  DBMS_OUTPUT.PUT_LINE('Maintenance mode after the test: '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON (FAIL)' ELSE 'OFF' END);
END;
/
