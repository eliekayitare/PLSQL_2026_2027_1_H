-- =====================================================================
-- FILE    : 05_report_pkg.sql                    (Phase 4)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION  tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;

    FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript  (p_student_id IN NUMBER);

    PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);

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

END report_pkg;
/

-- Verify compilation
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REPORT_PKG';

-- ---------------------------------------------------------------------
-- 4.1 tuition_for_student in a SELECT, compared with the Phase 0 baseline
-- ---------------------------------------------------------------------
WITH baseline AS (
    SELECT s.student_id,
           NVL(SUM(c.credits), 0) * 150000 AS baseline_tuition
      FROM students s
      LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
      LEFT JOIN courses c     ON c.course_id  = e.course_id
     WHERE s.student_id BETWEEN 1001 AND 1010
     GROUP BY s.student_id
)
SELECT b.student_id,
       reg_util_pkg.student_name(b.student_id)                   AS full_name,
       b.baseline_tuition,
       report_pkg.tuition_for_student(b.student_id)              AS package_tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(b.student_id)) AS formatted,
       CASE WHEN b.baseline_tuition = report_pkg.tuition_for_student(b.student_id)
            THEN 'MATCH' ELSE 'DIFFERENT' END                    AS check_result
  FROM baseline b
 ORDER BY b.student_id;

-- ---------------------------------------------------------------------
-- 4.2 / 4.3 demos
-- ---------------------------------------------------------------------
BEGIN
    report_pkg.student_transcript(1001);
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.student_transcript(1010);
END;
/

-- Must agree with the Phase 0 grade distribution query
BEGIN
    report_pkg.course_report('Computer Science');
END;
/

BEGIN
    report_pkg.course_report;      -- all departments
END;
/
