-- ============================================================
-- Script 03 - Phase 2: Row-level validation triggers (BEFORE)
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Needs: trg_support_pkg (script 02), reg_constants_pkg and
--        reg_util_pkg (Assignment 5)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 2.1: What the task asks: clean the names and the e-mail by
-- assigning to :NEW (TRIM, INITCAP, LOWER), give a missing status the
-- value 'Active', and reject an invalid e-mail or status with -20101.
-- My approach: a BEFORE ROW trigger is the only kind that can change
-- :NEW before the row is stored. The cleaning is done first, then the
-- checks run on the clean values. An e-mail is valid when it has an '@'
-- and a '.' after the '@'. A NULL e-mail is allowed (the column is
-- nullable); only a wrong one is rejected. The errors go through
-- trg_support_pkg.raise_error, and 'Active' comes from the Assignment 5
-- constants package.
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
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 2.2: What the task asks: fill a missing enrollment_date and status
-- (R2); look up the student's status and GPA and the course code; reject
-- the insert if the student is not Active (-20102) or if the course is a
-- 500-level course and the GPA is below 3.0 (-20109). The foreign keys
-- already reject unknown students and courses.
-- My approach: the two lookups read STUDENTS and COURSES, which are
-- other tables, so this row trigger is allowed to query them. If a
-- lookup finds nothing, the variable stays NULL and the checks are
-- skipped, so the foreign key gives its normal error and I do not repeat
-- that check. The first digit of the number in the course code decides
-- the level (CS501 -> 5). The level, the minimum GPA and the status come
-- from reg_constants_pkg. The capacity rule (R4) is NOT here: it needs
-- the other rows of ENROLLMENTS (see trg_enrollments_capacity).
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := TRUNC(SYSDATE);
  END IF;
  IF :NEW.status IS NULL THEN
    :NEW.status := reg_constants_pkg.c_enrollment_active;
  END IF;

  -- lookups (NULL when the student or the course does not exist)
  BEGIN
    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      v_status := NULL;
  END;

  BEGIN
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      v_code := NULL;
  END;

  -- R3
  IF v_status IS NOT NULL
     AND v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                'student ' || :NEW.student_id
                                || ' has status ' || v_status);
  END IF;

  -- R11
  IF v_code IS NOT NULL
     AND TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = reg_constants_pkg.c_advanced_level
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                v_code || ' needs a GPA of at least '
                                || reg_constants_pkg.c_min_gpa_advanced
                                || ' and student ' || :NEW.student_id
                                || ' has ' || NVL(TO_CHAR(v_gpa), 'no GPA'));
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
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 2.3: What the task asks: use INSERTING and UPDATING('GRADE') /
-- UPDATING('SCORE'); reject a statement that changes the grade without
-- changing the score (-20105); reject a score outside 0 to 100 (-20104);
-- otherwise round the score with reg_util_pkg.round_score and set
-- :NEW.grade with reg_util_pkg.letter_grade.
-- My approach: UPDATING('GRADE') is true when the SET list contains the
-- grade, UPDATING('SCORE') when it contains the score (even if the value
-- stays the same). So "grade without score" is UPDATING('GRADE') and not
-- UPDATING('SCORE'); I only reject it when the value really differs. On
-- an INSERT the grade is never trusted: it is always derived from the
-- score. Because the trigger always sets :NEW.grade at the end, even a
-- statement like SET score = score repairs a wrong old grade.
-- The trigger never reads a table, so it cannot cause ORA-04091.
-- FOLLOWS makes the order between the two BEFORE ROW INSERT triggers
-- fixed: trg_enrollments_before_insert first, then this one.
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: the grade cannot be changed on its own
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE')
     AND NVL(:NEW.grade, '~') <> NVL(:OLD.grade, '~') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :OLD.enrollment_id
                                || ': grade ' || NVL(:OLD.grade, 'NULL')
                                || ' -> ' || NVL(:NEW.grade, 'NULL'));
  END IF;

  -- R5: the range
  IF :NEW.score IS NOT NULL
     AND (:NEW.score < reg_constants_pkg.c_score_min
          OR :NEW.score > reg_constants_pkg.c_score_max) THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                'score ' || :NEW.score || ' is outside '
                                || reg_constants_pkg.c_score_min || ' to '
                                || reg_constants_pkg.c_score_max);
  END IF;

  -- R5 and R6: rounded score, grade always derived from it
  IF INSERTING OR UPDATING('SCORE') OR UPDATING('GRADE') THEN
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
-- Author  : ITURINDE Ange | ID: 20251SEN077
-- ===========================================
-- TASK 2.4: What the task asks: use DELETING and UPDATING; reject the
-- deletion of a course that has any enrollments (-20106), with a clear
-- message instead of ORA-02292; reject a new max_students lower than the
-- current number of Active enrollments (-20107).
-- My approach: one trigger, two events. For DELETING it counts ALL the
-- enrollments of the course (any status). For UPDATING('MAX_STUDENTS') it
-- counts only the Active ones. The trigger reads ENROLLMENTS, not
-- COURSES, so it is not mutating.
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :OLD.course_code || ' still has '
                                  || v_count || ' enrollment(s)');
    END IF;

  ELSIF UPDATING('MAX_STUDENTS') THEN
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :OLD.course_code || ' has ' || v_count
                                  || ' Active enrollments, new capacity is '
                                  || :NEW.max_students);
    END IF;
  END IF;
END trg_courses_protect;
/
SHOW ERRORS

-- ============================================================
-- Status of the four triggers of this phase
-- ============================================================
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER BY table_name, trigger_name;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type = 'TRIGGER'
AND    object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER BY object_name;