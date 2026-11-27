-- ============================================================
-- Script 05 - Phase 4: report_pkg
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Needs: reg_constants_pkg (02) and reg_util_pkg (03)
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================

-- ------------------------------------------------------------
-- What the task asks (4.1, 4.2, 4.3):
--  4.1 two tuition functions; tuition_for_student must call
--      tuition_for_credits.
--  4.2 student_transcript: cursor FOR loop, one line per course, then
--      GPA, total credits and tuition formatted with format_rwf.
--  4.3 course_report: explicit outer cursor (OPEN/FETCH/CLOSE) and an
--      inner cursor WITH a parameter; seats left and grade distribution
--      come from reg_util_pkg.
-- My approach: the rate comes from reg_constants_pkg, so it is never
-- typed here. Only Active enrollments are charged (R10). The report
-- reads all enrollments of a course, exactly like the Phase 0 grade
-- distribution query, so the two outputs can be compared.
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE report_pkg IS

  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_student (p_student_id IN students.student_id%TYPE)
    RETURN NUMBER;

  PROCEDURE student_transcript (p_student_id IN students.student_id%TYPE);

  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- ----------------------------------------------------------
  -- tuition_for_credits
  -- Purpose : credits * tuition rate
  -- Params  : p_credits IN NUMBER
  -- Returns : NUMBER (NULL credits count as 0)
  -- Rules   : R10
  -- ----------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- ----------------------------------------------------------
  -- tuition_for_student
  -- Purpose : tuition of a student over the Active enrollments
  -- Params  : p_student_id IN students.student_id%TYPE
  -- Returns : NUMBER (0 when the student has no Active enrollments)
  -- Rules   : R10 (calls tuition_for_credits; does not change data)
  -- ----------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id IN students.student_id%TYPE)
    RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- ----------------------------------------------------------
  -- student_transcript
  -- Purpose : prints one line per enrollment, then GPA, credits, tuition
  -- Params  : p_student_id IN students.student_id%TYPE
  -- Rules   : R10 (credits and tuition count Active enrollments only)
  -- ----------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN students.student_id%TYPE) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('===== TRANSCRIPT: '
                         || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ') =====');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 32)
                         || RPAD('Cr', 4) || RPAD('Score', 12) || 'Grade');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.grade, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER BY c.course_code) LOOP

      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 10)
                           || RPAD(r.course_name, 32)
                           || RPAD(r.credits, 4)
                           || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                           || NVL(r.grade, '-'));

      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  -- ----------------------------------------------------------
  -- course_report
  -- Purpose : per course: instructor, seats left, graded count, average
  --           and grade distribution; then a total line
  -- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all)
  -- Rules   : R3 (seats left), R6 (grades through letter_grade)
  -- ----------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    -- outer cursor: the courses of the department (all when NULL)
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name, instructor, department
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER BY department, course_code;

    -- inner cursor WITH a parameter: the enrollments of one course
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course   c_courses%ROWTYPE;

    v_enrolled NUMBER;
    v_graded   NUMBER;
    v_sum      NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

    v_t_courses  NUMBER := 0;
    v_t_enrolled NUMBER := 0;
    v_t_graded   NUMBER := 0;
    v_t_sum      NUMBER := 0;
    v_t_a NUMBER := 0; v_t_b NUMBER := 0; v_t_c NUMBER := 0;
    v_t_d NUMBER := 0; v_t_f NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
                         || NVL(p_department, 'All departments') || ' =====');

    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_enrolled := 0; v_graded := 0; v_sum := 0;
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

      FOR r IN c_enr(v_course.course_id) LOOP
        v_enrolled := v_enrolled + 1;

        IF r.score IS NOT NULL THEN
          v_graded := v_graded + 1;
          v_sum    := v_sum + r.score;

          CASE reg_util_pkg.letter_grade(r.score)
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE          v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                           || ' (' || v_course.department || ')');
      DBMS_OUTPUT.PUT_LINE('   Instructor : ' || v_course.instructor
                           || ' | Seats left: '
                           || reg_util_pkg.seats_left(v_course.course_id));
      DBMS_OUTPUT.PUT_LINE('   Enrolled: ' || v_enrolled
                           || ' | Graded: ' || v_graded
                           || ' | Average: '
                           || CASE WHEN v_graded = 0 THEN 'n/a'
                                   ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00')
                              END);
      DBMS_OUTPUT.PUT_LINE('   Grades  A:' || v_a || '  B:' || v_b || '  C:' || v_c
                           || '  D:' || v_d || '  F:' || v_f);

      v_t_courses  := v_t_courses + 1;
      v_t_enrolled := v_t_enrolled + v_enrolled;
      v_t_graded   := v_t_graded + v_graded;
      v_t_sum      := v_t_sum + v_sum;
      v_t_a := v_t_a + v_a;  v_t_b := v_t_b + v_b;  v_t_c := v_t_c + v_c;
      v_t_d := v_t_d + v_d;  v_t_f := v_t_f + v_f;
    END LOOP;
    CLOSE c_courses;

    IF v_t_courses = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No courses found.');
    ELSE
      DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments') || ': '
                           || v_t_courses || ' courses, ' || v_t_enrolled
                           || ' enrollments, ' || v_t_graded || ' graded, average '
                           || CASE WHEN v_t_graded = 0 THEN 'n/a'
                                   ELSE TO_CHAR(ROUND(v_t_sum / v_t_graded, 2), 'FM990.00')
                              END);
      DBMS_OUTPUT.PUT_LINE('   Grades  A:' || v_t_a || '  B:' || v_t_b || '  C:' || v_t_c
                           || '  D:' || v_t_d || '  F:' || v_t_f);
    END IF;
  END course_report;

