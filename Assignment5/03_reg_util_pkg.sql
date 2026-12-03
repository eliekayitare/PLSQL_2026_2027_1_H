
-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : Shared utility functions (R3, R5, R6)
-- Public  : letter_grade, round_score,
--           student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Cyuzuzo Nyayiha Arsene
-- ID      : 20251SEN176
-- ===========================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS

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
        p_last_name IN VARCHAR2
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

-- ===========================================
-- PACKAGE BODY : reg_util_pkg
-- ===========================================

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- Purpose: Convert a score to a letter grade.
    -- Parameter: p_score = student's score.
    -- Rule: R6.
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;


    -- Purpose: Round a score to the nearest 0.5.
    -- Parameter: p_score = original score.
    -- Rule: R5.
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(
            p_score / reg_constants_pkg.c_score_step
        ) * reg_constants_pkg.c_score_step;
    END round_score;


    -- Purpose: Format two name parts in proper case.
    -- Parameters: first name and last name.
    -- Rule: Name formatting utility.
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(
            INITCAP(LOWER(TRIM(p_first_name))) || ' ' ||
            INITCAP(LOWER(TRIM(p_last_name)))
        );
    END student_name;


    -- Purpose: Find a student's full name by ID.
    -- Parameter: p_student_id = student ID.
    -- Rule: Return Unknown student if not found.
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2 IS

        v_first_name students.first_name%TYPE;
        v_last_name  students.last_name%TYPE;

    BEGIN
        SELECT first_name, last_name
        INTO v_first_name, v_last_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN student_name(v_first_name, v_last_name);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;


    -- Purpose: Calculate available course seats.
    -- Parameter: p_course_id = course ID.
    -- Rule: R3, counting Active enrollments.
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER IS

        v_max_students courses.max_students%TYPE;
        v_enrolled NUMBER;

    BEGIN
        SELECT max_students
        INTO v_max_students
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        RETURN v_max_students - v_enrolled;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- Purpose: Find available seats using course code.
    -- Parameter: p_course_code = course code.
    -- Rule: R3; reuse the course-ID version.
    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER IS

        v_course_id courses.course_id%TYPE;

    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(TRIM(course_code)) =
              UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- Purpose: Format a monetary amount in RWF.
    -- Parameter: p_amount = amount to format.
    -- Rule: Display currency with thousands separators.
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' ||
            TO_CHAR(
                p_amount,
                'FM999G999G999G999G990',
                'NLS_NUMERIC_CHARACTERS = ''.,'''
            );
    END format_rwf;

    -- OVERLOADING EXPLANATION:
    -- Oracle selects the correct function version
    -- using the number and data types of arguments.
    --
    -- student_name(NUMBER) uses the student ID.
    -- student_name(VARCHAR2, VARCHAR2) uses two names.
    --
    -- seats_left(NUMBER) uses a course ID.
    -- seats_left(VARCHAR2) uses a course code.
    --
    -- Two versions with the same name and one NUMBER
    -- parameter each would have identical signatures.
    -- Oracle could not distinguish them by parameter
    -- names alone, so that overloading is not allowed.

END reg_util_pkg;
/


-- Phase 2: Test all seven public functions

SELECT
    s.student_id,

    reg_util_pkg.letter_grade(87.3)
        AS letter_grade,

    reg_util_pkg.round_score(87.3)
        AS rounded_score,

    reg_util_pkg.student_name(s.student_id)
        AS name_by_id,

    reg_util_pkg.student_name(
        s.first_name,
        s.last_name
    ) AS name_by_parts,

    reg_util_pkg.seats_left(c.course_id)
        AS seats_by_id,

    reg_util_pkg.seats_left(c.course_code)
        AS seats_by_code,

    reg_util_pkg.format_rwf(
        c.credits * 150000
    ) AS course_tuition

FROM students s
CROSS JOIN courses c
WHERE s.student_id = 1001
  AND c.course_id = 103;

