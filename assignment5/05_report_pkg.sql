-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 4: report_pkg - reports and tuition
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN student_name FORMAT A20
COLUMN tuition_text FORMAT A16
COLUMN matches      FORMAT A7

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
--           (read-only, uses reg_util_pkg and reg_constants_pkg)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg
IS
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript (p_student_id IN NUMBER);

    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);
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
END report_pkg;
/

-- ------------------------------------------------------------
-- 4.1 tuition_for_student in a SELECT, compared with the
-- Phase 0 baseline (same calculation in plain SQL)
-- ------------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name             AS student_name,
       b.baseline_tuition,
       report_pkg.tuition_for_student(s.student_id)   AS package_tuition,
       reg_util_pkg.format_rwf(
           report_pkg.tuition_for_student(s.student_id)) AS tuition_text,
       CASE WHEN b.baseline_tuition
                 = report_pkg.tuition_for_student(s.student_id)
            THEN 'YES' ELSE 'NO' END                    AS matches
FROM   students s
JOIN  (SELECT s2.student_id,
              NVL(SUM(c.credits), 0) * 150000 AS baseline_tuition
       FROM   students s2
       LEFT JOIN enrollments e
              ON  e.student_id = s2.student_id
              AND e.status     = 'Active'
       LEFT JOIN courses c
              ON  c.course_id  = e.course_id
       GROUP  BY s2.student_id) b
       ON b.student_id = s.student_id
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- ------------------------------------------------------------
-- 4.2 transcripts: a full one, 1010, and an unknown student
-- ------------------------------------------------------------
BEGIN
    report_pkg.student_transcript(1001);
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.student_transcript(1010);
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.student_transcript(9999);
END;
/

-- ------------------------------------------------------------
-- 4.3 course report: Computer Science (compare with the Phase 0
-- grade distribution query), then all departments
-- ------------------------------------------------------------
BEGIN
    report_pkg.course_report('Computer Science');
END;
/

BEGIN
    report_pkg.course_report;
END;
/