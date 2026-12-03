-- ===========================================
-- PACKAGE: reg_util_pkg
-- Purpose: shared, read-only utility functions and
--          overloaded functions for Registrar Module 2.0.
-- Public:
--   letter_grade, round_score,
--   student_name (2 versions),
--   seats_left (2 versions), format_rwf
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

CREATE OR REPLACE PACKAGE reg_util_pkg IS

    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER;

    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2;

    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- R6: convert a score into A/B/C/D/F.
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_a THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_b THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_c THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_d THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;


    -- R5: nearest 0.5.
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
               * reg_constants_pkg.c_round_step;
    END round_score;


    -- Student ID overload.
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_name VARCHAR2(200);
    BEGIN
        SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN TRIM(v_name);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;


    -- First-name/last-name overload.
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name)) || ' ' ||
               INITCAP(TRIM(p_last_name));
    END student_name;


    -- Course ID overload.
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_max_students courses.max_students%TYPE;
        v_active_count NUMBER;
    BEGIN
        SELECT max_students
        INTO v_max_students
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_active_count
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_active_status;

        RETURN v_max_students - v_active_count;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- Course-code overload. It deliberately calls the ID overload instead of duplicating the calculation.
    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE course_code = p_course_code;

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- Format a whole-number RWF amount.
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN 'RWF ' ||
               TO_CHAR(
                   NVL(p_amount, 0),
                   'FM999G999G999G990'
               );
    END format_rwf;

END reg_util_pkg;
/

-- -------------------------------------------------
-- Overloading note: Oracle resolves overloaded calls by the number and datatypes of the parameters.

-- student_name(NUMBER) and student_name(VARCHAR2,VARCHAR2) are distinguishable because their signatures differ.
-- Two overloads that both accepted one NUMBER parameter would have identical signatures and Oracle could not distinguish them.
-- -------------------------------------------------

-- Required proof that every public function can be used inside SQL on real rows.
SELECT
    s.student_id,
    reg_util_pkg.letter_grade(e.score) AS letter_grade,
    reg_util_pkg.round_score(e.score) AS rounded_score,
    reg_util_pkg.student_name(s.student_id) AS name_by_id,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
    reg_util_pkg.seats_left(e.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.format_rwf(150000) AS formatted_amount
FROM students s
JOIN enrollments e
    ON e.student_id = s.student_id
JOIN courses c
    ON c.course_id = e.course_id
WHERE s.student_id = 1001
  AND e.enrollment_id = (
      SELECT MIN(e2.enrollment_id)
      FROM enrollments e2
      WHERE e2.student_id = 1001
  );
