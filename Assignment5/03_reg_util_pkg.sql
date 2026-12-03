-- =====================================================================
-- FILE    : 03_reg_util_pkg.sql                  (Phase 2)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions (R5, R6, R3, R10).
--           None of them changes data, so all can be used in SELECT.
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
--
-- OVERLOADING - how Oracle chooses the version:
--   Oracle resolves an overloaded call at compile time by comparing the
--   actual parameters with each version's formal parameters: their
--   NUMBER, their order and their DATA TYPE FAMILY (or their names, with
--   named notation).
--   * student_name(1001)              -> 1 NUMBER parameter    -> version 1
--   * student_name('alice','johnson') -> 2 VARCHAR2 parameters -> version 2
--   * seats_left(103)                 -> NUMBER                -> version 1
--   * seats_left('CS202')             -> VARCHAR2              -> version 2
--   Two versions that both take a single NUMBER parameter (even with
--   different parameter names or return types) would have the same
--   signature, so a call such as seats_left(103) could match both.
--   Oracle cannot pick one and the call fails with PLS-00307 ("too many
--   declarations of ... match this call"). Return type alone is never
--   used to tell versions apart.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE reg_util_pkg IS

    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

    FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;

    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left   (p_course_id   IN NUMBER)   RETURN NUMBER;

    FUNCTION seats_left   (p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf   (p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- private: text returned when a student id does not exist
    c_unknown_student CONSTANT VARCHAR2(30) := 'Unknown student';

    -- -----------------------------------------------------------------
    -- letter_grade
    -- Purpose : convert a score to its letter grade
    -- Params  : p_score IN NUMBER
    -- Rules   : R6 (boundaries from reg_constants_pkg); NULL -> NULL
    -- -----------------------------------------------------------------
    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE
                   WHEN p_score IS NULL                           THEN NULL
                   WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN reg_constants_pkg.c_letter_a
                   WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN reg_constants_pkg.c_letter_b
                   WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN reg_constants_pkg.c_letter_c
                   WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN reg_constants_pkg.c_letter_d
                   ELSE reg_constants_pkg.c_letter_f
               END;
    END letter_grade;

    -- -----------------------------------------------------------------
    -- round_score
    -- Purpose : round a score to the nearest step (0.5)
    -- Params  : p_score IN NUMBER
    -- Rules   : R5; NULL -> NULL
    -- -----------------------------------------------------------------
    FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    -- -----------------------------------------------------------------
    -- student_name (version 2)
    -- Purpose : build "First Last" from two parts, trimmed, proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Rules   : none (formatting helper)
    -- -----------------------------------------------------------------
    FUNCTION student_name (p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' ||
                    INITCAP(TRIM(p_last_name)));
    END student_name;

    -- -----------------------------------------------------------------
    -- student_name (version 1)
    -- Purpose : full name of a student by id
    -- Params  : p_student_id IN NUMBER
    -- Rules   : returns 'Unknown student' if the id does not exist;
    --           reuses version 2 for the formatting
    -- -----------------------------------------------------------------
    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
          INTO v_first, v_last
          FROM students
         WHERE student_id = p_student_id;

        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN c_unknown_student;
    END student_name;

    -- -----------------------------------------------------------------
    -- seats_left (version 1)
    -- Purpose : max_students minus Active enrollments of a course
    -- Params  : p_course_id IN NUMBER
    -- Rules   : R3; NULL if the course does not exist
    -- -----------------------------------------------------------------
    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
        v_max    courses.max_students%TYPE;
        v_active PLS_INTEGER;
    BEGIN
        SELECT max_students
          INTO v_max
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_active
          FROM enrollments
         WHERE course_id = p_course_id
           AND status    = reg_constants_pkg.c_enrollment_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -----------------------------------------------------------------
    -- seats_left (version 2)
    -- Purpose : same as version 1, course found by its code
    -- Params  : p_course_code IN VARCHAR2 (case-insensitive, trimmed)
    -- Rules   : R3; calls version 1 (no duplicated calculation)
    -- -----------------------------------------------------------------
    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -----------------------------------------------------------------
    -- format_rwf
    -- Purpose : format an amount as 'RWF 1,500,000'
    -- Params  : p_amount IN NUMBER
    -- Rules   : R10 currency label from reg_constants_pkg; NULL -> NULL
    -- -----------------------------------------------------------------
    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN reg_constants_pkg.c_currency || ' ' ||
               TO_CHAR(ROUND(p_amount), 'FM999,999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/

-- Verify compilation
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_UTIL_PKG';

-- ---------------------------------------------------------------------
-- Proof: every function called inside one SELECT on real rows
-- ---------------------------------------------------------------------
SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)              AS name_v1,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                    AS rounded,
       reg_util_pkg.letter_grade(e.score)                   AS calc_grade,
       reg_util_pkg.seats_left(c.course_id)                 AS seats_v1,
       reg_util_pkg.seats_left(c.course_code)               AS seats_v2,
       reg_util_pkg.format_rwf(c.credits * 150000)          AS course_fee
  FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses  c ON c.course_id  = e.course_id
 WHERE e.student_id BETWEEN 1001 AND 1005
 ORDER BY e.enrollment_id;

-- Edge cases: unknown student / course, NULL score, messy name
SELECT reg_util_pkg.student_name(9999)            AS unknown_student,
       reg_util_pkg.student_name('  aLiCe ', 'JOHNSON ') AS cleaned_name,
       reg_util_pkg.seats_left(999)               AS no_course_id,
       reg_util_pkg.seats_left('XX999')           AS no_course_code,
       reg_util_pkg.letter_grade(NULL)            AS null_grade,
       reg_util_pkg.round_score(87.3)             AS r_87_3,
       reg_util_pkg.round_score(87.2)             AS r_87_2
  FROM dual;
