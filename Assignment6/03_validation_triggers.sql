-- =====================================================================
-- 03_validation_triggers.sql   (Phase 2: BEFORE row-level triggers)
-- ASSUMPTIONS: reg_util_pkg.letter_grade(p_score NUMBER) RETURN VARCHAR2
--              reg_util_pkg.round_score (p_score NUMBER) RETURN NUMBER
--              STUDENTS has a GPA column named gpa; COURSES has course_code.
-- =====================================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
  v_at NUMBER;
BEGIN
  -- Clean the data by assigning to :NEW
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  :NEW.status     := INITCAP(TRIM(:NEW.status));

  -- Default status
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- E-mail must contain '@' and a '.' somewhere after it
  v_at := NVL(INSTR(:NEW.email, '@'), 0);
  IF v_at = 0 OR INSTR(:NEW.email, '.', v_at) = 0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid e-mail "' || :NEW.email || '"');
  END IF;

  -- Status must be one of the four allowed values
  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status "' || :NEW.status || '"');
  END IF;
END trg_students_validate;
/
SHOW ERRORS TRIGGER trg_students_validate

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  c_min_gpa_500 CONSTANT NUMBER := 3.0;
  v_status      students.status%TYPE;
  v_gpa         students.gpa%TYPE;
  v_code        courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  -- Look up student and course (unknown ids are rejected by the foreign keys)
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students WHERE student_id = :NEW.student_id;
    SELECT course_code INTO v_code
    FROM   courses  WHERE course_id  = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN;   -- let the FK produce its own error
  END;

  -- R3: only Active students
  IF v_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' has status ' || v_status);
  END IF;

  -- R11: 500-level courses need GPA >= 3.0
  IF REGEXP_LIKE(v_code, '^[A-Za-z]+5[0-9]{2}$')
     AND NVL(v_gpa, 0) < c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        'student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'NULL')
        || ' for ' || v_code);
  END IF;
END trg_enrollments_before_insert;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- FOLLOWS makes the firing order deterministic (before_insert first).
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: grade can only change through the score
  IF UPDATING THEN
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
          'enrollment ' || :OLD.enrollment_id);
    ELSIF UPDATING('GRADE') AND UPDATING('SCORE')
          AND DECODE(:NEW.score, :OLD.score, 1, 0) = 1      -- score unchanged
          AND DECODE(:NEW.grade, :OLD.grade, 1, 0) = 0 THEN -- grade changed
      trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
          'enrollment ' || :OLD.enrollment_id);
    END IF;
  END IF;

  -- R5: range check, rounding, derived grade
  IF :NEW.score IS NOT NULL THEN
    IF :NEW.score < 0 OR :NEW.score > 100 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
          'score ' || :NEW.score || ' is outside 0..100');
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  ELSE
    :NEW.grade := NULL;
  END IF;
END trg_enrollments_score;
/
SHOW ERRORS TRIGGER trg_enrollments_score

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
-- Row-level is safe: it reads ENROLLMENTS, not COURSES.
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count PLS_INTEGER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments WHERE course_id = :OLD.course_id;
    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
          :OLD.course_code || ' has ' || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id AND status = 'Active';
    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
          :OLD.course_code || ' has ' || v_count || ' Active enrollment(s), new max is '
          || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS TRIGGER trg_courses_protect
