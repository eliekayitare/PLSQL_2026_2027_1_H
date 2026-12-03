-- =====================================================================
-- FILE    : 06_go_live_test.sql                  (Phase 5.1)
-- Purpose : attack the tables with PLAIN SQL (no registrar_pkg) and
--           prove that rules R1-R11 hold. One transaction, ROLLBACK at
--           the end, then SQL proof that the data is unchanged.
-- Run as  : lecturer @ XEPDB1 - SQL Developer "Run Script" (F5)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

VARIABLE v_audit_before NUMBER
VARIABLE v_enr_before   NUMBER
VARIABLE v_stu_before   NUMBER
VARIABLE v_max_115      NUMBER

-- ---------------------------------------------------------------------
-- Snapshot of the starting state (used by G17 and G18)
-- ---------------------------------------------------------------------
BEGIN
    SELECT NVL(MAX(audit_id), 0) INTO :v_audit_before FROM enrollment_audit;
    SELECT COUNT(*)              INTO :v_enr_before   FROM enrollments;
    SELECT COUNT(*)              INTO :v_stu_before   FROM students;
    SELECT max_students          INTO :v_max_115      FROM courses WHERE course_id = 115;
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('Start: ' || :v_enr_before || ' enrollments, '
                         || :v_stu_before || ' students, course 115 = '
                         || :v_max_115 || ' seats, last audit_id = ' || :v_audit_before);
END;
/

-- =====================================================================
-- G1 - G17: one transaction, each test in its own inner block
-- =====================================================================
DECLARE
    v_id       NUMBER;
    v_count    NUMBER;
    v_first    students.first_name%TYPE;
    v_last     students.last_name%TYPE;
    v_email    students.email%TYPE;
    v_status   students.status%TYPE;
    v_date     enrollments.enrollment_date%TYPE;
    v_score    enrollments.score%TYPE;
    v_grade    enrollments.grade%TYPE;
    v_i        NUMBER;
    v_u        NUMBER;
    v_d        NUMBER;
    v_err_code NUMBER;
    v_err_msg  VARCHAR2(4000);
