-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 2: reg_util_pkg - shared functions and overloading
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN name_by_id    FORMAT A20
COLUMN name_by_parts FORMAT A20
COLUMN course_code   FORMAT A10
COLUMN grade         FORMAT A5
COLUMN tuition_text  FORMAT A16
COLUMN unknown_name  FORMAT A16
COLUMN null_grade    FORMAT A10
COLUMN zero_rwf      FORMAT A10

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions used by
--           registrar_pkg and report_pkg (R3, R5, R6, R10)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : IRABIZI Yannick Noah | ID: 20252SEN113
-- ===========================================
-- How Oracle chooses an overloaded version:
--   student_name and seats_left exist twice with the same name.
--   When the call is compiled, Oracle looks at the NUMBER, ORDER
--   and DATA TYPE FAMILY of the actual arguments and picks the one
--   version whose formal parameters match:
--     student_name(1001)              -> version 1 (one NUMBER)
--     student_name('alice', 'johnson') -> version 2 (two VARCHAR2)
--     seats_left(103)                 -> version 1 (NUMBER)
--     seats_left('CS202')             -> version 2 (VARCHAR2)
--   Two versions that both take a single NUMBER parameter would
--   not work: their signatures are identical (only the parameter
--   name or return type would differ), so Oracle cannot tell from
--   the call which one is meant. The call fails with PLS-00307
--   "too many declarations of ... match this call".
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg
IS
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

    FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;

    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;

    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg
IS
    -- private: currency label of R10, only needed by format_rwf
    c_currency CONSTANT VARCHAR2(3) := 'RWF';

    -- ===========================================
    -- FUNCTION: letter_grade
    -- Purpose : converts a score to a letter grade
    -- Params  : p_score IN NUMBER
    -- Returns : 'A'..'F', or NULL when p_score is NULL
    -- Rules   : R6
    -- ===========================================
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE
                   WHEN p_score IS NULL                          THEN NULL
                   WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
                   WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
                   WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
                   WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
                   ELSE 'F'
               END;
    END letter_grade;

    -- ===========================================
    -- FUNCTION: round_score
    -- Purpose : rounds a score to the nearest step (0.5)
    --           e.g. 87.3 -> 87.5, 87.2 -> 87.0
    -- Params  : p_score IN NUMBER
    -- Returns : the rounded score, NULL for NULL
    -- Rules   : R5
    -- ===========================================
    FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER
    IS
    BEGIN
        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    -- ===========================================
    -- FUNCTION: student_name (version 2)
    -- Purpose : builds a name from its two parts, trimmed and in
    --           proper case ('  aLICE ', 'johnson' -> 'Alice Johnson')
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Returns : VARCHAR2
    -- Rules   : none (helper for messages)
    -- ===========================================
    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2
    IS
    BEGIN
        RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' '
                    || INITCAP(TRIM(p_last_name)));
    END student_name;

    -- ===========================================
    -- FUNCTION: student_name (version 1)
    -- Purpose : full name of a student found by ID
    -- Params  : p_student_id IN NUMBER
    -- Returns : 'First Last', or 'Unknown student' if the ID does
    --           not exist
    -- Rules   : none (helper for messages)
    -- ===========================================
    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2
    IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO   v_first, v_last
        FROM   students
        WHERE  student_id = p_student_id;

        RETURN student_name(v_first, v_last);   -- reuse version 2
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ===========================================
    -- FUNCTION: seats_left (version 1)
    -- Purpose : free seats in a course
    -- Params  : p_course_id IN NUMBER
    -- Returns : max_students - Active enrollments,
    --           NULL if the course does not exist
    -- Rules   : R3
    -- ===========================================
    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER
    IS
        v_max    courses.max_students%TYPE;
        v_active NUMBER;
    BEGIN
        SELECT max_students
        INTO   v_max
        FROM   courses
        WHERE  course_id = p_course_id;

        SELECT COUNT(*)
        INTO   v_active
        FROM   enrollments
        WHERE  course_id = p_course_id
        AND    status    = reg_constants_pkg.c_status_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ===========================================
    -- FUNCTION: seats_left (version 2)
    -- Purpose : free seats in a course found by its code
    -- Params  : p_course_code IN VARCHAR2 (e.g. 'CS202')
    -- Returns : same as version 1, NULL if the code does not exist
    -- Rules   : R3 (calculation stays in version 1)
    -- ===========================================
    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO   v_course_id
        FROM   courses
        WHERE  course_code = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);   -- call version 1
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ===========================================
    -- FUNCTION: format_rwf
    -- Purpose : formats an amount as Rwandan francs
    --           (1500000 -> 'RWF 1,500,000')
    -- Params  : p_amount IN NUMBER
    -- Returns : VARCHAR2, NULL for NULL
    -- Rules   : R10 (display of tuition)
    -- ===========================================
    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2
    IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN c_currency || ' ' || TO_CHAR(p_amount, 'FM999,999,999,990');
    END format_rwf;
END reg_util_pkg;
/

-- ------------------------------------------------------------
-- Proof: every function is called inside one SELECT on real rows
-- (only possible because none of them changes data)
-- ------------------------------------------------------------
SELECT e.enrollment_id,
       reg_util_pkg.student_name(e.student_id)              AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                    AS rounded,
       reg_util_pkg.letter_grade(e.score)                   AS grade,
       reg_util_pkg.seats_left(c.course_id)                 AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)               AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)          AS tuition_text
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.student_id BETWEEN 1001 AND 1005
ORDER  BY e.enrollment_id;

-- Edge cases: unknown IDs, NULL score, messy name, rounding
SELECT reg_util_pkg.student_name(9999)                 AS unknown_name,
       reg_util_pkg.student_name('  aLICE ', 'joHNSON') AS clean_name,
       reg_util_pkg.seats_left(999)                    AS seats_999,
       reg_util_pkg.seats_left('XX999')                AS seats_xx999,
       reg_util_pkg.letter_grade(NULL)                 AS null_grade,
       reg_util_pkg.round_score(87.3)                  AS r_87_3,
       reg_util_pkg.round_score(87.2)                  AS r_87_2,
       reg_util_pkg.format_rwf(0)                      AS zero_rwf,
       reg_util_pkg.format_rwf(1500000)                AS rwf_1_5m
FROM   dual;