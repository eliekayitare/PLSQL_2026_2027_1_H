-- Phase 4: 05_report_pkg.sql

CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript (p_student_id IN NUMBER);
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- tuition_for_credits: credits * rate constant (R10). Read-only.
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- tuition_for_student: total credits of Active enrollments, then calls
  -- tuition_for_credits. 0 when the student has none. Read-only (R10).
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- student_transcript: one line per course (cursor FOR loop), then totals.
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT - ' || reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.grade, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(r.course_code || ' - ' || r.course_name
        || ' | Credits: ' || r.credits
        || ' | Score: ' || NVL(TO_CHAR(r.score), 'Not graded')
        || ' | Grade: ' || NVL(r.grade, '-'));
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || TO_CHAR(v_gpa, 'FM0.00')
      || ' | Total credits: ' || v_credits
      || ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
  END student_transcript;

  -- course_report: explicit outer cursor + inner cursor with a parameter.
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name,
             REPLACE(REPLACE(instructor, CHR(13), ' '), CHR(10), ' ') AS instructor
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY course_code;
    v_course c_courses%ROWTYPE;
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id;
    v_enrolled NUMBER; v_graded NUMBER; v_sum NUMBER;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
    t_courses NUMBER := 0; t_enrolled NUMBER := 0; t_graded NUMBER := 0; t_sum NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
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
          v_sum := v_sum + r.score;
          CASE reg_util_pkg.letter_grade(r.score)
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;
      t_courses := t_courses + 1;
      t_enrolled := t_enrolled + v_enrolled;
      t_graded := t_graded + v_graded;
      t_sum := t_sum + v_sum;
      DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
      DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor
        || ' | Seats left: ' || reg_util_pkg.seats_left(v_course.course_id));
      DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded || ' | Average: '
        || CASE WHEN v_graded > 0 THEN TO_CHAR(v_sum / v_graded, 'FM990.00') ELSE 'n/a' END
        || ' | A: ' || v_a || ' B: ' || v_b || ' C: ' || v_c || ' D: ' || v_d || ' F: ' || v_f);
    END LOOP;
    CLOSE c_courses;
    IF t_courses = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No course found for this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments') || ': '
        || t_courses || ' course(s) | ' || t_enrolled || ' enrollment(s) | '
        || t_graded || ' graded | Average: '
        || CASE WHEN t_graded > 0 THEN TO_CHAR(t_sum / t_graded, 'FM990.00') ELSE 'n/a' END);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;
      RAISE;
  END course_report;

END report_pkg;
/

-- 4.1: compare with your Phase 0 tuition baseline
SELECT s.student_id, s.first_name || ' ' || s.last_name AS full_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- 4.2 and 4.3
BEGIN
  report_pkg.student_transcript(1001);
  report_pkg.course_report('Computer Science');
END;
/