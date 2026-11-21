-- =====================================================================
-- FILE: 05_report_pkg.sql
-- PACKAGE: report_pkg
-- Purpose: Tuition calculations, student transcripts, and course reports
-- Public:  tuition_for_credits, tuition_for_student, student_transcript,
--  course_report
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;

  PROCEDURE student_transcript(p_student_id IN NUMBER);

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_total_credits NUMBER := 0;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
      INTO v_total_credits
      FROM enrollments e
      JOIN courses c ON c.course_id = e.course_id
     WHERE e.student_id = p_student_id
       AND e.status = reg_constants_pkg.c_status_active;

    RETURN tuition_for_credits(v_total_credits);
  END tuition_for_student;

  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_student_name  VARCHAR2(200);
    v_gpa           students.gpa%TYPE;
    v_total_credits NUMBER := 0;
    v_tuition       NUMBER := 0;
  BEGIN
    v_student_name := reg_util_pkg.student_name(p_student_id);

    BEGIN
      SELECT NVL(gpa, 0)
        INTO v_gpa
        FROM students
       WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_gpa := 0;
    END;

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_student_name || ' (ID: ' || p_student_id || ')');

    FOR r IN (
      SELECT c.course_code,
             c.course_name,
             c.credits,
             e.score
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
       ORDER BY c.course_code
    ) LOOP
      DBMS_OUTPUT.PUT_LINE(
        r.course_code || ' | ' ||
        r.course_name || ' | ' ||
        r.credits || ' cr | ' ||
        CASE
          WHEN r.score IS NULL THEN 'Not graded | -'
          ELSE TO_CHAR(r.score) || ' | ' || NVL(reg_util_pkg.letter_grade(r.score), '-')
        END
      );
      v_total_credits := v_total_credits + NVL(r.credits, 0);
    END LOOP;

    v_tuition := tuition_for_student(p_student_id);

    DBMS_OUTPUT.PUT_LINE('GPA: ' || TO_CHAR(v_gpa, 'FM90.00'));
    DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
  END student_transcript;

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name, department
        FROM courses
       WHERE p_department IS NULL OR department = p_department
       ORDER BY course_code;

    CURSOR c_enrollments(p_cid NUMBER) IS
      SELECT score
        FROM enrollments
       WHERE course_id = p_cid;

    v_course   c_courses%ROWTYPE;
    v_enr      c_enrollments%ROWTYPE;
    v_grade    VARCHAR2(2);
    v_cnt_a    NUMBER;
    v_cnt_b    NUMBER;
    v_cnt_c    NUMBER;
    v_cnt_d    NUMBER;
    v_cnt_f    NUMBER;
    v_cnt_ungr NUMBER;
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_cnt_a    := 0;
      v_cnt_b    := 0;
      v_cnt_c    := 0;
      v_cnt_d    := 0;
      v_cnt_f    := 0;
      v_cnt_ungr := 0;

      OPEN c_enrollments(v_course.course_id);
      LOOP
        FETCH c_enrollments INTO v_enr;
        EXIT WHEN c_enrollments%NOTFOUND;

        IF v_enr.score IS NULL THEN
          v_cnt_ungr := v_cnt_ungr + 1;
        ELSE
          v_grade := reg_util_pkg.letter_grade(v_enr.score);
          IF v_grade = 'A' THEN
            v_cnt_a := v_cnt_a + 1;
          ELSIF v_grade = 'B' THEN
            v_cnt_b := v_cnt_b + 1;
          ELSIF v_grade = 'C' THEN
            v_cnt_c := v_cnt_c + 1;
          ELSIF v_grade = 'D' THEN
            v_cnt_d := v_cnt_d + 1;
          ELSE
            v_cnt_f := v_cnt_f + 1;
          END IF;
        END IF;
      END LOOP;
      CLOSE c_enrollments;

      DBMS_OUTPUT.PUT_LINE(
        v_course.course_code || ' (' || v_course.course_name || ') - ' ||
        'Seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'N/A') || ' | ' ||
        'A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c ||
        ' D:' || v_cnt_d || ' F:' || v_cnt_f || ' Ungraded:' || v_cnt_ungr
      );
    END LOOP;
    CLOSE c_courses;
  END course_report;

END report_pkg;
/

SELECT
  s.student_id,
  reg_util_pkg.student_name(s.student_id) AS full_name,
  report_pkg.tuition_for_student(s.student_id) AS pkg_tuition,
  reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS formatted_tuition
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

