-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions (usable in SELECT)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS
  -- OVERLOADING NOTE:
  -- Oracle chooses the version at compile time by matching the NUMBER and the
  -- DATATYPES of the actual parameters with the declared ones
  -- (student_name: 1 NUMBER vs 2 VARCHAR2; seats_left: NUMBER vs VARCHAR2).
  -- Two versions that both take ONE NUMBER would not work: the signatures
  -- would be identical, so a call such as seats_left(103) would be ambiguous.
  -- A different parameter NAME or a different RETURN type is not enough.
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left   (p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left   (p_course_code VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf   (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  -- letter_grade: Purpose: letter for a score. Param: p_score. Rule: R6.
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                          THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN reg_constants_pkg.c_letter_a
             WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN reg_constants_pkg.c_letter_b
             WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN reg_constants_pkg.c_letter_c
             WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN reg_constants_pkg.c_letter_d
             ELSE reg_constants_pkg.c_letter_f
           END;
  END letter_grade;

  -- round_score: Purpose: round to the nearest step (0.5). Param: p_score. Rule: R5.
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
           * reg_constants_pkg.c_round_step;
  END round_score;

  -- student_name (v1): Purpose: name from the STUDENTS table. Param: p_student_id.
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(120);
  BEGIN
    SELECT first_name || ' ' || last_name INTO v_name
    FROM   students
    WHERE  student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  -- student_name (v2): Purpose: build a trimmed, proper-case name from two parts.
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- seats_left (v1): Purpose: max_students minus Active enrollments.
  -- Param: p_course_id. Returns NULL when the course does not exist. Rule: R3.
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_max NUMBER;
    v_cnt NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enrollment_status_active;
    RETURN v_max - v_cnt;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left (v2): Purpose: same result, found by course code (calls v1).
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_course_id NUMBER;
  BEGIN
    SELECT course_id INTO v_course_id FROM courses WHERE course_code = p_course_code;
    RETURN seats_left(v_course_id);       -- NUMBER argument -> version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- format_rwf: Purpose: amount as text, e.g. 'RWF 1,500,000'. Param: p_amount.
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS

-- Proof that every function works inside a SELECT, on real rows
SET LINESIZE 220
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                  AS name_v1,
       reg_util_pkg.student_name('  ' || LOWER(s.first_name),
                                 UPPER(s.last_name) || ' ')     AS name_v2,
       e.course_id,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                        AS rounded,
       reg_util_pkg.letter_grade(e.score)                       AS letter,
       reg_util_pkg.seats_left(e.course_id)                     AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                   AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)              AS fee_text
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
JOIN   courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1003
ORDER BY s.student_id, e.course_id;