SET SERVEROUTPUT ON
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPA for all Active students with enough graded courses
-- Params : p_min_graded IN NUMBER DEFAULT 1,
--          p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules : R7, R8, R9
-- Author : Fiacre Mugisha | ID: 26854
CREATE OR REPLACE PROCEDURE pr_course_report (p_department IN VARCHAR2 DEFAULT NULL)
IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER  BY course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score, grade FROM enrollments WHERE course_id = p_course_id;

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
        CASE r_enr.grade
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
      || ' | Seats left: ' || fn_seats_left(r_course.course_id)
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
END pr_course_report;
/
