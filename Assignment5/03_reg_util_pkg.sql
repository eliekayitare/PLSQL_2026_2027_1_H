-- ============================================================
-- FILE    : 03_reg_util_pkg.sql
-- PHASE   : 2 - Shared functions and overloading (15 pts)
-- ============================================================
-- PACKAGE : reg_util_pkg
-- Purpose : the read-only helpers shared by registrar_pkg and
--           report_pkg (R5, R6). No routine here changes data,
--           so every one of them can be called from SQL.
-- Public  : letter_grade  (p_score)
--           round_score   (p_score)
--           student_name  (2 versions: by id, by name parts)
--           seats_left    (2 versions: by course_id, by code)
--           format_rwf    (p_amount)
-- Private : none - every routine is part of the shared interface
-- Depends : reg_constants_pkg (every fixed value comes from there)
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
-- OVERLOADING NOTE  (required explanation)
-- ------------------------------------------------------------
-- Oracle chooses between two routines that share a name by
-- looking at the call's ARGUMENT LIST: how many arguments there
-- are and what their data types are. That list is the only thing
-- it compares; the return type and the parameter names of the
-- body play no part in the decision.
--   * student_name(1001)              -> one NUMBER  -> version 1
--   * student_name('jean','UWASE')    -> two VARCHAR2-> version 2
--     (different number of parameters, so the choice is easy)
--   * seats_left(103)                 -> NUMBER      -> version 1
--   * seats_left('CS202')             -> VARCHAR2    -> version 2
--     (same count, but the types belong to different type
--      families, so the match is still unambiguous)
-- Two versions that both took a single NUMBER parameter could
-- NOT be overloaded: the two headers would produce the same
-- argument list, Oracle would have no way to tell which body the
-- caller meant, and the package would fail to compile with
-- PLS-00305 / "this subprogram is ambiguous". Overloading needs a
-- difference in the NUMBER or the TYPE FAMILY of the parameters -
-- renaming the parameter or changing the RETURN type is not
-- enough. (NUMBER vs INTEGER vs PLS_INTEGER are all in the same
-- family, so those would clash too.)
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

CREATE OR REPLACE PACKAGE reg_util_pkg AS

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
SHOW ERRORS PACKAGE reg_util_pkg

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

   -- --------------------------------------------------------
   -- FUNCTION : letter_grade
   -- Purpose  : turn a score into its letter (R6)
   -- Params   : p_score IN - the score, may be NULL
   -- Returns  : 'A'..'F', or NULL when the score is NULL
   -- Rules    : R6, boundaries taken from reg_constants_pkg
   -- --------------------------------------------------------
   FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
      l_grade VARCHAR2(2);
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;                    -- an ungraded enrollment
      END IF;

      l_grade := CASE
                    WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
                    WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
                    WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
                    WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
                    ELSE 'F'
                 END;

      RETURN l_grade;
   END letter_grade;

   -- --------------------------------------------------------
   -- FUNCTION : round_score
   -- Purpose  : round a score to the nearest 0.5 (R5)
   -- Params   : p_score IN - raw score, may be NULL
   -- Returns  : the rounded score, NULL for a NULL score
   -- Rules    : R5, step read from reg_constants_pkg
   -- --------------------------------------------------------
   FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;
      END IF;

      -- divide by the step, round to a whole number of steps,
      -- multiply back: 87.3 / 0.5 = 174.6 -> 175 -> 87.5
      RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
             * reg_constants_pkg.c_round_step;
   END round_score;

   -- --------------------------------------------------------
   -- FUNCTION : student_name (version 2 - from the two parts)
   -- Purpose  : build one clean display name
   -- Params   : p_first_name IN, p_last_name IN
   -- Returns  : trimmed, proper-case 'First Last'
   -- Note     : declared before version 1 in the body so that
   --            version 1 can call it without a forward header
   -- --------------------------------------------------------
   FUNCTION student_name (p_first_name IN VARCHAR2,
                          p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
      l_name VARCHAR2(200);
   BEGIN
      l_name := TRIM(INITCAP(TRIM(p_first_name)) || ' '
                     || INITCAP(TRIM(p_last_name)));

      IF l_name IS NULL THEN
         RETURN 'Unknown student';
      END IF;

      RETURN l_name;
   END student_name;

   -- --------------------------------------------------------
   -- FUNCTION : student_name (version 1 - from the id)
   -- Purpose  : look the student up and format the name
   -- Params   : p_student_id IN
   -- Returns  : 'First Last', or 'Unknown student' when there is
   --            no such student
   -- Note     : reuses version 2 for the formatting, so the
   --            formatting rule exists only once
   -- --------------------------------------------------------
   FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
      l_first students.first_name%TYPE;
      l_last  students.last_name%TYPE;
   BEGIN
      SELECT first_name, last_name
        INTO l_first, l_last
        FROM students
       WHERE student_id = p_student_id;

      RETURN student_name(l_first, l_last);       -- version 2
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN 'Unknown student';
   END student_name;

   -- --------------------------------------------------------
   -- FUNCTION : seats_left (version 1 - by course_id)
   -- Purpose  : free places in a course (R3)
   -- Params   : p_course_id IN
   -- Returns  : max_students minus the Active enrollments,
   --            NULL when the course does not exist
   -- Rules    : R3, 'Active' taken from reg_constants_pkg
   -- --------------------------------------------------------
   FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
      l_max  courses.max_students%TYPE;
      l_used NUMBER;
   BEGIN
      SELECT max_students
        INTO l_max
        FROM courses
       WHERE course_id = p_course_id;

      SELECT COUNT(*)
        INTO l_used
        FROM enrollments
       WHERE course_id = p_course_id
         AND status    = reg_constants_pkg.c_enrollment_active;

      RETURN NVL(l_max, 0) - l_used;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;                     -- no such course
   END seats_left;

   -- --------------------------------------------------------
   -- FUNCTION : seats_left (version 2 - by course code)
   -- Purpose  : the same answer when only the code is known
   -- Params   : p_course_code IN - e.g. 'CS202', case-insensitive
   -- Returns  : free places, NULL when the code is unknown
   -- Note     : finds the id and then CALLS VERSION 1, so the
   --            seat calculation is written only once
   -- --------------------------------------------------------
   FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
      l_course_id courses.course_id%TYPE;
   BEGIN
      SELECT course_id
        INTO l_course_id
        FROM courses
       WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));

      RETURN seats_left(l_course_id);     -- version 1
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   -- --------------------------------------------------------
   -- FUNCTION : format_rwf
   -- Purpose  : show an amount of money the way the Finance
   --            Office writes it
   -- Params   : p_amount IN
   -- Returns  : e.g. 'RWF 1,500,000'
   -- Rules    : currency symbol from reg_constants_pkg (R10)
   -- --------------------------------------------------------
   FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
   BEGIN
      RETURN reg_constants_pkg.c_currency || ' '
             || TRIM(TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990'));
   END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg

PROMPT
PROMPT ============================================================
PROMPT PROOF 1 - every public function runs inside one SELECT
PROMPT           (they are all read-only, so SQL accepts them)
PROMPT ============================================================

COLUMN name_by_id    FORMAT A22
COLUMN name_by_parts FORMAT A22
COLUMN code          FORMAT A8
COLUMN grade         FORMAT A5
COLUMN tuition       FORMAT A16

SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)                 AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)    AS name_by_parts,
       c.course_code                                           AS code,
       e.score                                                 AS raw_score,
       reg_util_pkg.round_score(e.score)                       AS rounded,
       reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS grade,
       reg_util_pkg.seats_left(c.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)             AS tuition
  FROM enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
 WHERE e.student_id BETWEEN 1001 AND 1005
 ORDER BY e.enrollment_id
 FETCH FIRST 10 ROWS ONLY;
