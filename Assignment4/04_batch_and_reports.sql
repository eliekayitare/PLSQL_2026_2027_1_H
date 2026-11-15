-- =====================================================================
-- 04_batch_and_reports.sql                            PHASE 3
-- BISAGE ANNAH MELISSA | ID:29800
-- The test calls at the bottom UPDATE real GPAs, so the TEST SCRIPT
-- issues a ROLLBACK after each one (R9). Autocommit must be OFF.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student with enough graded courses
-- Params   : p_min_graded IN  NUMBER DEFAULT 1   (minimum graded courses per student)
--            p_changed    OUT NUMBER             (how many GPAs changed)
--            p_unchanged  OUT NUMBER             (how many stayed the same)
-- Rules    : R7, R8 (through pr_recalculate_gpa)
-- BISAGE ANNAH MELISSA ID:29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER) IS
  c_active CONSTANT students.status%TYPE := 'Active';
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR rec IN (SELECT s.student_id,
                     (SELECT COUNT(*)
                        FROM enrollments e
                       WHERE e.student_id = s.student_id
                         AND e.score IS NOT NULL) AS graded_courses
                FROM students s
               WHERE s.status = c_active
               ORDER BY s.student_id)
  LOOP
    IF rec.graded_courses >= p_min_graded THEN
      pr_recalculate_gpa(rec.student_id, v_old, v_new);
      IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints a report per course (instructor, seats left, graded count,
--            average score, A-F distribution) and a department total
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
--            (NULL means all departments)
-- Rules    : R3 (fn_seats_left), R6 (fn_letter_grade)
-- BISAGE ANNAH MELISSA | ID:29800
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report(
  p_department IN courses.department%TYPE DEFAULT NULL) IS

  -- explicit outer cursor
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
      FROM courses
     WHERE p_department IS NULL OR department = p_department
     ORDER BY course_code;
  v_course c_courses%ROWTYPE;

  -- inner cursor with a parameter
  CURSOR c_enr(p_course_id courses.course_id%TYPE) IS
    SELECT score FROM enrollments WHERE course_id = p_course_id;

  v_enrolled NUMBER;  v_graded NUMBER;  v_sum NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

  t_courses NUMBER := 0;  t_enrolled NUMBER := 0;
  t_graded  NUMBER := 0;  t_sum      NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' ===');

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

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
                         ' | Instructor: ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('   Seats left: ' || fn_seats_left(v_course.course_id) ||
                         ' | Enrolled: ' || v_enrolled ||
                         ' | Graded: ' || v_graded ||
                         ' | Average: ' ||
                         CASE WHEN v_graded = 0 THEN 'n/a'
                              ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
    DBMS_OUTPUT.PUT_LINE('   Grades  A:' || v_a || '  B:' || v_b || '  C:' || v_c ||
                         '  D:' || v_d || '  F:' || v_f);

    t_courses  := t_courses + 1;
    t_enrolled := t_enrolled + v_enrolled;
    t_graded   := t_graded + v_graded;
    t_sum      := t_sum + v_sum;
  END LOOP;
  CLOSE c_courses;

  IF t_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
  ELSE
    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL') || ': ' ||
                         t_courses || ' courses, ' || t_enrolled || ' enrollments, ' ||
                         t_graded || ' graded, average ' ||
                         CASE WHEN t_graded = 0 THEN 'n/a'
                              ELSE TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') END);
  END IF;
END pr_course_report;
/

SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;   -- expect no rows

-- ---------------------------------------------------------------------
-- TEST 3.1: two calls. ROLLBACK between them so both start from the
-- ORIGINAL GPAs and the numbers are comparable.
-- ---------------------------------------------------------------------
DECLARE
  v_changed NUMBER; v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);   -- default p_min_graded
  DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed=' || v_changed ||
                       ', unchanged=' || v_unchanged);
END;
/
ROLLBACK;

DECLARE
  v_changed NUMBER; v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_min_graded => 3,                                     -- named notation
                          p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed=' || v_changed ||
                       ', unchanged=' || v_unchanged);
END;
/
ROLLBACK;

SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;   -- expect 0

-- ---------------------------------------------------------------------
-- TEST 3.2: three calls (read-only)
-- ---------------------------------------------------------------------
BEGIN pr_course_report('Computer Science'); END;            -- positional
/
BEGIN pr_course_report(p_department => 'English'); END;     -- named
/
BEGIN pr_course_report; END;                                -- no argument = all
/