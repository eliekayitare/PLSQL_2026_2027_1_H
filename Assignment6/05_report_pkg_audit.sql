-- =====================================================================
-- FILE    : 05_report_pkg_audit.sql              (Assignment 6 - Phase 4)
-- Purpose : re-create report_pkg from Assignment 5 with the new
--           procedure audit_report added
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript, course report and
--           the ENROLLMENT_AUDIT report (Assignment 6, R7)
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION  tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;

    FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript  (p_student_id IN NUMBER);

    PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);

    PROCEDURE audit_report        (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- -----------------------------------------------------------------
    -- active_credits  (PRIVATE)
    -- Purpose : total credits of a student's Active enrollments
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R10 (counted over Active enrollments); 0 if none
    -- -----------------------------------------------------------------
    FUNCTION active_credits (p_student_id IN NUMBER) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND e.status     = reg_constants_pkg.c_enrollment_active;
        RETURN v_credits;
    END active_credits;

    -- -----------------------------------------------------------------
    -- tuition_for_credits  (PUBLIC)
    -- Purpose : tuition for a number of credits
    -- Params  : p_credits IN NUMBER
    -- Rules   : R10 rate from reg_constants_pkg; NULL -> NULL
    -- -----------------------------------------------------------------
    FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_credits IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- -----------------------------------------------------------------
    -- tuition_for_student  (PUBLIC)
    -- Purpose : tuition of one student
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R10; calls tuition_for_credits; 0 when the student has no
    --           Active enrollment, NULL when the student does not exist
    -- -----------------------------------------------------------------
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
        v_exists PLS_INTEGER;
    BEGIN
        SELECT COUNT(*) INTO v_exists
          FROM students
         WHERE student_id = p_student_id;

        IF v_exists = 0 THEN
            RETURN NULL;
        END IF;

        RETURN tuition_for_credits(active_credits(p_student_id));
    END tuition_for_student;

    -- -----------------------------------------------------------------
    -- student_transcript  (PUBLIC)
    -- Purpose : print one line per course, then GPA, credits, tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : cursor FOR loop; grade from reg_util_pkg.letter_grade (R6);
    --           tuition from tuition_for_student (R10) formatted as RWF
    -- -----------------------------------------------------------------
    PROCEDURE student_transcript (p_student_id IN NUMBER) IS
        CURSOR c_enrollments IS
            SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM enrollments e
              JOIN courses c ON c.course_id = e.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code;

        v_gpa     students.gpa%TYPE;
        v_courses PLS_INTEGER := 0;
    BEGIN
        BEGIN
            SELECT gpa INTO v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id)
                             || ' (' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Course', 32) || RPAD('Cr', 4)
                             || RPAD('Score', 12) || 'Grade');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 62, '-'));

        FOR r IN c_enrollments LOOP
            v_courses := v_courses + 1;
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.course_code, 9) ||
                RPAD(SUBSTR(r.course_name, 1, 30), 32) ||
                RPAD(r.credits, 4) ||
                RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12) ||
                NVL(reg_util_pkg.letter_grade(r.score), '-') ||
                CASE WHEN r.status <> reg_constants_pkg.c_enrollment_active
                     THEN '  [' || r.status || ']' END);
        END LOOP;

        IF v_courses = 0 THEN
            DBMS_OUTPUT.PUT_LINE('(no enrollments)');
        END IF;

        DBMS_OUTPUT.PUT_LINE(RPAD('-', 62, '-'));
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
        DBMS_OUTPUT.PUT_LINE('Total credits : ' || active_credits(p_student_id));
        DBMS_OUTPUT.PUT_LINE('Tuition       : '
                             || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    END student_transcript;

    -- -----------------------------------------------------------------
    -- course_report  (PUBLIC)
    -- Purpose : seats left and grade distribution of each course
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
    -- Rules   : explicit outer cursor (OPEN/FETCH/CLOSE) over courses,
    --           inner cursor with a parameter over enrollments;
    --           seats from reg_util_pkg.seats_left (R3),
    --           letters from reg_util_pkg.letter_grade (R6)
    -- -----------------------------------------------------------------
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department
              FROM courses
             WHERE p_department IS NULL
                OR UPPER(department) = UPPER(TRIM(p_department))
             ORDER BY department, course_code;

        CURSOR c_scores (cp_course_id NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = cp_course_id;

        v_course   c_courses%ROWTYPE;
        v_a        PLS_INTEGER;
        v_b        PLS_INTEGER;
        v_c        PLS_INTEGER;
        v_d        PLS_INTEGER;
        v_f        PLS_INTEGER;
        v_ungraded PLS_INTEGER;
        v_found    PLS_INTEGER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Course', 30) || RPAD('Seats', 7)
                             || 'A  B  C  D  F  Ungraded');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;
            v_found := v_found + 1;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            FOR e IN c_scores(v_course.course_id) LOOP
                CASE reg_util_pkg.letter_grade(e.score)
                    WHEN reg_constants_pkg.c_letter_a THEN v_a := v_a + 1;
                    WHEN reg_constants_pkg.c_letter_b THEN v_b := v_b + 1;
                    WHEN reg_constants_pkg.c_letter_c THEN v_c := v_c + 1;
                    WHEN reg_constants_pkg.c_letter_d THEN v_d := v_d + 1;
                    WHEN reg_constants_pkg.c_letter_f THEN v_f := v_f + 1;
                    ELSE v_ungraded := v_ungraded + 1;     -- NULL score
                END CASE;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 9) ||
                RPAD(SUBSTR(v_course.course_name, 1, 28), 30) ||
                RPAD(NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), '-'), 7) ||
                RPAD(v_a, 3) || RPAD(v_b, 3) || RPAD(v_c, 3) ||
                RPAD(v_d, 3) || RPAD(v_f, 3) || v_ungraded);
        END LOOP;
        CLOSE c_courses;

        IF v_found = 0 THEN
            DBMS_OUTPUT.PUT_LINE('(no courses found for this department)');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;
            RAISE;
    END course_report;

    -- -----------------------------------------------------------------
    -- course_code_of  (PRIVATE)
    -- Purpose : course code for an id ('?' if the course is gone)
    -- Params  : p_course_id IN NUMBER
    -- -----------------------------------------------------------------
    FUNCTION course_code_of (p_course_id IN NUMBER) RETURN VARCHAR2 IS
        v_code courses.course_code%TYPE;
    BEGIN
        SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
        RETURN v_code;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN '?';
    END course_code_of;

    -- -----------------------------------------------------------------
    -- fmt_score  (PRIVATE)
    -- Purpose : score as text, '-' for NULL
    -- -----------------------------------------------------------------
    FUNCTION fmt_score (p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(TO_CHAR(p_score, 'FM990.0'), '-');
    END fmt_score;

    -- -----------------------------------------------------------------
    -- audit_report  (PUBLIC)
    -- Purpose : print the ENROLLMENT_AUDIT history since p_since
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    --           (default = since midnight today)
    -- Rules   : R7. Explicit outer cursor (OPEN/FETCH/CLOSE) over the
    --           distinct enrollments; inner cursor with parameter
    --           p_enrollment_id in a cursor FOR loop over their audit
    --           rows in time order; totals counted with CASE.
    -- -----------------------------------------------------------------
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enrollments IS
            SELECT enrollment_id,
                   MAX(student_id) AS student_id,
                   MAX(course_id)  AS course_id
              FROM enrollment_audit
             WHERE changed_at >= p_since
             GROUP BY enrollment_id
             ORDER BY enrollment_id;

        CURSOR c_changes (p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at   >= p_since
             ORDER BY changed_at, audit_id;

        v_enr      c_enrollments%ROWTYPE;
        v_inserts  PLS_INTEGER := 0;
        v_updates  PLS_INTEGER := 0;
        v_deletes  PLS_INTEGER := 0;
        v_line     VARCHAR2(400);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                                 || reg_util_pkg.student_name(v_enr.student_id) || ' | '
                                 || course_code_of(v_enr.course_id));

            FOR r IN c_changes(v_enr.enrollment_id) LOOP
                CASE r.action
                    WHEN trg_support_pkg.c_audit_insert THEN v_inserts := v_inserts + 1;
                    WHEN trg_support_pkg.c_audit_update THEN v_updates := v_updates + 1;
                    WHEN trg_support_pkg.c_audit_delete THEN v_deletes := v_deletes + 1;
                    ELSE NULL;
                END CASE;

                v_line := '   ' || r.action
                       || ' | score ' || fmt_score(r.old_score) || ' -> ' || fmt_score(r.new_score)
                       || ' | grade ' || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-');

                IF NVL(r.old_status, '-') <> NVL(r.new_status, '-') THEN
                    v_line := v_line || ' | status ' || NVL(r.old_status, '-')
                                     || ' -> ' || NVL(r.new_status, '-');
                END IF;

                v_line := v_line || ' | by ' || r.changed_by
                                 || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS');
                DBMS_OUTPUT.PUT_LINE(v_line);
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts || ' | Updates: ' || v_updates
                             || ' | Deletes: ' || v_deletes);
    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;
            RAISE;
    END audit_report;

END report_pkg;
/

-- Verify: spec and body VALID, nothing else became invalid
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('REPORT_PKG', 'REGISTRAR_PKG', 'REG_UTIL_PKG',
                       'REG_CONSTANTS_PKG', 'TRG_SUPPORT_PKG')
 ORDER BY object_name, object_type;

-- Quick check: Assignment 5 routines still work
SELECT student_id,
       report_pkg.tuition_for_student(student_id) AS tuition
  FROM students
 WHERE student_id IN (1001, 1010);

-- ---------------------------------------------------------------------
-- Demo inside a transaction that is rolled back:
-- one score change (enrollment 16, Henry Moore, CS101), then the report
-- ---------------------------------------------------------------------
DECLARE
    v_since TIMESTAMP := SYSTIMESTAMP;
BEGIN
    UPDATE enrollments SET score = score
     WHERE enrollment_id = (SELECT MIN(enrollment_id) FROM enrollments
                             WHERE student_id = 1008 AND score IS NOT NULL);
    report_pkg.audit_report(v_since);
END;
/
ROLLBACK;
