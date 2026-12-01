-- ============================================================
-- Script 06 - Phase 5.1: Go-Live test (G1 to G18)
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: scripts 01 to 05 and the Assignment 5 packages
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
-- What the task asks: one anonymous block that runs every scenario G1 to
-- G17 in a single transaction, each test in its own inner block; a test
-- that expects an error has a WHEN OTHERS handler that compares SQLCODE
-- with the matching constant and prints PASS or FAIL with SQLERRM; then a
-- ROLLBACK and the proof (G18) that the database is back to its original
-- state.
-- My approach:
--  * A small local procedure, show_result, prints "G3 PASS | text" or
--    "G3 FAIL | text" and counts the passes and the fails.
--  * No ID is typed that can be found with SQL: the new student and the
--    enrollment of G5 are read back with RETURNING INTO.
--  * The expected numbers (71 rows in G1, I = 1, U = 73, D = 0 in G17) are
--    printed next to the real ones. The real ones are computed from the
--    data, so the test also tells me if my data is not the original data.
--  * Maintenance mode (G16) is switched off again in every case, because a
--    package variable is NOT rolled back.
--  * There is no COMMIT, no DDL and no ALTER TRIGGER inside the test: any
--    of them would end the transaction and the ROLLBACK would undo nothing.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_start        TIMESTAMP := SYSTIMESTAMP;
  v_pass         PLS_INTEGER := 0;
  v_fail         PLS_INTEGER := 0;

  v_graded       NUMBER;
  v_rows         NUMBER;
  v_mis_before   NUMBER;
  v_mis_after    NUMBER;
  v_new_student  students.student_id%TYPE;
  v_first        students.first_name%TYPE;
  v_last         students.last_name%TYPE;
  v_email        students.email%TYPE;
  v_status       students.status%TYPE;
  v_g5_id        enrollments.enrollment_id%TYPE;
  v_g5_date      enrollments.enrollment_date%TYPE;
  v_g5_status    enrollments.status%TYPE;
  v_score        enrollments.score%TYPE;
  v_grade        enrollments.grade%TYPE;
  v_dropped      NUMBER := 0;
  v_count        NUMBER;
  v_ins          NUMBER;
  v_upd          NUMBER;
  v_del          NUMBER;
  v_upd_expected NUMBER;

  -- prints one result line and counts it
  PROCEDURE show_result (p_test IN VARCHAR2, p_ok IN BOOLEAN, p_text IN VARCHAR2) IS
  BEGIN
    IF p_ok THEN
      v_pass := v_pass + 1;
    ELSE
      v_fail := v_fail + 1;
    END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 4) || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END
                         || ' | ' || SUBSTR(p_text, 1, 220));
  END show_result;

