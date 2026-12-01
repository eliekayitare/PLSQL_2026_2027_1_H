-- ============================================================
-- Script 05 - Phase 4: report_pkg with audit_report
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: ENROLLMENT_AUDIT (script 01), reg_constants_pkg and
--        reg_util_pkg (Assignment 5)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10 of Assignment 5), student transcript, course
--           report, and the new audit report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report (new)
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 4.1: What the task asks: add the procedure audit_report to the
-- Assignment 5 package report_pkg. The package is created again with
-- CREATE OR REPLACE, and the four Assignment 5 routines must stay exactly
-- as they were.
-- My approach: I copied the Assignment 5 specification and body without
-- any change and added audit_report at the end of both. audit_report
-- uses an explicit outer cursor (OPEN, FETCH, CLOSE) over the distinct
-- enrollments that have audit rows since p_since, and an inner cursor
-- with a parameter (the enrollment ID) over the audit rows of that
-- enrollment in the order they happened. A CASE inside the inner loop
-- counts the inserts, updates and deletes. The student name comes from
-- reg_util_pkg.student_name. The course code is read with MAX, so a
-- course that no longer exists shows '?' instead of raising an error.
-- audit_report only reads data and prints; it changes nothing.
CREATE OR REPLACE PACKAGE report_pkg IS

  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_student (p_student_id IN students.student_id%TYPE)
    RETURN NUMBER;

  PROCEDURE student_transcript (p_student_id IN students.student_id%TYPE);

  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

  -- new in Assignment 6: report of the changes written by the audit trigger
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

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

  -- ----------------------------------------------------------
  -- audit_report (new in Assignment 6)
  -- Purpose : prints, for each enrollment changed since p_since, its
  --           audit rows in the order they happened, then the totals
  -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
  --           (the start of today)
  -- Rules   : R7 (reads ENROLLMENT_AUDIT; changes nothing)
  -- ----------------------------------------------------------
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- outer cursor: one row for each enrollment with audit rows
    CURSOR c_enr IS
      SELECT a.enrollment_id,
             MAX(a.student_id) AS student_id,
             MAX(a.course_id)  AS course_id
      FROM   enrollment_audit a
      WHERE  a.changed_at >= p_since
      GROUP BY a.enrollment_id
      ORDER BY a.enrollment_id;

    -- inner cursor WITH a parameter: the audit rows of one enrollment
    CURSOR c_aud (p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
      SELECT audit_id, action, old_status, new_status,
             old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER BY audit_id;

    v_enr    c_enr%ROWTYPE;
    v_code   courses.course_code%TYPE;
    v_i      NUMBER := 0;
    v_u      NUMBER := 0;
    v_d      NUMBER := 0;
    v_count  NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== AUDIT REPORT since '
                         || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      v_count := v_count + 1;

      SELECT MAX(course_code)
      INTO   v_code
      FROM   courses
      WHERE  course_id = v_enr.course_id;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                           || reg_util_pkg.student_name(v_enr.student_id) || ' | '
                           || NVL(v_code, '?'));

      FOR r IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('   ' || r.action
          || ' | status ' || NVL(r.old_status, '-') || ' -> ' || NVL(r.new_status, '-')
          || ' | score '  || NVL(TO_CHAR(r.old_score, 'FM990.0'), '-')
                          || ' -> ' || NVL(TO_CHAR(r.new_score, 'FM990.0'), '-')
          || ' | grade '  || NVL(r.old_grade, '-') || ' -> ' || NVL(r.new_grade, '-')
          || ' | by ' || r.changed_by
          || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

        CASE r.action
          WHEN 'I' THEN v_i := v_i + 1;
          WHEN 'U' THEN v_u := v_u + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE NULL;
        END CASE;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    IF v_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No audit rows since this time.');
    ELSE
      DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_count || ' enrollment(s) | inserts: ' || v_i
                           || ' | updates: ' || v_u || ' | deletes: ' || v_d);
    END IF;
  END audit_report;

END report_pkg;
/
SHOW ERRORS

-- ============================================================
-- TEST 4.1: the new procedure on real changes (all rolled back)
-- Enrollment 16 has a wrong stored grade (B for 78.5), so SET score = score
-- must show 'grade B -> C'; enrollment 1 stays A -> A.
-- ============================================================
DECLARE
  v_start TIMESTAMP := SYSTIMESTAMP;
BEGIN
  UPDATE enrollments SET score = score WHERE enrollment_id IN (1, 16);
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' row(s) updated');
  report_pkg.audit_report(v_start);
  ROLLBACK;
END;
/

-- TEST 4.2: the default parameter (since the start of today). The earlier
-- test was rolled back, so nothing is reported unless real audit rows exist.
BEGIN
  report_pkg.audit_report;
END;
/

-- TEST 4.3: the Assignment 5 routines still work after the re-creation
SELECT report_pkg.tuition_for_student(1001) AS tuition_1001,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_credits(14)) AS tuition_14_credits
FROM   dual;

-- Status of the package
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER BY object_type;