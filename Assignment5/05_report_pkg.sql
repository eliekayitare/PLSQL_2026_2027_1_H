-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript, course report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Names : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- tuition_for_credits: credits * rate constant (R10)
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- tuition_for_student: Active credits, then tuition_for_credits (R10)
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status = reg_constants_pkg.c_enrollment_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- student_transcript: one line per course, then GPA, credits, tuition
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    IF reg_util_pkg.student_name(p_student_id) = 'Unknown student' THEN
      DBMS_OUTPUT.PUT_LINE('Unknown student ' || p_student_id);
      RETURN;
    END IF;
    DBMS_OUTPUT.PUT_LINE('=== Transcript: ' || reg_util_pkg.student_name(p_student_id) || ' ===');
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.grade, e.status
              FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(r.course_code || ' | ' || r.course_name || ' | ' || r.credits
        || ' cr | ' || NVL(TO_CHAR(r.score), 'Not graded') || ' | ' || NVL(r.grade, '-'));
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + NVL(r.credits, 0);
      END IF;
    END LOOP;
    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- course_report: outer cursor over courses, inner cursor with parameter
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name, instructor
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY course_code;

    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id;

    r_course c_courses%ROWTYPE;
    r_enr    c_enr%ROWTYPE;
    v_graded NUMBER; v_sum NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
    t_courses NUMBER := 0; t_graded NUMBER := 0; t_sum NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Course report: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' ===');
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO r_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_graded := 0; v_sum := 0; v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

      OPEN c_enr(r_course.course_id);
      LOOP
        FETCH c_enr INTO r_enr;
        EXIT WHEN c_enr%NOTFOUND;
        IF r_enr.score IS NOT NULL THEN
          v_graded := v_graded + 1;
          v_sum := v_sum + r_enr.score;
          CASE reg_util_pkg.letter_grade(r_enr.score)
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;
      CLOSE c_enr;

      DBMS_OUTPUT.PUT_LINE(r_course.course_code || ' - ' || r_course.course_name
        || ' | Instructor: ' || NVL(r_course.instructor, 'n/a')
        || ' | Seats left: ' || reg_util_pkg.seats_left(r_course.course_id)
        || ' | Graded: ' || v_graded
        || ' | Avg: ' || CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 2)) ELSE 'n/a' END
        || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);

      t_courses := t_courses + 1;
      t_graded  := t_graded + v_graded;
      t_sum     := t_sum + v_sum;
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL') || ': ' || t_courses
      || ' courses, ' || t_graded || ' graded, average '
      || CASE WHEN t_graded > 0 THEN TO_CHAR(ROUND(t_sum / t_graded, 2)) ELSE 'n/a' END);
  END course_report;

END report_pkg;
/

-- ---- Tests ----
SET SERVEROUTPUT ON
SELECT student_id, report_pkg.tuition_for_student(student_id) AS tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(student_id)) AS tuition_text
FROM   students WHERE student_id BETWEEN 1001 AND 1010 ORDER BY student_id;

BEGIN
  report_pkg.student_transcript(1001);
  report_pkg.course_report('Computer Science');
END;
/
