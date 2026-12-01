-- =========================================
-- PACKAGE : reg_util_pkg
--  shared read-only functions, usable in SELECT (R5, R6)
-- functions :letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  :Bisage Annah Melissa | ID:29800
-- =========================================

--   Oracle picks the version at compile time from the number, order and
--   datatype family of the actual parameters. Two versions with a single
--   NUMBER parameter have identical signatures, so the call is ambiguous.
CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left   (p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left   (p_course_code VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf   (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- letter_grade | Purpose: score -> letter | Param: p_score | Rule: R6
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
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

  -- round_score | Purpose: round to nearest step | Param: p_score | Rule: R5
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  -- student_name v1 | Purpose: name by id | Param: p_student_id
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT first_name || ' ' || last_name
    INTO   v_name
    FROM   students
    WHERE  student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  -- student_name v2 | Purpose: build name from parts | Params: first, last
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- seats_left v1 | Purpose: free seats by id | Param: p_course_id | Rule: R3
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_max    NUMBER;
    v_active NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;
    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left v2 | Purpose: free seats by code | Param: p_course_code
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    SELECT course_id INTO v_id FROM courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    RETURN seats_left(v_id);          -- reuses version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- format_rwf | Purpose: amount as 'RWF 1,500,000' | Param: p_amount
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN RETURN NULL; END IF;
    RETURN 'RWF ' || TO_CHAR(ROUND(p_amount), 'FM999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS

-- Proof: every function called inside one SELECT on real rows
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                    AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)       AS name_by_parts,
       e.score,
       reg_util_pkg.round_score(e.score)                          AS rounded,
       reg_util_pkg.letter_grade(e.score)                         AS grade,
       reg_util_pkg.seats_left(c.course_id)                       AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                     AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)                AS fee
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
JOIN   courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1005
ORDER  BY s.student_id, c.course_code;