BEGIN
  DBMS_OUTPUT.PUT_LINE('===== GO-LIVE TEST started at '
                       || TO_CHAR(v_start, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

  -- ---------- G1: repair every stored grade ----------
  BEGIN
    SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;
    SELECT COUNT(*) INTO v_mis_before
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    NVL(grade, '?') <> reg_util_pkg.letter_grade(score);

    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;

    SELECT COUNT(*) INTO v_mis_after
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    NVL(grade, '?') <> reg_util_pkg.letter_grade(score);

    show_result('G1', v_rows = v_graded AND v_mis_after = 0,
           v_rows || ' rows updated (expected 71); grade mismatches '
           || v_mis_before || ' -> ' || v_mis_after);
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G1', FALSE, SQLERRM);
  END;

  -- ---------- G2: a messy but valid student ----------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email, status)
    VALUES (student_seq.NEXTVAL, '  jane ', ' DOE', 'Jane.Doe@Email.com', NULL)
    RETURNING student_id INTO v_new_student;

    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students
    WHERE  student_id = v_new_student;

    show_result('G2', v_first = 'Jane' AND v_last = 'Doe'
                 AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
           'stored as ' || v_first || ' ' || v_last || ' | ' || v_email
           || ' | ' || v_status);
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G2', FALSE, SQLERRM);
  END;

  -- ---------- G3: invalid e-mail ----------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, 'Bad', 'Email', 'jane.doe-at-email');
    show_result('G3', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        show_result('G3', TRUE, SQLERRM);
      ELSE
        show_result('G3', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G4: invalid status ----------
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    show_result('G4', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        show_result('G4', TRUE, SQLERRM);
      ELSE
        show_result('G4', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G5: a valid enrollment with no date and no status ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103, NULL, NULL)
    RETURNING enrollment_id INTO v_g5_id;

    SELECT enrollment_date, status
    INTO   v_g5_date, v_g5_status
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;

    show_result('G5', TRUNC(v_g5_date) = TRUNC(SYSDATE) AND v_g5_status = 'Active',
           'enrollment ' || v_g5_id || ' inserted with date '
           || TO_CHAR(v_g5_date, 'YYYY-MM-DD') || ' and status ' || v_g5_status);
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G5', FALSE, SQLERRM);
  END;

  -- ---------- G6: GPA too low for a 500-level course ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, 110);
    show_result('G6', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
        show_result('G6', TRUE, SQLERRM);
      ELSE
        show_result('G6', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G7: suspending a student drops the enrollments ----------
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    SELECT COUNT(*) INTO v_dropped
    FROM   enrollments
    WHERE  student_id = 1049
    AND    status     = 'Dropped';

    show_result('G7', v_dropped >= 1,
           'student 1049 suspended: ' || v_dropped || ' enrollment(s) now Dropped');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G7', FALSE, SQLERRM);
  END;

  -- ---------- G8: a suspended student cannot enroll ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, 105);
    show_result('G8', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
        show_result('G8', TRUE, SQLERRM);
      ELSE
        show_result('G8', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G9: lower the capacity of course 115 to 3 (allowed) ----------
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    show_result('G9', SQL%ROWCOUNT = 1, 'course 115 capacity set to 3');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G9', FALSE, SQLERRM);
  END;

  -- ---------- G10: a fourth student in course 115 (full) ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1020, 115);
    show_result('G10', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_course_full THEN
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  student_id = 1020 AND course_id = 115;
        show_result('G10', v_count = 0,
               SQLERRM || ' | rows left by the failed insert: ' || v_count);
      ELSE
        show_result('G10', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G11: capacity lower than the Active enrollments ----------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    show_result('G11', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
        show_result('G11', TRUE, SQLERRM);
      ELSE
        show_result('G11', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G12: score 87.3 on the enrollment of G5 ----------
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

    SELECT score, grade
    INTO   v_score, v_grade
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;

    show_result('G12', v_score = 87.5 AND v_grade = 'B',
           'stored score ' || v_score || ' and grade ' || v_grade);
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G12', FALSE, SQLERRM);
  END;

  -- ---------- G13: score 105 ----------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    show_result('G13', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
        show_result('G13', TRUE, SQLERRM);
      ELSE
        show_result('G13', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G14: change a grade without the score ----------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    show_result('G14', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
        show_result('G14', TRUE, SQLERRM);
      ELSE
        show_result('G14', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G15: delete a course that has enrollments ----------
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    show_result('G15', FALSE, 'no error was raised');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
        show_result('G15', TRUE, SQLERRM);
      ELSE
        show_result('G15', FALSE, SQLERRM);
      END IF;
  END;

  -- ---------- G16: maintenance mode ----------
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = 75;
      show_result('G16', FALSE, 'no error was raised');
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
          show_result('G16', TRUE, SQLERRM);
        ELSE
          show_result('G16', FALSE, SQLERRM);
        END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);   -- always switched off again
  END;

  -- ---------- G17: audit totals of this run ----------
  BEGIN
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO   v_ins, v_upd, v_del
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;

    -- U = the rows of G1 + the dropped rows of G7 + the score of G12
    v_upd_expected := v_rows + v_dropped + 1;

    show_result('G17', v_ins = 1 AND v_upd = v_upd_expected AND v_del = 0,
           'I = ' || v_ins || ' (expected 1) | U = ' || v_upd
           || ' (expected 73) | D = ' || v_del || ' (expected 0)');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G17', FALSE, SQLERRM);
  END;

  -- ---------- the audit report of this run (README, Phase 4) ----------
  BEGIN
    report_pkg.audit_report(v_start);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('audit_report failed: ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('===== RESULT: ' || v_pass || ' PASS, ' || v_fail
                       || ' FAIL (before the ROLLBACK) =====');
END;
/

-- ============================================================
-- Rows written to the audit table by this run, before the ROLLBACK
-- ============================================================
SELECT action, COUNT(*) AS audit_rows
FROM   enrollment_audit
GROUP BY action
ORDER BY action;

-- ============================================================
-- ROLLBACK: undo everything the test did
-- ============================================================
ROLLBACK;

-- ============================================================
-- G18: the database is back to its original state
-- ============================================================
SELECT (SELECT COUNT(*) FROM enrollments)              AS enrollments_now,
       (SELECT COUNT(*) FROM students)                 AS students_now,
       (SELECT COUNT(*) FROM enrollment_audit)         AS audit_rows_now,
       (SELECT max_students FROM courses WHERE course_id = 115) AS max_students_115,
       (SELECT status FROM students WHERE student_id = 1049)     AS status_1049
FROM   dual;

-- The grade mismatches of Phase 0 are back too, because G1 was undone
SELECT COUNT(*) AS grade_mismatches_now
FROM   enrollments
WHERE  score IS NOT NULL
AND    NVL(grade, '?') <> reg_util_pkg.letter_grade(score);

-- Maintenance mode must be OFF (a package variable is not rolled back)
BEGIN
  DBMS_OUTPUT.PUT_LINE('Maintenance mode after the test: '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON (problem!)' ELSE 'OFF' END);
END;
/