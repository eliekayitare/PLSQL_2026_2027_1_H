--Phase 2: 03_reg_util_pkg.sql

CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left (p_course_id   IN NUMBER)   RETURN NUMBER;
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

-- OVERLOADING NOTE:
-- Oracle chooses the version by the number, order and datatype family of the
-- arguments. student_name(1010) has one NUMBER -> version 1;
-- student_name('Jack','Anderson') has two VARCHAR2 -> version 2.
-- Two versions that both take a single NUMBER (even with different parameter
-- names, e.g. p_emp_id and p_salary) cannot be told apart, because a call
-- like f(5) matches both -> PLS-00307 "too many declarations match this call".

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- letter_grade: purpose = score -> letter (R6). Param: p_score. NULL in, NULL out.
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN RETURN NULL;
    ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN RETURN 'A';
    ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN RETURN 'B';
    ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN RETURN 'C';
    ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN RETURN 'D';
    ELSE RETURN 'F';
    END IF;
  END letter_grade;

  -- round_score: purpose = round to nearest step, e.g. 0.5 (R5). Param: p_score.
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
           * reg_constants_pkg.c_round_step;
  END round_score;

  -- student_name v1: name by ID, 'Unknown student' if missing.
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(101);
  BEGIN
    SELECT first_name || ' ' || last_name INTO v_name
    FROM   students WHERE student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  -- student_name v2: name from two parts, trimmed and in proper case.
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- seats_left v1: max_students - Active enrollments (R3). NULL if no course.
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_active FROM enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;
    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left v2: finds the course_id by code, then CALLS version 1.
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_id FROM courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    RETURN seats_left(v_id);          -- v_id is a NUMBER -> version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- format_rwf: 1500000 -> 'RWF 1,500,000'
  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN RETURN NULL; END IF;
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                 AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)    AS name_by_parts,
       e.score,
       reg_util_pkg.round_score(e.score)                       AS rounded,
       reg_util_pkg.letter_grade(e.score)                      AS grade,
       reg_util_pkg.seats_left(e.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       reg_util_pkg.format_rwf(1500000)                        AS money
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1005
ORDER  BY s.student_id, c.course_code;