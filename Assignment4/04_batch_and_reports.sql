-- ============================================================
-- Script 04 - Phase 3: Batch processing and reports with cursors
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed    OUT NUMBER,
--           p_unchanged  OUT NUMBER
-- Rules   : R7, R8, R9
-- Author  : ITURINDE Ange| ID: 20251SEN077
-- ===========================================
-- What the task asks: a cursor FOR loop over all Active students; call
-- pr_recalculate_gpa for each student who has at least p_min_graded graded
-- courses; count how many GPAs changed and how many stayed the same.
-- My approach: the cursor query also counts each student's graded courses
-- (scalar subquery), so the loop can skip students below p_min_graded.
-- I call pr_recalculate_gpa instead of repeating the R7 logic and compare
-- the old and new GPA it returns. NVL protects the comparison against NULL.
-- Students that are skipped are not counted in either number.
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR rec IN (SELECT s.student_id,
                     (SELECT COUNT(*)
                      FROM   enrollments e
                      WHERE  e.student_id = s.student_id
                      AND    e.score IS NOT NULL) AS graded
              FROM   students s
              WHERE  s.status = 'Active'
              ORDER BY s.student_id)
  LOOP
    IF rec.graded >= p_min_graded THEN
      pr_recalculate_gpa(rec.student_id, v_old, v_new);
      IF NVL(v_new, -1) <> NVL(v_old, -1) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- TEST 3.1: calling pr_recalculate_all_gpas twice
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: call it once with the default and once with named
-- notation (p_min_graded => 3), and compare the numbers with the Phase 0
-- GPA check.
-- My approach: p_min_graded is the FIRST parameter and has a default, so a
-- positional call like pr_recalculate_all_gpas(v_c, v_u) would put v_c into
-- p_min_graded by mistake. So for the default call I name the two OUT
-- parameters. Each call is followed by ROLLBACK so the GPAs go back to
-- their original values: the Phase 4 test expects the original data
-- (for example student 1001 starting at 3.80) and the second call here must
-- start from the same data as the first one.
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- Call 1: default p_min_graded (= 1)
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed = ' || v_changed ||
                       ', unchanged = ' || v_unchanged);
  ROLLBACK;

  -- Call 2: named notation, at least 3 graded courses
  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed = ' || v_changed ||
                       ', unchanged = ' || v_unchanged);
  ROLLBACK;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report of courses, seats, scores and grade distribution
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules   : R3, R6 (through fn_seats_left and fn_letter_grade)
-- Author  : ITURINDE Ange | ID: 20251077
-- ===========================================
-- What the task asks: an explicit OUTER cursor (OPEN, FETCH, CLOSE) over the
-- courses of the department and an INNER cursor with a parameter
-- (p_course_id) over each course's enrollments. For each course print code,
-- name, instructor, seats left, number graded, average score and the A-F
-- distribution (CASE inside the inner loop), then a department total line.
-- My approach: the outer cursor is handled by hand with a LOOP / FETCH /
-- EXIT WHEN %NOTFOUND / CLOSE. The inner cursor takes the course id as a
-- parameter and is opened with a FOR loop for every course. Inside it I
-- count graded enrollments, add up the scores and use a CASE on
-- fn_letter_grade(score) to count A, B, C, D and F. Seats left come from
-- fn_seats_left (no repeated logic). The "department is NULL OR equals"
-- condition makes one cursor work for one department or for all of them.
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL
) IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL
       OR  department = p_department
    ORDER BY course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT enrollment_id, score
    FROM   enrollments
    WHERE  course_id = p_course_id;

  v_course       c_courses%ROWTYPE;
  v_enrolled     NUMBER;
  v_graded       NUMBER;
  v_sum          NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
  v_tot_courses  NUMBER := 0;
  v_tot_enrolled NUMBER := 0;
  v_tot_graded   NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('===== Course Report: ' ||
                       NVL(p_department, 'All departments') || ' =====');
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
        CASE fn_letter_grade(r.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE NULL;
        END CASE;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor ||
                         ' | Seats left: ' || fn_seats_left(v_course.course_id));
    DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded || ' | Average score: ' ||
      CASE WHEN v_graded = 0 THEN 'n/a'
           ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
    DBMS_OUTPUT.PUT_LINE('  Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                         ' D=' || v_d || ' F=' || v_f);

    v_tot_courses  := v_tot_courses + 1;
    v_tot_enrolled := v_tot_enrolled + v_enrolled;
    v_tot_graded   := v_tot_graded + v_graded;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('----- Total (' || NVL(p_department, 'All departments') ||
                       '): ' || v_tot_courses || ' courses, ' ||
                       v_tot_enrolled || ' enrollments, ' ||
                       v_tot_graded || ' graded -----');
END pr_course_report;
/

-- ===========================================
-- TEST 3.2: calling pr_course_report three ways
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- What the task asks: positional notation for 'Computer Science', named
-- notation for 'English', and once with no argument.
-- My approach: three calls in one block. The report only reads data, so
-- there is nothing to roll back.
BEGIN
  pr_course_report('Computer Science');           
  pr_course_report(p_department => 'English');    
  pr_course_report;                               
END;
/