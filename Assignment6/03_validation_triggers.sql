-- ============================================================
-- FILE    : 03_validation_triggers.sql           (Phase 2)
-- Purpose : BEFORE / ROW triggers that clean and validate each
--           row before it is written (R1, R2, R3, R5, R6, R9, R11)
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : store names trimmed in proper case and the e-mail in
--           lower case; default the status to 'Active'; reject an
--           invalid e-mail or status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
  BEFORE INSERT OR UPDATE ON students
  FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  -- clean the data by assigning to :NEW
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  :NEW.status     := NVL(TRIM(:NEW.status), reg_constants_pkg.c_student_active);

  -- e-mail: must contain '@' and a '.' somewhere after it
  IF :NEW.email IS NOT NULL THEN
    v_at := INSTR(:NEW.email, '@');
    IF v_at = 0 OR INSTR(:NEW.email, '.', v_at + 1) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
        'e-mail ''' || :NEW.email || ''' needs an @ followed by a dot');
    END IF;
  END IF;

  -- status: one of the four allowed values
  IF NOT trg_support_pkg.is_valid_student_status(:NEW.status) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
      'status ''' || :NEW.status || ''' must be Active, Inactive, Suspended or Graduated');
  END IF;
END trg_students_validate;
/
SHOW ERRORS TRIGGER trg_students_validate

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : fill in a missing date and status; reject a student
--           who is not Active, or a 500-level course for a GPA
--           below 3.0. Unknown students/courses are left to the
--           foreign keys.
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
  BEFORE INSERT ON enrollments
  FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_level  NUMBER;
BEGIN
  -- R2: defaults
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
  :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_enrollment_active);

  -- look up the student and the course (other tables, so no
  -- mutating-table problem). If either does not exist, the
  -- foreign key rejects the row after this trigger.
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
      FROM students
     WHERE student_id = :NEW.student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN;
  END;

  BEGIN
    SELECT course_code INTO v_code
      FROM courses
     WHERE course_id = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN;
  END;

  -- R3
  IF v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
      'student ' || :NEW.student_id || ' has status ' || v_status);
  END IF;

  -- R11: level = hundreds of the number in the code (CS501 -> 500)
  v_level := TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) * 100;
  IF v_level = reg_constants_pkg.c_course_level_500
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
      v_code || ' needs a GPA of ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0')
      || ', student ' || :NEW.student_id || ' has '
      || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none'));
  END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : the grade is always derived from the score: reject a
--           grade changed on its own and a score outside 0-100,
--           otherwise round the score and set the grade
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
  BEFORE INSERT OR UPDATE OF score, grade ON enrollments
  FOR EACH ROW
BEGIN
  -- R6: an UPDATE that names the grade but not the score
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
      'enrollment ' || :OLD.enrollment_id || ' - change the score, not the grade');
  END IF;

  -- R5: range check (INSERTING or UPDATING('SCORE'))
  IF :NEW.score IS NOT NULL
     AND (:NEW.score < reg_constants_pkg.c_score_min
          OR :NEW.score > reg_constants_pkg.c_score_max) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
      'score ' || :NEW.score || ' is outside '
      || reg_constants_pkg.c_score_min || '-' || reg_constants_pkg.c_score_max);
  END IF;

  -- R5: round, then derive the grade (NULL score -> NULL grade)
  :NEW.score := reg_util_pkg.round_score(:NEW.score);
  :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/
SHOW ERRORS TRIGGER trg_enrollments_score

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : a course with enrollments cannot be deleted (clear
--           message instead of ORA-02292), and max_students cannot
--           go below the current number of Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Christian KARURANGA | ID: 27839
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
  BEFORE DELETE OR UPDATE OF max_students ON courses
  FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  -- ENROLLMENTS is another table, so querying it here is safe
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count
      FROM enrollments
     WHERE course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
        :OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
      FROM enrollments
     WHERE course_id = :OLD.course_id
       AND status    = reg_constants_pkg.c_enrollment_active;

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ' has ' || v_count || ' Active enrollments, max_students '
        || :NEW.max_students || ' is too low');
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS TRIGGER trg_courses_protect

COLUMN trigger_name FORMAT A30
SELECT trigger_name, table_name, status
  FROM user_triggers
 WHERE trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
 ORDER BY table_name, trigger_name;
