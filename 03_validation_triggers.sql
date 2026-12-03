
--Phase 2: 03_validation_triggers.sql
-- ===========================================
-- TRIGGER : trg_students_validate
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  :NEW.email      := LOWER(TRIM(:NEW.email));
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_student_active;
  END IF;

  -- e-mail must contain '@' and a '.' after it
  IF :NEW.email IS NOT NULL
     AND (INSTR(:NEW.email, '@') = 0
          OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@')) = 0) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid e-mail ' || :NEW.email);
  END IF;

  IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status ' || :NEW.status);
  END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN :NEW.enrollment_date := TRUNC(SYSDATE); END IF;
  IF :NEW.status IS NULL THEN :NEW.status := reg_constants_pkg.c_enrollment_active; END IF;

  -- MAX() returns NULL (no error) when the row does not exist: the foreign keys
  -- reject unknown students and courses, so we do not repeat that check.
  SELECT MAX(status), MAX(gpa) INTO v_status, v_gpa
  FROM   students WHERE student_id = :NEW.student_id;
  SELECT MAX(course_code) INTO v_code
  FROM   courses WHERE course_id = :NEW.course_id;

  -- R3: only Active students
  IF v_status IS NOT NULL AND v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;

  -- R11: 500-level courses need a GPA of at least 3.0
  IF v_code IS NOT NULL
     AND SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = reg_constants_pkg.c_advanced_level
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' needs GPA ' || reg_constants_pkg.c_min_gpa_advanced
                                || ', student has ' || NVL(TO_CHAR(v_gpa), 'none'));
  END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  -- R6: the grade cannot be changed on its own
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE')
     AND NVL(:NEW.grade, '~') <> NVL(:OLD.grade, '~') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'change the score instead of the grade');
  END IF;

  -- R5: validate, round, and always derive the grade from the score
  IF INSERTING OR UPDATING('SCORE') THEN
    IF :NEW.score IS NOT NULL THEN
      IF :NEW.score < reg_constants_pkg.c_min_score
         OR :NEW.score > reg_constants_pkg.c_max_score THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score ' || :NEW.score || ' is outside '
                                    || reg_constants_pkg.c_min_score || '-'
                                    || reg_constants_pkg.c_max_score);
      END IF;
      :NEW.score := reg_util_pkg.round_score(:NEW.score);
      :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
      :NEW.grade := NULL;      -- NULL score -> NULL grade
    END IF;
  END IF;
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = :OLD.course_id;
    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
    END IF;
  ELSIF UPDATING THEN
    SELECT COUNT(*) INTO v_count FROM enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;
    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ' has ' || v_count
                                  || ' Active enrollments, new capacity ' || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/

--  TESTING
SET SERVEROUTPUT ON
DECLARE
  PROCEDURE try(p_label VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE(p_label || ': OK, no error');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(p_label || ': ' || SQLERRM);
  END try;
BEGIN
  try('status Expelled',  'UPDATE students SET status = ''Expelled'' WHERE student_id = 1001');
  try('score 105',        'UPDATE enrollments SET score = 105 WHERE enrollment_id = 5');
  try('grade alone',      'UPDATE enrollments SET grade = ''A'' WHERE enrollment_id = 5');
  try('delete course',    'DELETE FROM courses WHERE course_id = 101');
  try('GPA too low',      'INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollment_seq.NEXTVAL, 1016, 110)');
  try('score rounding',   'UPDATE enrollments SET score = 87.3 WHERE enrollment_id = 3');
  FOR r IN (SELECT score, grade FROM enrollments WHERE enrollment_id = 3) LOOP
    DBMS_OUTPUT.PUT_LINE('enrollment 3 now: ' || r.score || ' ' || r.grade);
  END LOOP;
  ROLLBACK;
END;
/
