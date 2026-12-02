SET SERVEROUTPUT ON;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and reports (R10)
-- Public  : tuition_for_credits, tuition_for_student, student_transcript, course_report
-- Author  : Thierry Mpiriwenimana | ID: 20251SEN152
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION tuition_for_credits (
    p_credits IN NUMBER
  ) RETURN NUMBER;

  FUNCTION tuition_for_student (
    p_student_id IN NUMBER
  ) RETURN NUMBER;

  PROCEDURE student_transcript (
    p_student_id IN NUMBER
  );

  PROCEDURE course_report (
    p_department IN VARCHAR2 DEFAULT NULL
  );
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  FUNCTION tuition_for_credits (
    p_credits IN NUMBER
  ) RETURN NUMBER IS
  BEGIN
    IF p_credits IS NULL OR p_credits <= 0 THEN
      RETURN 0;
    END IF;
    RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  FUNCTION tuition_for_student (
    p_student_id IN NUMBER
  ) RETURN NUMBER IS
    v_total_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
      INTO v_total_credits
      FROM enrollments e
      JOIN courses c
        ON c.course_id = e.course_id
     WHERE e.student_id = p_student_id;

    RETURN tuition_for_credits(v_total_credits);
  END tuition_for_student;

  PROCEDURE student_transcript (
    p_student_id IN NUMBER
  ) IS
    v_gpa           students.gpa%TYPE;
    v_total_credits NUMBER := 0;
    v_tuition       NUMBER;
    v_score_str     VARCHAR2(30);
    v_grade_str     VARCHAR2(20);
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript for: ' || reg_util_pkg.student_name(p_student_id) || ' (ID: ' || p_student_id || ')');

    FOR r IN (
      SELECT c.course_code,
             c.course_name,
             c.credits,
             e.score,
             e.grade
        FROM enrollments e
        JOIN courses c
          ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
       ORDER BY c.course_code
    ) LOOP
      v_total_credits := v_total_credits + NVL(r.credits, 0);

      IF r.score IS NULL THEN
        v_score_str := 'Not graded';
        v_grade_str := 'N/A';
      ELSE
        v_score_str := TO_CHAR(r.score);
        v_grade_str := NVL(r.grade, 'N/A');
      END IF;

      DBMS_OUTPUT.PUT_LINE(
        r.course_code || ' | ' ||
        r.course_name || ' | ' ||
        'Credits: ' || NVL(r.credits, 0) || ' | ' ||
        'Score: ' || v_score_str || ' | ' ||
        'Grade: ' || v_grade_str
      );
    END LOOP;

    BEGIN
      SELECT gpa
        INTO v_gpa
        FROM students
       WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_gpa := NULL;
    END;

    v_tuition := tuition_for_student(p_student_id);

    DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
  END student_transcript;

  PROCEDURE course_report (
    p_department IN VARCHAR2 DEFAULT NULL
  ) IS
    CURSOR c_courses IS
      SELECT course_id,
             course_code,
             course_name,
             department
        FROM courses
       WHERE p_department IS NULL
          OR UPPER(department) = UPPER(p_department)
       ORDER BY department, course_code;

    CURSOR c_enrollments (cp_course_id IN courses.course_id%TYPE) IS
      SELECT score
        FROM enrollments
       WHERE course_id = cp_course_id;

    v_course     c_courses%ROWTYPE;
    v_grade      VARCHAR2(10);
    v_seats_left NUMBER;

    TYPE t_grade_counts IS TABLE OF NUMBER INDEX BY VARCHAR2(20);
    v_counts     t_grade_counts;
    v_key        VARCHAR2(20);
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_counts.DELETE;
      v_counts('Not graded') := 0;
      v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

      FOR e_rec IN c_enrollments(v_course.course_id) LOOP
        IF e_rec.score IS NULL THEN
          v_counts('Not graded') := v_counts('Not graded') + 1;
        ELSE
          v_grade := reg_util_pkg.letter_grade(e_rec.score);
          IF v_counts.EXISTS(v_grade) THEN
            v_counts(v_grade) := v_counts(v_grade) + 1;
          ELSE
            v_counts(v_grade) := 1;
          END IF;
        END IF;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
      DBMS_OUTPUT.PUT_LINE(
        v_course.course_code || ' - ' || v_course.course_name ||
        ' (' || v_course.department || ') | Seats left: ' || v_seats_left
      );
      DBMS_OUTPUT.PUT_LINE('Grade distribution:');

      v_key := v_counts.FIRST;
      WHILE v_key IS NOT NULL LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || v_key || ': ' || v_counts(v_key));
        v_key := v_counts.NEXT(v_key);
      END LOOP;
    END LOOP;
    CLOSE c_courses;
  END course_report;
END report_pkg;
/

BEGIN
  report_pkg.course_report('Computer Science');
END;
/
-- 4.1 tuition_for_student vs Phase 0 baseline
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS student_name,
       NVL(SUM(c.credits), 0) AS total_credits,
       report_pkg.tuition_for_student(s.student_id) AS current_tuition
  FROM students s
  LEFT JOIN enrollments e
    ON e.student_id = s.student_id
  LEFT JOIN courses c
    ON c.course_id = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id
 ORDER BY s.student_id;
