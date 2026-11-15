--Phase 3: Batch Processing and Reports with Cursors
--3.1 pr_recalculate_all_gpas.
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER)
IS
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;
  -- Cursor FOR loop over all Active students, with the number of graded courses of each one
  FOR r IN (SELECT s.student_id,
                   (SELECT COUNT(*) FROM enrollments e
                    WHERE  e.student_id = s.student_id AND e.score IS NOT NULL) AS graded
            FROM   students s
            WHERE  s.status = 'Active'
            ORDER  BY s.student_id) LOOP
    IF r.graded >= p_min_graded THEN
      pr_recalculate_gpa(r.student_id, v_old, v_new);      -- the logic is not repeated here
      IF v_old = v_new THEN
        p_unchanged := p_unchanged + 1;
      ELSE
        p_changed := p_changed + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (p_min_graded = 1): changed = ' || v_changed || ', unchanged = ' || v_unchanged);
  ROLLBACK;
END;
/

--This is for testing the   pr_recalculate_all_gpas procedure
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (p_min_graded => 3): changed = ' || v_changed || ', unchanged = ' || v_unchanged);
  ROLLBACK;
END;
/
--3.2 pr_course_report
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL)
IS
  -- Outer cursor: the courses of the department (all courses when p_department is NULL)
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER  BY course_code;
  v_course c_courses%ROWTYPE;
  -- Inner cursor with a parameter: the scores of one course
  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score FROM enrollments WHERE course_id = p_course_id;
  v_enrolled NUMBER;  v_graded NUMBER;  v_sum NUMBER;
  v_a NUMBER;  v_b NUMBER;  v_c NUMBER;  v_d NUMBER;  v_f NUMBER;
  t_courses NUMBER := 0;  t_enrolled NUMBER := 0;  t_graded NUMBER := 0;  t_sum NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
    v_enrolled := 0;  v_graded := 0;  v_sum := 0;
    v_a := 0;  v_b := 0;  v_c := 0;  v_d := 0;  v_f := 0;
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        CASE fn_letter_grade(r.score)                       -- grade distribution
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE          v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;
    t_courses  := t_courses + 1;
    t_enrolled := t_enrolled + v_enrolled;
    t_graded   := t_graded + v_graded;
    t_sum      := t_sum + v_sum;
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor ||
                         ' | Seats left: ' || fn_seats_left(v_course.course_id));
    DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded || ' | Average: ' ||
                         CASE WHEN v_graded > 0 THEN TO_CHAR(v_sum / v_graded, 'FM990.00') ELSE 'n/a' END ||
                         ' | A: ' || v_a || ' B: ' || v_b || ' C: ' || v_c || ' D: ' || v_d || ' F: ' || v_f);
  END LOOP;
  CLOSE c_courses;
  IF t_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No course found for this department');
  ELSE
    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments') || ': ' || t_courses ||
                         ' course(s) | ' || t_enrolled || ' enrollment(s) | ' || t_graded || ' graded | Average: ' ||
                         CASE WHEN t_graded > 0 THEN TO_CHAR(t_sum / t_graded, 'FM990.00') ELSE 'n/a' END);
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;       -- never leave a cursor open
    RAISE;
END pr_course_report;
/
--And as for testing the report we got this output from the below script
BEGIN
  pr_course_report('Computer Science');
END;
/
BEGIN
  pr_course_report(p_department => 'English');
END;
/
BEGIN
  pr_course_report;
END;
/