-- the 150000 above is only in this demonstration query; inside the
-- packages the rate always comes from reg_constants_pkg (Phase 4).

PROMPT
PROMPT ============================================================
PROMPT PROOF 2 - overloading resolves on the argument list
PROMPT ============================================================
DECLARE
   l_dummy NUMBER;
BEGIN
   DBMS_OUTPUT.PUT_LINE('letter_grade(87.5)        : ' || reg_util_pkg.letter_grade(87.5));
   DBMS_OUTPUT.PUT_LINE('letter_grade(NULL)        : [' || reg_util_pkg.letter_grade(NULL) || ']');
   DBMS_OUTPUT.PUT_LINE('round_score(87.3)         : ' || reg_util_pkg.round_score(87.3));
   DBMS_OUTPUT.PUT_LINE('round_score(87.8)         : ' || reg_util_pkg.round_score(87.8));
   DBMS_OUTPUT.PUT_LINE('student_name(1001)        : ' || reg_util_pkg.student_name(1001));
   DBMS_OUTPUT.PUT_LINE('student_name(9999)        : ' || reg_util_pkg.student_name(9999));
   DBMS_OUTPUT.PUT_LINE('student_name(''  jean '', ''uWASE'') : '
                        || reg_util_pkg.student_name('  jean ', 'uWASE'));
   DBMS_OUTPUT.PUT_LINE('seats_left(103)           : ' || reg_util_pkg.seats_left(103));
   DBMS_OUTPUT.PUT_LINE('seats_left(''CS202'')       : ' || reg_util_pkg.seats_left('CS202'));
   DBMS_OUTPUT.PUT_LINE('seats_left(''XX999'')       : ['
                        || reg_util_pkg.seats_left('XX999') || ']  (NULL = no such course)');
   DBMS_OUTPUT.PUT_LINE('format_rwf(1500000)       : ' || reg_util_pkg.format_rwf(1500000));
   DBMS_OUTPUT.PUT_LINE('format_rwf from constant  : '
                        || reg_util_pkg.format_rwf(10 * reg_constants_pkg.c_tuition_per_credit));
END;
/
