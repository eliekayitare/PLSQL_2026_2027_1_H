-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 4: report_pkg with the new audit_report procedure
-- The specification and body from Assignment 5 are re-created
-- unchanged, with audit_report added.
-- Author : Kwihangana Enock | ID: 20252SEN187
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript, course report and
--           the audit report of ENROLLMENT_AUDIT (R7)
--           (read-only, uses reg_util_pkg and reg_constants_pkg)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg
IS
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript (p_student_id IN NUMBER);

    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg
IS
    -- ===========================================
    -- FUNCTION: tuition_for_credits
    -- Purpose : tuition for a number of credits
    -- Params  : p_credits IN NUMBER
    -- Returns : p_credits * tuition rate (NULL counts as 0 credits)
    -- Rules   : R10
    -- ===========================================
    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER
    IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ===========================================
    -- FUNCTION: tuition_for_student
    -- Purpose : tuition of one student over the credits of the
    --           student's Active enrollments
    -- Params  : p_student_id IN NUMBER
    -- Returns : NUMBER, 0 when the student has no Active enrollment
    -- Rules   : R10 (rate applied by tuition_for_credits)
    -- ===========================================
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN
        SELECT SUM(c.credits)
        INTO   v_credits
        FROM   enrollments e
        JOIN   courses     c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status     = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- ===========================================
    -- PROCEDURE: student_transcript
    -- Purpose : prints one line per course of a student (code,
    --           name, credits, score or 'Not graded', grade),
    --           then GPA, total Active credits and tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6 (reg_util_pkg.letter_grade), R10
    -- ===========================================
    PROCEDURE student_transcript (p_student_id IN NUMBER)
    IS
        CURSOR c_courses IS
            SELECT c.course_code, c.course_name, c.credits, e.score, e.status
            FROM   enrollments e
            JOIN   courses     c ON c.course_id = e.course_id
            WHERE  e.student_id = p_student_id
            ORDER  BY c.course_code;

        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
        v_lines   PLS_INTEGER := 0;
    BEGIN
        BEGIN
            SELECT gpa
            INTO   v_gpa
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || p_student_id || ' '
                             || reg_util_pkg.student_name(p_student_id));
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 8) || RPAD('Course', 32) || RPAD('Cr', 4)
                             || RPAD('Score', 12) || RPAD('Grade', 6) || 'Status');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));

        FOR r IN c_courses LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8)
                || RPAD(r.course_name, 32)
                || RPAD(r.credits, 4)
                || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                || RPAD(NVL(reg_util_pkg.letter_grade(r.score), '-'), 6)
                || r.status);

            v_lines := v_lines + 1;
            IF r.status = reg_constants_pkg.c_status_active THEN
                v_credits := v_credits + r.credits;   -- R10 counts Active only
            END IF;
        END LOOP;

        IF v_lines = 0 THEN
            DBMS_OUTPUT.PUT_LINE('(no enrollments)');
        END IF;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
        DBMS_OUTPUT.PUT_LINE('Active credits: ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
                             || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    END student_transcript;

    -- ===========================================
    -- PROCEDURE: course_report
    -- Purpose : per course of a department: seats left and the
    --           A-F distribution of the scores plus ungraded count
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    --           (NULL = all departments)
    -- Rules   : R3 (reg_util_pkg.seats_left),
    --           R6 (reg_util_pkg.letter_grade)
    -- ===========================================
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL)
    IS
        -- outer cursor: explicit OPEN / FETCH / CLOSE
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department
            FROM   courses
            WHERE  p_department IS NULL
            OR     department = p_department
            ORDER  BY department, course_code;

        -- inner cursor with a parameter
        CURSOR c_enrollments (p_course_id NUMBER) IS
            SELECT score
            FROM   enrollments
            WHERE  course_id = p_course_id;

        r_course  c_courses%ROWTYPE;
        v_courses PLS_INTEGER := 0;
        v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
        v_d PLS_INTEGER; v_f PLS_INTEGER; v_ungraded PLS_INTEGER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'ALL DEPARTMENTS'));
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Department', 20) || RPAD('Seats', 7)
                             || RPAD('A', 4) || RPAD('B', 4) || RPAD('C', 4)
                             || RPAD('D', 4) || RPAD('F', 4) || 'Ungraded');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO r_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            FOR r_enr IN c_enrollments(r_course.course_id) LOOP
                CASE reg_util_pkg.letter_grade(r_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE          v_ungraded := v_ungraded + 1;   -- NULL score
                END CASE;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(RPAD(r_course.course_code, 9)
                || RPAD(r_course.department, 20)
                || RPAD(NVL(TO_CHAR(reg_util_pkg.seats_left(r_course.course_id)), '-'), 7)
                || RPAD(v_a, 4) || RPAD(v_b, 4) || RPAD(v_c, 4)
                || RPAD(v_d, 4) || RPAD(v_f, 4) || v_ungraded);

            v_courses := v_courses + 1;
        END LOOP;
        CLOSE c_courses;

        IF v_courses = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No courses found for department ' || p_department);
        END IF;
    END course_report;


    -- ===========================================
    -- PROCEDURE: audit_report
    -- Purpose : prints, per enrollment, every change recorded in
    --           ENROLLMENT_AUDIT since p_since (in the order they
    --           happened), then the number of inserts, updates and
    --           deletes reported
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    --           (default: since midnight today)
    -- Rules   : R7 (reads the audit trail)
    -- ===========================================
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))
    IS
        -- outer cursor: explicit OPEN / FETCH / CLOSE over the
        -- distinct enrollments that have audit rows since p_since
        CURSOR c_enrollments IS
            SELECT a.enrollment_id, a.student_id, c.course_code
            FROM  (SELECT DISTINCT enrollment_id, student_id, course_id
                   FROM   enrollment_audit
                   WHERE  changed_at >= p_since) a
            LEFT JOIN courses c ON c.course_id = a.course_id
            ORDER  BY a.enrollment_id;

        -- inner cursor with a parameter: the audit rows of one
        -- enrollment, oldest first
        CURSOR c_changes (p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            FROM   enrollment_audit
            WHERE  enrollment_id = p_enrollment_id
            AND    changed_at   >= p_since
            ORDER  BY changed_at, audit_id;

        r_enr      c_enrollments%ROWTYPE;
        v_inserts  PLS_INTEGER := 0;
        v_updates  PLS_INTEGER := 0;
        v_deletes  PLS_INTEGER := 0;
        v_enr_seen PLS_INTEGER := 0;

        -- 'old -> new', with '-' for NULL
        FUNCTION change_text (p_old IN VARCHAR2, p_new IN VARCHAR2) RETURN VARCHAR2 IS
        BEGIN
            RETURN NVL(p_old, '-') || ' -> ' || NVL(p_new, '-');
        END change_text;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 78, '='));

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO r_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            v_enr_seen := v_enr_seen + 1;
            DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_enr.enrollment_id
                                 || ' | ' || reg_util_pkg.student_name(r_enr.student_id)
                                 || ' | ' || NVL(r_enr.course_code, 'unknown course'));

            FOR r_chg IN c_changes(r_enr.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r_chg.action
                    || ' | status ' || change_text(r_chg.old_status, r_chg.new_status)
                    || ' | score '  || change_text(TO_CHAR(r_chg.old_score),
                                                   TO_CHAR(r_chg.new_score))
                    || ' | grade '  || change_text(r_chg.old_grade, r_chg.new_grade)
                    || ' | by ' || r_chg.changed_by
                    || ' at ' || TO_CHAR(r_chg.changed_at, 'HH24:MI:SS'));

                CASE r_chg.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        IF v_enr_seen = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No audit rows since '
                                 || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        END IF;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 78, '-'));
        DBMS_OUTPUT.PUT_LINE('Enrollments: ' || v_enr_seen
                             || ' | Inserts: ' || v_inserts
                             || ' | Updates: ' || v_updates
                             || ' | Deletes: ' || v_deletes);
    END audit_report;
