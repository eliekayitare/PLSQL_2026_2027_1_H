-- =====================================================================
-- Assignment 4 - Registrar Module
-- Script  : 04_batch_and_reports.sql   (Phase 3 - cursors)
-- Purpose : pr_recalculate_all_gpas (batch, cursor FOR loop) and
--           pr_course_report (explicit outer cursor + parameterised
--           inner cursor), followed by the demonstration calls.
-- Note    : the demonstration blocks below are "the calling program"
--           (R9). They ROLLBACK after each batch call so that the data
--           stays exactly as in the starter script and Phase 4 gives the
--           same results (e.g. GPA of student 1001: 3.80 -> 3.57).
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET AUTOCOMMIT OFF
SET LINESIZE 200
SET PAGESIZE 100

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student that has at
--           least p_min_graded graded courses, by calling
--           pr_recalculate_gpa inside a cursor FOR loop, and counts how
--           many GPAs changed and how many stayed the same.
-- Params  : p_min_graded IN  NUMBER DEFAULT 1   minimum graded courses
--           p_changed    OUT NUMBER   GPAs that changed
--           p_unchanged  OUT NUMBER   GPAs that stayed the same
--           (Students below the minimum are skipped, not counted.)
-- Returns : n/a (procedure)
-- Rules   : R7 (through pr_recalculate_gpa), R8 (log written by
--           pr_recalculate_gpa), R9 (no COMMIT / ROLLBACK)
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    CURSOR c_students IS
        SELECT s.student_id,
               (SELECT COUNT(*)
                FROM   enrollments e
                WHERE  e.student_id = s.student_id
                AND    e.score IS NOT NULL) AS graded_courses
        FROM   students s
        WHERE  s.status = 'Active'
        ORDER  BY s.student_id;

    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r_student IN c_students LOOP
        IF r_student.graded_courses >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old, v_new);

            IF NVL(v_new, -1) <> NVL(v_old, -1) THEN
                p_changed   := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/
SHOW ERRORS

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report as a table (one row per course: code, name,
--           instructor, seats left, enrollments, number graded, average
--           score, grade distribution A-F) and a TOTAL row for the
--           department (or for all courses).
-- Params  : p_department IN courses.department%TYPE DEFAULT NULL
--           (NULL = all departments)
-- Returns : n/a (procedure) - output through DBMS_OUTPUT
-- Rules   : R3 (seats left via fn_seats_left), R6 (grade of each score
--           via fn_letter_grade). Read-only (R9).
-- Note    : names are cleaned with REGEXP_REPLACE because some values in
--           the starter data contain a hidden line break (e.g. 'Dr.' +
--           new line + 'Brown'), which would break the table rows.
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
)
IS
    -- outer cursor: the courses of the department (or all of them)
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department
        FROM   courses
        WHERE  p_department IS NULL
           OR  department = p_department
        ORDER  BY department, course_code;

    -- inner cursor with a parameter: the enrollments of ONE course
    CURSOR c_enroll (p_course_id courses.course_id%TYPE) IS
        SELECT enrollment_id, score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    r_course c_courses%ROWTYPE;

    -- per-course counters
    v_enrolled NUMBER;
    v_graded   NUMBER;
    v_sum      NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

    -- department totals
    t_courses  NUMBER := 0;
    t_enrolled NUMBER := 0;
    t_graded   NUMBER := 0;
    t_sum      NUMBER := 0;
    t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0;
    t_d NUMBER := 0; t_f NUMBER := 0;

    v_title VARCHAR2(60);
    c_line  CONSTANT VARCHAR2(109) := RPAD('-', 109, '-');

    FUNCTION avg_text (p_sum IN NUMBER, p_count IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_count = 0 THEN
            RETURN 'n/a';
        END IF;
        RETURN TO_CHAR(ROUND(p_sum / p_count, 2), 'FM990.00');
    END avg_text;

    -- one table row: text columns left-aligned, numbers right-aligned
    FUNCTION fmt_row (p_code IN VARCHAR2, p_name IN VARCHAR2, p_instr IN VARCHAR2,
                      p_seats IN VARCHAR2, p_enr IN VARCHAR2, p_graded IN VARCHAR2,
                      p_avg IN VARCHAR2, p_a IN VARCHAR2, p_b IN VARCHAR2,
                      p_c IN VARCHAR2, p_d IN VARCHAR2, p_f IN VARCHAR2)
        RETURN VARCHAR2 IS
    BEGIN
        -- NVL(..., ' '): Oracle treats '' as NULL and LPAD/RPAD of NULL gives NULL,
        -- which would shift the columns of rows with blank cells (the TOTAL row)
        RETURN RPAD(SUBSTR(NVL(p_code,  ' '), 1, 8), 8)   || '  '
            || RPAD(SUBSTR(NVL(p_name,  ' '), 1, 28), 28) || '  '
            || RPAD(SUBSTR(NVL(p_instr, ' '), 1, 12), 12) || '  '
            || LPAD(NVL(p_seats,  ' '), 5) || '  ' || LPAD(NVL(p_enr, ' '), 5) || '  '
            || LPAD(NVL(p_graded, ' '), 6) || '  ' || LPAD(NVL(p_avg, ' '), 7) || '  '
            || LPAD(NVL(p_a, ' '), 3) || '  ' || LPAD(NVL(p_b, ' '), 3) || '  '
            || LPAD(NVL(p_c, ' '), 3) || '  ' || LPAD(NVL(p_d, ' '), 3) || '  '
            || LPAD(NVL(p_f, ' '), 3);
    END fmt_row;
BEGIN
    v_title := NVL(p_department, 'ALL DEPARTMENTS');
    DBMS_OUTPUT.PUT_LINE('=== COURSE REPORT: ' || v_title || ' ===');
    DBMS_OUTPUT.PUT_LINE(c_line);
    DBMS_OUTPUT.PUT_LINE(fmt_row('Code', 'Course name', 'Instructor', 'Seats', 'Enrol',
                                 'Graded', 'Average', 'A', 'B', 'C', 'D', 'F'));
    DBMS_OUTPUT.PUT_LINE(c_line);

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO r_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_enrolled := 0; v_graded := 0; v_sum := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        FOR r_enr IN c_enroll(r_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;

            IF r_enr.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum    := v_sum + r_enr.score;

                CASE fn_letter_grade(r_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(fmt_row(
            r_course.course_code,
            TRIM(REGEXP_REPLACE(r_course.course_name, '\s+', ' ')),
            TRIM(REGEXP_REPLACE(r_course.instructor,  '\s+', ' ')),
            TO_CHAR(fn_seats_left(r_course.course_id)), TO_CHAR(v_enrolled),
            TO_CHAR(v_graded), avg_text(v_sum, v_graded),
            TO_CHAR(v_a), TO_CHAR(v_b), TO_CHAR(v_c), TO_CHAR(v_d), TO_CHAR(v_f)));

        t_courses  := t_courses  + 1;
        t_enrolled := t_enrolled + v_enrolled;
        t_graded   := t_graded   + v_graded;
        t_sum      := t_sum      + v_sum;
        t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
        t_d := t_d + v_d; t_f := t_f + v_f;
    END LOOP;
    CLOSE c_courses;

    IF t_courses = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || v_title);
        DBMS_OUTPUT.PUT_LINE(c_line);
    ELSE
        DBMS_OUTPUT.PUT_LINE(c_line);
        DBMS_OUTPUT.PUT_LINE(fmt_row('TOTAL', t_courses || ' course(s)', '', '',
                                     TO_CHAR(t_enrolled), TO_CHAR(t_graded),
                                     avg_text(t_sum, t_graded),
                                     TO_CHAR(t_a), TO_CHAR(t_b), TO_CHAR(t_c),
                                     TO_CHAR(t_d), TO_CHAR(t_f)));
        DBMS_OUTPUT.PUT_LINE(c_line);
    END IF;
END pr_course_report;
/
SHOW ERRORS

-- ---------------------------------------------------------------------
-- Demonstration 3.1 - pr_recalculate_all_gpas
-- p_min_graded has a default, but the OUT parameters come after it, so a
-- purely positional call must still supply a value. To USE the default
-- we skip it with named notation.
-- ---------------------------------------------------------------------
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
    v_gpa_1001  students.gpa%TYPE;
BEGIN
    SELECT gpa INTO v_gpa_1001 FROM students WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('GPA of 1001 before          : ' || TO_CHAR(v_gpa_1001, 'FM0.00'));

    -- (1) default p_min_graded (= 1): only the OUT parameters are named
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Run 1 (default, min 1)      : changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);

    SELECT gpa INTO v_gpa_1001 FROM students WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('GPA of 1001 after run 1     : ' || TO_CHAR(v_gpa_1001, 'FM0.00'));

    ROLLBACK;   -- R9: the caller undoes the demo, the data is as before

    -- (2) named notation with p_min_graded => 3
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Run 2 (named, min 3)        : changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);

    SELECT gpa INTO v_gpa_1001 FROM students WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('GPA of 1001 after run 2     : ' || TO_CHAR(v_gpa_1001, 'FM0.00')
                         || '  (1001 has only 3 graded courses)');

    ROLLBACK;

    SELECT gpa INTO v_gpa_1001 FROM students WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('GPA of 1001 after ROLLBACK  : ' || TO_CHAR(v_gpa_1001, 'FM0.00'));
