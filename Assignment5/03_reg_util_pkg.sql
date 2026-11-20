-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only functions, usable inside SELECT
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Rules   : R3, R5, R6
-- Author  : Fiacre Mugisha | ID: 26854
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;

  -- TODO (write in your own words, as the assignment asks):
  -- how does Oracle know which version of student_name / seats_left to run,
  -- and why would two versions that both take one NUMBER parameter not work?
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  -- letter_grade: score -> A..F (R6); NULL in, NULL out
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN RETURN NULL; END IF;
    RETURN CASE WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
                WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
                WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
                WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
                ELSE 'F' END;
  END letter_grade;

  -- round_score: nearest 0.5 (R5)
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN RETURN NULL; END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
  END round_score;

  -- student_name v2: build a trimmed, proper-case name from two parts
  FUNCTION student_name (p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- student_name v1: look the student up, then reuse version 2
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
  BEGIN
    SELECT first_name, last_name INTO v_first, v_last
    FROM   students WHERE student_id = p_student_id;
    RETURN student_name(v_first, v_last);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  -- seats_left v1: max_students - Active enrollments (R3); NULL if no course
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
    v_max   courses.max_students%TYPE;
    v_taken NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_taken FROM enrollments
    WHERE  course_id = p_course_id AND status = reg_constants_pkg.c_enrollment_active;
    RETURN v_max - v_taken;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left v2: find the course by code, then call version 1
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_id FROM courses WHERE UPPER(course_code) = UPPER(p_course_code);
    RETURN seats_left(v_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- format_rwf: 1500000 -> 'RWF 1,500,000'
  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN RETURN NULL; END IF;
    RETURN 'RWF ' || TRIM(TO_CHAR(p_amount, '999,999,999,990'));
  END format_rwf;

END reg_util_pkg;
/

-- ---- One query that calls every function on real rows ----
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                     AS name_v1,
       reg_util_pkg.student_name(s.first_name, s.last_name)        AS name_v2,
       reg_util_pkg.round_score(87.3)                              AS rounded,
       reg_util_pkg.letter_grade(reg_util_pkg.round_score(87.3))   AS letter,
       reg_util_pkg.seats_left(c.course_id)                        AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                      AS seats_by_code,
       reg_util_pkg.format_rwf(1500000)                            AS rwf
FROM   students s, courses c
WHERE  s.student_id BETWEEN 1001 AND 1005
AND    c.course_code = 'CS202';