END report_pkg;
/

-- ------------------------------------------------------------
-- Proof 1: report_pkg (spec and body) VALID, and the triggers
-- and packages it depends on are still VALID
-- ------------------------------------------------------------
COLUMN object_name FORMAT A30
COLUMN object_type FORMAT A14
COLUMN status      FORMAT A8
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('PACKAGE', 'PACKAGE BODY', 'TRIGGER')
ORDER  BY object_type, object_name;

-- ------------------------------------------------------------
-- Proof 2: the Assignment 5 routines still work
-- ------------------------------------------------------------
SELECT student_id,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(student_id)) AS tuition
FROM   students
WHERE  student_id IN (1001, 1010)
ORDER  BY student_id;

-- ------------------------------------------------------------
-- Proof 3: audit_report on some changes made with plain SQL,
-- then undone with ROLLBACK
-- ------------------------------------------------------------
DECLARE
    v_id enrollments.enrollment_id%TYPE;
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_id;

    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;
    UPDATE enrollments SET score = score WHERE enrollment_id = 16;   -- 78.5: grade B -> C
    UPDATE students    SET status = 'Suspended' WHERE student_id = 1049;
    DELETE FROM enrollments WHERE enrollment_id = v_id;

    report_pkg.audit_report;   -- default: since midnight today
END;
/

ROLLBACK;

-- After the ROLLBACK the audit rows are gone as well
BEGIN
    report_pkg.audit_report;
END;
/