END report_pkg;
/
SHOW ERRORS

-- ============================================================
-- TEST 4.1: tuition_for_student for students 1001-1010 next to the
-- Phase 0 baseline (the last column must say MATCH on every row)
-- ============================================================
SELECT student_id, full_name, package_tuition, baseline_tuition,
       reg_util_pkg.format_rwf(package_tuition) AS package_tuition_text,
       CASE WHEN package_tuition = baseline_tuition THEN 'MATCH'
            ELSE 'DIFFERENT' END                AS comparison
FROM  (SELECT s.student_id,
              reg_util_pkg.student_name(s.student_id)      AS full_name,
              report_pkg.tuition_for_student(s.student_id) AS package_tuition,
              NVL((SELECT SUM(c.credits)
                   FROM   enrollments e
                   JOIN   courses c ON c.course_id = e.course_id
                   WHERE  e.student_id = s.student_id
                   AND    e.status = 'Active'), 0) * 150000 AS baseline_tuition
       FROM   students s
       WHERE  s.student_id BETWEEN 1001 AND 1010)
ORDER BY student_id;

-- ============================================================
-- TEST 4.2: student transcripts
-- ============================================================
BEGIN
  report_pkg.student_transcript(1001);
  DBMS_OUTPUT.PUT_LINE(' ');
  report_pkg.student_transcript(1010);
  DBMS_OUTPUT.PUT_LINE(' ');
  report_pkg.student_transcript(9999);    -- unknown student
END;
/

-- ============================================================
-- TEST 4.3: course report, three ways of calling it
-- ============================================================
BEGIN
  report_pkg.course_report('Computer Science');           -- positional
END;
/

BEGIN
  report_pkg.course_report(p_department => 'English');    -- named
END;
/

BEGIN
  report_pkg.course_report;                               -- no argument: all
END;
/

-- Phase 0 grade distribution query again: the Computer Science report
-- above must show the same A, B, C, D, F numbers for each course.
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                   AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END)  AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END)  AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END)  AS d_count,
       COUNT(CASE WHEN e.score <  60 THEN 1 END)                   AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END)                 AS ungraded
FROM   courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- Status of the four packages
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;