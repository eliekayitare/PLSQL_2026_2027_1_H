-- =====================================================================
-- Assignment 6 | Phase 2 : Row-level validation triggers (BEFORE)
-- Author : [kibibi consolee] | ID: [20251SEN208]
-- =====================================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Purpose : clean names and e-mail, default the status, reject bad
--           e-mail or status with error -20101
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at PLS_INTEGER;
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- a NULL e-mail is left alone (old rows may have none); a filled one must be valid
  IF :NEW.email IS NOT NULL THEN
    v_at := INSTR(:NEW.email, '@');
    IF v_at = 0 OR INSTR(:NEW.email, '.', v_at) = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'e-mail "' || :NEW.email || '" must contain @ and a . after it');
    END IF;
  END IF;

  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'status "' || :NEW.status || '" is not allowed');
  END IF;
END trg_students_validate;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Purpose : default date/status, student must be Active, 500-level
--           courses need GPA >= 3.0
-- Author  : [kibibi consolee] | ID: [20251SEN208]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  c_min_gpa_500 CONSTANT NUMBER := 3.0;
  v_stu_status  students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_code        courses.course_code%TYPE;
BEGIN
  -- R2
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- look up student and course (other tables, so no mutating problem)
  BEGIN
    SELECT s.status, s.gpa
    INTO   v_stu_status, v_gpa
    FROM   students s
    WHERE  s.student_id = :NEW.student_id;

    SELECT c.course_code
    INTO   v_code
    FROM   courses c
    WHERE  c.course_id = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN;   -- the foreign keys will reject unknown student/course
  END;

  -- R3
  IF v_stu_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id || ' is ' || v_stu_status);
  END IF;

  -- R11 : 500-level = the number in the course code is 500..599
  IF TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) = 5
     AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' needs GPA ' || c_min_gpa_500 ||
                                ', student ' || :NEW.student_id || ' has ' || NVL(TO_CHAR(v_gpa), 'none'));
  END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Purpose : validate score, round it to 0.5, always derive the grade,
--           refuse a grade change without a score change
-- Note    : FOLLOWS trg_enrollments_before_insert so the order is fixed
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id);
  END IF;

  -- R5
  IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                'score ' || :NEW.score);
  END IF;

  IF :NEW.score IS NULL THEN
    :NEW.grade := NULL;
  ELSIF INSERTING OR UPDATING('SCORE') THEN
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  END IF;
END trg_enrollments_score;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Purpose : no delete when enrollments exist; max_students may not go
--           below the current number of Active enrollments
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_cnt PLS_INTEGER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments e
    WHERE  e.course_id = :OLD.course_id;

    IF v_cnt > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' has ' || v_cnt || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments e
    WHERE  e.course_id = :OLD.course_id
    AND    e.status    = 'Active';

    IF :NEW.max_students < v_cnt THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ' has ' || v_cnt ||
                                  ' Active enrollments, new max is ' || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS