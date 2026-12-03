-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  tuition_for_credits (p_credits NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- tuition_for_credits: Purpose: credits * rate. Param: p_credits. Rule: R10.
  FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- tuition_for_student: Purpose: tuition over Active enrollments (calls
  -- tuition_for_credits). Param: p_student_id. Rule: R10. Read-only.
  FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_status_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- student_transcript: Purpose: one line per course, then GPA, credits, tuition.
  -- Param: p_student_id IN. Uses a cursor FOR loop. Rules: R6, R10.
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_total_credits NUMBER := 0;
    v_gpa           students.gpa%TYPE;
    v_found         BOOLEAN := FALSE;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Course', 34) || RPAD('Credits', 9)
                         || RPAD('Score', 12) || 'Grade');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER BY c.course_code) LOOP
      v_found := TRUE;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 9) || RPAD(r.course_name, 34)
                           || RPAD(r.credits, 9)
                           || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                           || NVL(reg_util_pkg.letter_grade(r.score), '-'));
      IF r.status = reg_constants_pkg.c_enrollment_status_active THEN
        v_total_credits := v_total_credits + r.credits;
      END IF;
    END LOOP;

    IF NOT v_found THEN
      DBMS_OUTPUT.PUT_LINE('(no enrollments)');
    END IF;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_credits(v_total_credits)));
  END student_transcript;

  -- course_report: Purpose: seats left and grade distribution per course.
  -- Param: p_department IN (NULL = all). Explicit outer cursor, inner cursor
  -- with a parameter. Rule: R6.
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER BY course_code;

    CURSOR c_enr (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id
      AND    status    = reg_constants_pkg.c_enrollment_status_active;

    v_course_id NUMBER;
    v_code      courses.course_code%TYPE;
    v_name      courses.course_name%TYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_ung NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - '
                         || NVL(p_department, 'All departments'));
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course_id, v_code, v_name;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ung := 0;

      FOR r IN c_enr(v_course_id) LOOP
        CASE reg_util_pkg.letter_grade(r.score)
          WHEN reg_constants_pkg.c_letter_a THEN v_a := v_a + 1;
          WHEN reg_constants_pkg.c_letter_b THEN v_b := v_b + 1;
          WHEN reg_constants_pkg.c_letter_c THEN v_c := v_c + 1;
          WHEN reg_constants_pkg.c_letter_d THEN v_d := v_d + 1;
          WHEN reg_constants_pkg.c_letter_f THEN v_f := v_f + 1;
          ELSE v_ung := v_ung + 1;               -- NULL score: not graded yet
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_code, 8) || RPAD(v_name, 30)
                           || 'Seats left: ' || RPAD(reg_util_pkg.seats_left(v_course_id), 4)
                           || 'A=' || v_a || ' B=' || v_b || ' C=' || v_c
                           || ' D=' || v_d || ' F=' || v_f
                           || ' Ungraded=' || v_ung);
    END LOOP;
    CLOSE c_courses;
  END course_report;

END report_pkg;
/
SHOW ERRORS

-- 4.1 compare with the Phase 0 tuition baseline
SET LINESIZE 200
COLUMN full_name    FORMAT A20
COLUMN tuition_text FORMAT A14
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)          AS full_name,
       report_pkg.tuition_for_student(s.student_id)     AS tuition_rwf,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_text
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

-- 4.2 / 4.3 sample runs (take your screenshots from these)
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC report_pkg.student_transcript(1001)
EXEC report_pkg.course_report('Computer Science')