-- ===========================================
-- FILE: 06_go_live_test.sql
-- PHASE: 5 - Go-Live Test
-- Purpose: attacks the tables with plain SQL INSERT,
--          UPDATE and DELETE statements. All tests are
--          run in one transaction and end with ROLLBACK.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON

PROMPT =========================================================
PROMPT PHASE 5 - GO-LIVE TEST
PROMPT =========================================================

DECLARE
    v_new_student_id     students.student_id%TYPE;
    v_g5_enrollment_id   enrollments.enrollment_id%TYPE;
    v_audit_start        NUMBER;
    v_test_start         TIMESTAMP := SYSTIMESTAMP;
    v_before_score       enrollments.score%TYPE;
    v_after_score        enrollments.score%TYPE;
    v_audit_i            NUMBER;
    v_audit_u            NUMBER;
    v_audit_d            NUMBER;
    v_count               NUMBER;
    v_actual_status       students.status%TYPE;
    v_actual_email        students.email%TYPE;
    v_actual_first_name   students.first_name%TYPE;
    v_actual_last_name    students.last_name%TYPE;
    v_actual_score        enrollments.score%TYPE;
    v_actual_grade        enrollments.grade%TYPE;

    PROCEDURE print_pass(p_test VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_test || ': PASS');
    END;

    PROCEDURE print_fail(
        p_test VARCHAR2,
        p_detail VARCHAR2
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            p_test || ': FAIL - ' || p_detail
        );
    END;

