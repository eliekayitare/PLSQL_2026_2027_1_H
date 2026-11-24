-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 5.1: Go-Live test G1 - G18
-- Author : Kwihangana Enock | ID: 20252SEN187
-- Only plain SQL (INSERT / UPDATE / DELETE) is used against the
-- tables, never registrar_pkg, to prove that the triggers enforce
-- the rules even when someone bypasses the module. All tests run
-- in ONE transaction that ends with ROLLBACK.
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- highest audit_id before the test: rows of this run are above it
VARIABLE g_last_audit NUMBER
BEGIN
    SELECT NVL(MAX(audit_id), 0) INTO :g_last_audit FROM enrollment_audit;
END;
/

DECLARE
    v_start   TIMESTAMP := SYSTIMESTAMP;   -- for the audit report
    v_count   PLS_INTEGER;
    v_rows    PLS_INTEGER;
    v_id      NUMBER;
    v_first   students.first_name%TYPE;
    v_last    students.last_name%TYPE;
    v_email   students.email%TYPE;
    v_status  VARCHAR2(20);
    v_date    DATE;
    v_score   enrollments.score%TYPE;
    v_grade   enrollments.grade%TYPE;
    v_i       PLS_INTEGER;
    v_u       PLS_INTEGER;
    v_d       PLS_INTEGER;

    -- result line for a test that expected an error
    PROCEDURE expect (p_test IN VARCHAR2, p_code IN PLS_INTEGER) IS
        v_msg VARCHAR2(4000) := SQLERRM;
    BEGIN
        v_msg := SUBSTR(v_msg, 1, INSTR(v_msg || CHR(10), CHR(10)) - 1);
        IF SQLCODE = p_code THEN
            DBMS_OUTPUT.PUT_LINE(p_test || ' PASS | ' || v_msg);
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_test || ' FAIL | ' || v_msg);
        END IF;
    END expect;

    -- result line for a test that expected success
    PROCEDURE check_ok (p_test IN VARCHAR2, p_ok IN BOOLEAN, p_detail IN VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_test || CASE WHEN p_ok THEN ' PASS | ' ELSE ' FAIL | ' END
                             || p_detail);
    END check_ok;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== GO-LIVE TEST ===');

    -- G1: re-save every score; the score trigger re-derives the grade
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_rows := SQL%ROWCOUNT;

        -- the grade-mismatch query from Phase 0
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  score IS NOT NULL
        AND    NVL(grade, '-') != CASE
                                      WHEN score >= 90 THEN 'A'
                                      WHEN score >= 80 THEN 'B'
                                      WHEN score >= 70 THEN 'C'
                                      WHEN score >= 60 THEN 'D'
                                      ELSE 'F'
                                  END;
        check_ok('G1 ', v_rows = 71 AND v_count = 0,
                 v_rows || ' rows updated, grade mismatches now ' || v_count);
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1  FAIL | ' || SQLERRM);
    END;

    -- G2: messy student data is cleaned, status defaults to Active
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
        RETURNING first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status;
        check_ok('G2 ', v_first = 'Jane' AND v_last = 'Doe'
                        AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
                 'stored as ' || v_first || ' / ' || v_last || ' / '
                 || v_email || ' / ' || v_status);
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2  FAIL | ' || SQLERRM);
    END;

    -- G3: invalid e-mail
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3  FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G3 ', trg_support_pkg.c_err_invalid_student);
    END;

    -- G4: invalid status
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G4 ', trg_support_pkg.c_err_invalid_student);
    END;

    -- G5: enrollment without date or status
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103)
        RETURNING enrollment_id, enrollment_date, status INTO v_id, v_date, v_status;
        check_ok('G5 ', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
                 'enrollment ' || v_id || ' inserted with date '
                 || TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_status);
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5  FAIL | ' || SQLERRM);
    END;

    -- G6: 500-level course with a GPA below 3.0
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6  FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G6 ', trg_support_pkg.c_err_gpa_too_low);
    END;

    -- G7: student stops being Active -> enrollments Dropped (cascade)
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  student_id = 1049 AND status = 'Dropped';
        check_ok('G7 ', v_count = 1, v_count || ' enrollment(s) of 1049 now Dropped');
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7  FAIL | ' || SQLERRM);
    END;

    -- G8: student not Active
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8  FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G8 ', trg_support_pkg.c_err_student_not_active);
    END;

    -- G9: max_students = number of Active enrollments is allowed
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  course_id = 115 AND status = 'Active';
        check_ok('G9 ', TRUE, 'max_students of 115 set to 3 ('
                              || v_count || ' Active enrollments)');
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9  FAIL | ' || SQLERRM);
    END;

    -- G10: course full; the statement-level trigger undoes the insert
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN
        expect('G10', trg_support_pkg.c_err_course_full);
        SELECT COUNT(*) INTO v_count
        FROM   enrollments
        WHERE  student_id = 1020 AND course_id = 115;
        DBMS_OUTPUT.PUT_LINE('    rows of 1020 in 115 after the error: ' || v_count
                             || ' (insert undone)');
    END;

    -- G11: max_students below the Active enrollments
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G11', trg_support_pkg.c_err_capacity_too_low);
    END;

    -- G12: score of the G5 enrollment (found with SQL) rounded, grade derived
    BEGIN
        SELECT enrollment_id INTO v_id
        FROM   enrollments
        WHERE  student_id = 1010 AND course_id = 103;

        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id
        RETURNING score, grade INTO v_score, v_grade;
        check_ok('G12', v_score = 87.5 AND v_grade = 'B',
                 'enrollment ' || v_id || ' stored as ' || v_score || ', grade ' || v_grade);
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12 FAIL | ' || SQLERRM);
    END;

    -- G13: score out of range
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G13', trg_support_pkg.c_err_invalid_score);
    END;

    -- G14: grade changed without the score
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G14', trg_support_pkg.c_err_grade_change);
    END;

    -- G15: course still in use
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN expect('G15', trg_support_pkg.c_err_course_in_use);
    END;

    -- G16: maintenance mode on, DELETE rejected, maintenance mode off
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('G16 FAIL | no error');
    EXCEPTION WHEN OTHERS THEN
        trg_support_pkg.set_maintenance_mode(FALSE);
        expect('G16', trg_support_pkg.c_err_maintenance_mode);
    END;

    -- audit report of this run, before the ROLLBACK
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.audit_report(v_start);
    DBMS_OUTPUT.PUT_LINE('');

    -- G17: audit rows of this run by action
    BEGIN
        SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
               COUNT(CASE WHEN action = 'U' THEN 1 END),
               COUNT(CASE WHEN action = 'D' THEN 1 END)
        INTO   v_i, v_u, v_d
        FROM   enrollment_audit
        WHERE  audit_id > :g_last_audit;
        check_ok('G17', v_i = 1 AND v_u = 73 AND v_d = 0,
                 'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G17 FAIL | ' || SQLERRM);
    END;
EXCEPTION
    WHEN OTHERS THEN
        trg_support_pkg.set_maintenance_mode(FALSE);   -- never leave it on
        RAISE;
END;
/

-- ============================================================
-- End of the transaction: undo every test change
-- ============================================================
ROLLBACK;

-- ------------------------------------------------------------
-- G18: the data is back to its original state
-- ------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM enrollments)                             AS enrollments,
       (SELECT COUNT(*) FROM students)                                AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)       AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit
        WHERE  audit_id > :g_last_audit)                              AS test_audit_rows,
       CASE
           WHEN (SELECT COUNT(*) FROM enrollments) = 75
            AND (SELECT COUNT(*) FROM students) = 50
            AND (SELECT max_students FROM courses WHERE course_id = 115) = 35
            AND (SELECT COUNT(*) FROM enrollment_audit
                 WHERE  audit_id > :g_last_audit) = 0
           THEN 'PASS' ELSE 'FAIL'
       END                                                            AS g18
FROM   dual;
