-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared SQL-callable helper functions
-- Public  : letter_grade, round_score, student_name (2 versions), seats_left (2 versions), format_rwf
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= 90 THEN
            RETURN 'A';
        ELSIF p_score >= 80 THEN
            RETURN 'B';
        ELSIF p_score >= 70 THEN
            RETURN 'C';
        ELSIF p_score >= 60 THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;

    FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;
        -- Round to nearest 0.5
        RETURN ROUND(p_score * 2) / 2;
    END round_score;

    FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_name VARCHAR2(100);
    BEGIN
        SELECT first_name || ' ' || last_name 
        INTO v_name
        FROM students 
        WHERE student_id = p_student_id;
        
        RETURN v_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    FUNCTION student_name (p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        -- Trim and put in proper case (First letter capital, rest lowercase)
        RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
    END student_name;

    FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER AS
        v_max    NUMBER;
        v_active NUMBER;
    BEGIN
        -- Get max students for the course
        SELECT max_students INTO v_max
        FROM courses
        WHERE course_id = p_course_id;

        -- Count active enrollments
        SELECT COUNT(*) INTO v_active
        FROM enrollments
        WHERE course_id = p_course_id AND status = 'Active';

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER AS
        v_course_id NUMBER;
    BEGIN
        -- Find course_id by code, then call version 1 as required
        SELECT course_id INTO v_course_id
        FROM courses
        WHERE course_name = p_course_code; -- or course_code column if named differently

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;
        -- Format number with commas
        RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999');
    END format_rwf;

END reg_util_pkg;
/

SELECT 
    reg_util_pkg.letter_grade(e.score) AS grade_result,
    reg_util_pkg.round_score(e.score) AS rounded_result,
    reg_util_pkg.student_name(s.student_id) AS name_by_id,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_name) AS seats_by_code,
    reg_util_pkg.format_rwf(150000) AS rwf_formatted
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
JOIN courses c ON c.course_id = e.course_id
WHERE ROWNUM = 1;