BEGIN
    -- --------------------------------------------------------
    -- Capture the audit sequence starting point.
    -- All changes in this test transaction will be rolled back.
    -- --------------------------------------------------------
    SELECT NVL(MAX(audit_id), 0)
    INTO v_audit_start
    FROM enrollment_audit;

    -- Course 115 must have three Active enrollments so that G9/G10/G11
    -- can test the capacity rules.
    -- Do NOT suspend student 1049 here: the R8 cascade trigger would
    -- immediately drop the student's enrollment before G7 could test
    -- that transition. G7 performs the required Active -> Suspended
    -- transition itself.
    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    -- ========================================================
    -- G1
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G1 ===');

    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;

        DBMS_OUTPUT.PUT_LINE(
            'Rows updated: ' || SQL%ROWCOUNT
        );

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE score IS NOT NULL
          AND grade <>
              CASE
                  WHEN score >= 90 THEN 'A'
                  WHEN score >= 80 THEN 'B'
                  WHEN score >= 70 THEN 'C'
                  WHEN score >= 60 THEN 'D'
                  ELSE 'F'
              END;

        IF v_count = 0 THEN
            print_pass('G1');
        ELSE
            print_fail('G1', 'Grade mismatch query returned rows');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G1', SQLERRM);
    END;

    -- ========================================================
    -- G2
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G2 ===');

    BEGIN
        SELECT NVL(MAX(student_id), 1050) + 1
        INTO v_new_student_id
        FROM students;

        INSERT INTO students (
            student_id,
            first_name,
            last_name,
            email
        )
        VALUES (
            v_new_student_id,
            '   jane ',
            ' DOE',
            'Jane.Doe@Email.com'
        );

        SELECT
            first_name,
            last_name,
            email,
            status
        INTO
            v_actual_first_name,
            v_actual_last_name,
            v_actual_email,
            v_actual_status
        FROM students
        WHERE student_id = v_new_student_id;

        IF v_actual_first_name = 'Jane'
           AND v_actual_last_name = 'Doe'
           AND v_actual_email = 'jane.doe@email.com'
           AND v_actual_status = 'Active'
        THEN
            print_pass('G2');
            DBMS_OUTPUT.PUT_LINE(
                'Stored: ' || v_actual_first_name || ' / ' ||
                v_actual_last_name || ' / ' ||
                v_actual_email || ' / ' ||
                v_actual_status
            );
        ELSE
            print_fail(
                'G2',
                'Values were not normalized as required'
            );
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G2', SQLERRM);
    END;

    -- ========================================================
    -- G3
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G3 ===');

    BEGIN
        INSERT INTO students (
            student_id,
            first_name,
            last_name,
            email
        )
        VALUES (
            v_new_student_id + 1,
            'Jane',
            'Doe',
            'jane.doe-at-email'
        );

        print_fail(
            'G3',
            'Insert unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                print_pass('G3');
            ELSE
                print_fail('G3', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G4
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G4 ===');

    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;

        print_fail(
            'G4',
            'Invalid status unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                print_pass('G4');
            ELSE
                print_fail('G4', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G5
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G5 ===');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1010,
            103
        );

        SELECT MAX(enrollment_id)
        INTO v_g5_enrollment_id
        FROM enrollments
        WHERE student_id = 1010
          AND course_id = 103;

        DECLARE
            v_date   DATE;
            v_status VARCHAR2(20);
        BEGIN
            SELECT enrollment_date, status
            INTO v_date, v_status
            FROM enrollments
            WHERE enrollment_id = v_g5_enrollment_id;

            IF TRUNC(v_date) = TRUNC(SYSDATE)
               AND v_status = 'Active'
            THEN
                print_pass('G5');
                DBMS_OUTPUT.PUT_LINE(
                    'Enrollment ID: ' || v_g5_enrollment_id ||
                    ' | Date: ' || TO_CHAR(v_date, 'YYYY-MM-DD') ||
                    ' | Status: ' || v_status
                );
            ELSE
                print_fail(
                    'G5',
                    'Date/status did not receive required defaults'
                );
            END IF;
        END;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G5', SQLERRM);
    END;

    -- ========================================================
    -- G6
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G6 ===');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1016,
            110
        );

        print_fail(
            'G6',
            '500-level enrollment unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                print_pass('G6');
            ELSE
                print_fail('G6', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G7
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G7 ===');

    BEGIN
        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        IF v_count = 1 THEN
            print_pass('G7');
        ELSE
            print_fail(
                'G7',
                'Expected 1 enrollment to become Dropped; found ' ||
                v_count
            );
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G7', SQLERRM);
    END;

    -- ========================================================
    -- G8
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G8 ===');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1049,
            105
        );

        print_fail(
            'G8',
            'Inactive student enrollment unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                print_pass('G8');
            ELSE
                print_fail('G8', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G9
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G9 ===');

    BEGIN
        UPDATE courses
        SET max_students = 3
        WHERE course_id = 115;

        IF SQL%ROWCOUNT = 1 THEN
            print_pass('G9');
        ELSE
            print_fail('G9', 'Course 115 was not updated');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G9', SQLERRM);
    END;

    -- ========================================================
    -- G10
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G10 ===');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1020,
            115
        );

        print_fail(
            'G10',
            'Full-course enrollment unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                print_pass('G10');
            ELSE
                print_fail('G10', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G11
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G11 ===');

    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;

        print_fail(
            'G11',
            'Capacity was lowered below active enrollment count'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                print_pass('G11');
            ELSE
                print_fail('G11', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G12
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G12 ===');

    BEGIN
        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enrollment_id;

        SELECT score, grade
        INTO v_actual_score, v_actual_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_enrollment_id;

        IF v_actual_score = 87.5
           AND v_actual_grade = 'B'
        THEN
            print_pass('G12');
            DBMS_OUTPUT.PUT_LINE(
                'Stored score = ' || v_actual_score ||
                ', grade = ' || v_actual_grade
            );
        ELSE
            print_fail(
                'G12',
                'Expected 87.5 / B but found ' ||
                v_actual_score || ' / ' ||
                v_actual_grade
            );
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            print_fail('G12', SQLERRM);
    END;

    -- ========================================================
    -- G13
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G13 ===');

    BEGIN
        SELECT score
        INTO v_before_score
        FROM enrollments
        WHERE enrollment_id = 5;

        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = 5;

        print_fail(
            'G13',
            'Invalid score unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                SELECT score
                INTO v_after_score
                FROM enrollments
                WHERE enrollment_id = 5;

                IF v_after_score = v_before_score THEN
                    print_pass('G13');
                ELSE
                    print_fail(
                        'G13',
                        'Score changed despite rejection'
                    );
                END IF;
            ELSE
                print_fail('G13', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G14
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G14 ===');

    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = 5;

        print_fail(
            'G14',
            'Grade-only change unexpectedly succeeded'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                print_pass('G14');
            ELSE
                print_fail('G14', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G15
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G15 ===');

    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;

        print_fail(
            'G15',
            'Course in use was unexpectedly deleted'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                print_pass('G15');
            ELSE
                print_fail('G15', SQLERRM);
            END IF;
    END;

    -- ========================================================
    -- G16
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G16 ===');

    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);

        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = 75;

            print_fail(
                'G16',
                'DELETE unexpectedly succeeded during maintenance'
            );
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    print_pass('G16');
                ELSE
                    print_fail('G16', SQLERRM);
                END IF;
        END;

        trg_support_pkg.set_maintenance_mode(FALSE);
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            print_fail('G16', SQLERRM);
    END;

    -- ========================================================
    -- G17
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G17 ===');

    SELECT
        NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
        NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
    INTO
        v_audit_i,
        v_audit_u,
        v_audit_d
    FROM enrollment_audit
    WHERE audit_id > v_audit_start;

    DBMS_OUTPUT.PUT_LINE(
        'Audit rows this run: I=' || v_audit_i ||
        ', U=' || v_audit_u ||
        ', D=' || v_audit_d
    );

    IF v_audit_i = 1
       AND v_audit_u = 73
       AND v_audit_d = 0
    THEN
        print_pass('G17');
    ELSE
        print_fail(
            'G17',
            'Expected I=1, U=73, D=0'
        );
    END IF;

    -- ========================================================
    -- Audit report before rollback.
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== AUDIT REPORT BEFORE ROLLBACK ===');

    report_pkg.audit_report(
        p_since => v_test_start
    );

    -- ========================================================
    -- G18
    -- ========================================================
    DBMS_OUTPUT.PUT_LINE('=== G18 ===');

    ROLLBACK;

    -- Check the rollback state with separate queries.
    DECLARE
        v_enrollment_total NUMBER;
        v_student_total    NUMBER;
        v_course_capacity  NUMBER;
        v_test_audit_rows  NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO v_enrollment_total
        FROM enrollments;

        SELECT COUNT(*)
        INTO v_student_total
        FROM students;

        SELECT max_students
        INTO v_course_capacity
        FROM courses
        WHERE course_id = 115;

        SELECT COUNT(*)
        INTO v_test_audit_rows
        FROM enrollment_audit
        WHERE audit_id > v_audit_start;

        IF v_enrollment_total = 75
           AND v_student_total = 50
           AND v_course_capacity = 35
           AND v_test_audit_rows = 0
        THEN
            print_pass('G18');
        ELSE
            print_fail(
                'G18',
                'Expected 75 enrollments, 50 students, ' ||
                'course 115 capacity 35, and 0 audit rows'
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'After ROLLBACK: enrollments=' ||
            v_enrollment_total ||
            ', students=' || v_student_total ||
            ', course 115 seats=' || v_course_capacity ||
            ', test audit rows=' || v_test_audit_rows
        );
    END;

END;
/

PROMPT
PROMPT Expected G17 for the supplied baseline:
PROMPT   I = 1, U = 73, D = 0
PROMPT Expected G18:
PROMPT   75 enrollments, 50 students, course 115 back to 35,
PROMPT   and no audit rows from this transaction.
PROMPT
PROMPT IMPORTANT: The script deliberately ends with ROLLBACK.
PROMPT