BEGIN
    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G1: UPDATE enrollments SET score = score (graded rows)');
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_id := SQL%ROWCOUNT;

        -- the Phase 0 grade-mismatch query, as a count
        SELECT COUNT(*) INTO v_count
          FROM enrollments e
         WHERE e.score IS NOT NULL
           AND NVL(e.grade, '-') <> CASE
                                        WHEN e.score >= 90 THEN 'A'
                                        WHEN e.score >= 80 THEN 'B'
                                        WHEN e.score >= 70 THEN 'C'
                                        WHEN e.score >= 60 THEN 'D'
                                        ELSE 'F'
                                    END;
        DBMS_OUTPUT.PUT_LINE('    ' || v_id || ' rows updated; mismatches now ' || v_count);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_id = 71 AND v_count = 0 THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G2: INSERT student '' jane '' / '' DOE'' / Jane.Doe@Email.com, no status');
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
        RETURNING student_id INTO v_id;

        SELECT first_name, last_name, email, status
          INTO v_first, v_last, v_email, v_status
          FROM students WHERE student_id = v_id;

        DBMS_OUTPUT.PUT_LINE('    stored: ' || v_first || ' / ' || v_last || ' / '
                             || v_email || ' / ' || v_status);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_first = 'Jane' AND v_last = 'Doe'
                                             AND v_email = 'jane.doe@email.com'
                                             AND v_status = 'Active'
                                            THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G3: INSERT student with e-mail jane.doe-at-email');
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Jane', 'Smith', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G4: UPDATE student 1001 SET status = ''Expelled''');
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G5: INSERT enrollment 1010 / 103, no date or status');
    BEGIN
        -- explicit NULLs so the column DEFAULTs do not apply: the trigger fills them
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103, NULL, NULL, NULL, NULL)
        RETURNING enrollment_id INTO v_id;

        SELECT enrollment_date, status INTO v_date, v_status
          FROM enrollments WHERE enrollment_id = v_id;

        DBMS_OUTPUT.PUT_LINE('    enrollment ' || v_id || ': date '
                             || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active'
                                            THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G6: INSERT enrollment 1016 / 110 (CS501)');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G7: UPDATE student 1049 SET status = ''Suspended''');
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*) INTO v_count
          FROM enrollments
         WHERE student_id = 1049
           AND status     = trg_support_pkg.c_enrollment_dropped;

        DBMS_OUTPUT.PUT_LINE('    Dropped enrollments of 1049: ' || v_count);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_count = 1 THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G8: INSERT enrollment 1049 / 105');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G9: UPDATE course 115 SET max_students = 3');
    BEGIN
        SELECT COUNT(*) INTO v_count
          FROM enrollments
         WHERE course_id = 115 AND status = reg_constants_pkg.c_enrollment_active;

        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('    ' || SQL%ROWCOUNT || ' row updated (' || v_count
                             || ' Active enrollments)');
        DBMS_OUTPUT.PUT_LINE('    PASS');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G10: INSERT enrollment 1020 / 115 (course now full)');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            v_err_code := SQLCODE;        -- save before running another query
            v_err_msg  := SQLERRM;
            SELECT COUNT(*) INTO v_count
              FROM enrollments WHERE student_id = 1020 AND course_id = 115;
            IF v_err_code = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || v_err_msg);
                DBMS_OUTPUT.PUT_LINE('    rows for 1020/115 after the error: ' || v_count
                                     || CASE WHEN v_count = 0 THEN ' (insert undone)' END);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || v_err_msg);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G11: UPDATE course 115 SET max_students = 2');
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G12: UPDATE the G5 enrollment SET score = 87.3');
    BEGIN
        -- find the G5 enrollment with SQL
        SELECT enrollment_id INTO v_id
          FROM enrollments WHERE student_id = 1010 AND course_id = 103;

        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;

        SELECT score, grade INTO v_score, v_grade
          FROM enrollments WHERE enrollment_id = v_id;

        DBMS_OUTPUT.PUT_LINE('    enrollment ' || v_id || ' stored as '
                             || TO_CHAR(v_score, 'FM990.0') || ', grade ' || v_grade);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_score = 87.5 AND v_grade = 'B'
                                            THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G13: UPDATE enrollment 5 SET score = 105');
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G14: UPDATE enrollment 5 SET grade = ''A''');
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G15: DELETE course 101');
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G16: maintenance on, DELETE enrollment 75, maintenance off');
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('    FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);   -- always switch it off again
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('    PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
            END IF;
    END;

    -- -----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== G17: ENROLLMENT_AUDIT rows of this run by action');
    BEGIN
        SELECT COUNT(CASE WHEN action = trg_support_pkg.c_audit_insert THEN 1 END),
               COUNT(CASE WHEN action = trg_support_pkg.c_audit_update THEN 1 END),
               COUNT(CASE WHEN action = trg_support_pkg.c_audit_delete THEN 1 END)
          INTO v_i, v_u, v_d
          FROM enrollment_audit
         WHERE audit_id > :v_audit_before;

        DBMS_OUTPUT.PUT_LINE('    I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
        DBMS_OUTPUT.PUT_LINE('    ' || CASE WHEN v_i = 1 AND v_u = 73 AND v_d = 0
                                            THEN 'PASS' ELSE 'FAIL' END);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('    FAIL: ' || SQLERRM);
    END;
END;
/

-- Audit rows of this run grouped by action (screenshot for G17)
SELECT action, COUNT(*) AS audit_rows
  FROM enrollment_audit
 WHERE audit_id > :v_audit_before
 GROUP BY action
 ORDER BY action;

-- ---------------------------------------------------------------------
-- Audit report before the end of the transaction
-- ---------------------------------------------------------------------
BEGIN
    report_pkg.audit_report;
END;
/

-- ---------------------------------------------------------------------
-- End of the test transaction
-- ---------------------------------------------------------------------
ROLLBACK;

-- =====================================================================
-- G18: proof that the data is back to its original state
-- =====================================================================
PROMPT ===== G18: after ROLLBACK =====
SELECT (SELECT COUNT(*) FROM enrollments)                             AS enrollments,
       (SELECT COUNT(*) FROM students)                                AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)       AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit
         WHERE audit_id > :v_audit_before)                            AS new_audit_rows,
       CASE WHEN (SELECT COUNT(*) FROM enrollments) = :v_enr_before
             AND (SELECT COUNT(*) FROM students)    = :v_stu_before
             AND (SELECT max_students FROM courses WHERE course_id = 115) = :v_max_115
             AND (SELECT COUNT(*) FROM enrollment_audit WHERE audit_id > :v_audit_before) = 0
            THEN 'PASS' ELSE 'FAIL' END                               AS g18_result
  FROM dual;

-- Student 1049 is Active again and its enrollment is Active again
SELECT s.student_id, s.status AS student_status, e.course_id, e.status AS enrollment_status
  FROM students s JOIN enrollments e ON e.student_id = s.student_id
 WHERE s.student_id = 1049;

-- The 13 old grade mismatches are back too (the G1 fix was rolled back)
SELECT COUNT(*) AS grade_mismatches
  FROM enrollments e
 WHERE e.score IS NOT NULL
   AND NVL(e.grade, '-') <> CASE
                                WHEN e.score >= 90 THEN 'A'
                                WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C'
                                WHEN e.score >= 60 THEN 'D'
                                ELSE 'F'
                            END;