END;
/

-- Proof that the demo left no trace
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;

-- ---------------------------------------------------------------------
-- Demonstration 3.2 - pr_course_report (read-only, no rollback needed)
-- ---------------------------------------------------------------------
-- positional notation
BEGIN
    pr_course_report('Computer Science');
END;
/

-- named notation
BEGIN
    pr_course_report(p_department => 'English');
END;
/

-- no argument: all departments
BEGIN
    pr_course_report;
END;
/

-- ---------------------------------------------------------------------
-- Demonstration 3.3 - the same report as a normal SQL table (grid)
-- A procedure can only print text lines (DBMS_OUTPUT); this query gives
-- the same figures as a real result table in the Query Result tab.
-- ---------------------------------------------------------------------
COLUMN course_name FORMAT A30
COLUMN instructor FORMAT A14
SELECT c.course_code,
       c.course_name,
       REGEXP_REPLACE(c.instructor, '\s+', ' ')                        AS instructor,
       fn_seats_left(c.course_id)                                      AS seats_left,
       COUNT(e.enrollment_id)                                          AS enrollments,
       COUNT(e.score)                                                  AS graded,
       ROUND(AVG(e.score), 2)                                          AS average,
       SUM(CASE WHEN fn_letter_grade(e.score) = 'A' THEN 1 ELSE 0 END) AS a_count,
       SUM(CASE WHEN fn_letter_grade(e.score) = 'B' THEN 1 ELSE 0 END) AS b_count,
       SUM(CASE WHEN fn_letter_grade(e.score) = 'C' THEN 1 ELSE 0 END) AS c_count,
       SUM(CASE WHEN fn_letter_grade(e.score) = 'D' THEN 1 ELSE 0 END) AS d_count,
       SUM(CASE WHEN fn_letter_grade(e.score) = 'F' THEN 1 ELSE 0 END) AS f_count
FROM   courses c
       LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP  BY c.course_id, c.course_code, c.course_name, c.instructor, c.department
ORDER  BY c.department, c.course_code;