-- Assignment 4 | Phase 3 | Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculate GPAs for qualifying active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1;
--           p_changed OUT NUMBER; p_unchanged OUT NUMBER
-- Rules   : R7, R8, R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
  p_min_graded IN NUMBER DEFAULT 1,
  p_changed OUT NUMBER,
  p_unchanged OUT NUMBER)
IS
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
  v_count NUMBER;
BEGIN
  p_changed := 0;
  p_unchanged := 0;
  FOR student_rec IN (SELECT student_id FROM students
                      WHERE status = 'Active' ORDER BY student_id) LOOP
    SELECT COUNT(*) INTO v_count FROM enrollments
    WHERE student_id = student_rec.student_id AND score IS NOT NULL;
    IF v_count >= p_min_graded THEN
      pr_recalculate_gpa(student_rec.student_id,v_old,v_new);
      IF (v_old IS NULL AND v_new IS NOT NULL) OR
         (v_old IS NOT NULL AND v_new IS NULL) OR
         (v_old <> v_new) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : report course performance with nested cursors
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Rules   : R3 (fn_seats_left), R6 (grade distribution), R9
-- Author  : Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report(
  p_department IN VARCHAR2 DEFAULT NULL)
IS
  CURSOR c_courses IS
    SELECT course_id,course_code,course_name,instructor
    FROM courses
    WHERE p_department IS NULL OR department = p_department
    ORDER BY course_code;
  CURSOR c_enrollments(p_course_id IN courses.course_id%TYPE) IS
    SELECT score,grade FROM enrollments WHERE course_id = p_course_id;
  v_course c_courses%ROWTYPE;
  v_graded NUMBER;
  v_total_score NUMBER;
  v_avg NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
  v_total_courses NUMBER := 0;
  v_total_graded NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department,'ALL'));
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
    v_total_courses := v_total_courses + 1;
    v_graded := 0; v_total_score := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
    FOR e IN c_enrollments(v_course.course_id) LOOP
      IF e.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_total_score := v_total_score + e.score;
        CASE e.grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE NULL;
        END CASE;
      END IF;
    END LOOP;
    v_total_graded := v_total_graded + v_graded;
    IF v_graded > 0 THEN v_avg := ROUND(v_total_score/v_graded,2);
    ELSE v_avg := NULL; END IF;
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
      ' | Instructor: ' || NVL(v_course.instructor,'N/A') ||
      ' | Seats left: ' || NVL(TO_CHAR(fn_seats_left(v_course.course_id)),'N/A'));
    DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded ||
      ' | Average: ' || NVL(TO_CHAR(v_avg),'N/A') ||
      ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
      ' D:' || v_d || ' F:' || v_f);
  END LOOP;
  CLOSE c_courses;
  DBMS_OUTPUT.PUT_LINE('Department total: ' || v_total_courses ||
                       ' course(s), ' || v_total_graded || ' graded enrollment(s)');
EXCEPTION WHEN OTHERS THEN
  IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;
  RAISE;
END;
/

PROMPT === PHASE 3: GPA BATCH TESTS (UNDO CHANGES AFTER TEST) ===
DECLARE
  v_changed NUMBER; v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default threshold: changed=' || v_changed ||
                       ', unchanged=' || v_unchanged);
  -- Restore initial GPAs before the second comparison.
  ROLLBACK;
  pr_recalculate_all_gpas(p_min_graded => 3,
                           p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('At least 3 graded: changed=' || v_changed ||
                       ', unchanged=' || v_unchanged);
  ROLLBACK;
END;
/

PROMPT === PHASE 3: COURSE REPORTS ===
BEGIN
  pr_course_report('Computer Science'); -- positional notation
  pr_course_report(p_department => 'English'); -- named notation
  pr_course_report; -- default argument (all departments)
END;
/
