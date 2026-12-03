-- =====================================================================
-- FILE    : 03_validation_triggers.sql           (Phase 2)
-- Purpose : row-level BEFORE triggers that clean and validate data
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Purpose : store names trimmed in proper case and e-mail in lower
--           case, default the status to 'Active', reject an invalid
--           e-mail or status (-20101)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := NVL(INITCAP(TRIM(:NEW.status)), reg_constants_pkg.c_student_active);

    IF NOT trg_support_pkg.is_valid_email(:NEW.email) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'e-mail ''' || :NEW.email || ''' must contain @ and a dot after it');
    END IF;

    IF NOT trg_support_pkg.is_valid_student_status(:NEW.status) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'status ''' || :NEW.status || ''' is not allowed');
    END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Purpose : default enrollment_date and status; only Active students;
--           500-level courses need GPA >= 3.0. Reads STUDENTS and
--           COURSES only (never ENROLLMENTS -> no mutating table).
--           Unknown student / course ids are left to the foreign keys.
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
BEGIN
    -- R2: defaults when not supplied
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := TRUNC(SYSDATE);
    END IF;
    IF :NEW.status IS NULL THEN
        :NEW.status := reg_constants_pkg.c_enrollment_active;
    END IF;

    BEGIN
        SELECT status, gpa INTO v_status, v_gpa
          FROM students WHERE student_id = :NEW.student_id;
        SELECT course_code INTO v_code
          FROM courses WHERE course_id = :NEW.course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN;     -- the foreign key will reject the row
    END;

    -- R3
    IF v_status <> reg_constants_pkg.c_student_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    -- R11
    IF trg_support_pkg.is_restricted_course(v_code)
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_restricted THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'none')
            || ', ' || v_code || ' needs ' || reg_constants_pkg.c_min_gpa_restricted);
    END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Purpose : reject a grade changed without its score (-20105) and a
--           score outside 0-100 (-20104); round the score to 0.5 and
--           always derive the grade from it (NULL score -> NULL grade)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: grade changed on its own (score not in the SET list)
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE')
       AND (   (:NEW.grade <> :OLD.grade)
            OR (:NEW.grade IS NULL AND :OLD.grade IS NOT NULL)
            OR (:NEW.grade IS NOT NULL AND :OLD.grade IS NULL)) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :OLD.enrollment_id || ' grade '
            || NVL(:OLD.grade, '-') || ' -> ' || NVL(:NEW.grade, '-'));
    END IF;

    -- R5: range check (on INSERT or when the score is set)
    IF (INSERTING OR UPDATING('SCORE'))
       AND (   :NEW.score < reg_constants_pkg.c_score_min
            OR :NEW.score > reg_constants_pkg.c_score_max) THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
            'score ' || :NEW.score || ' must be between '
            || reg_constants_pkg.c_score_min || ' and ' || reg_constants_pkg.c_score_max);
    END IF;

    -- R5: round the score, derive the grade
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Purpose : a course with enrollments cannot be deleted (-20106,
--           instead of ORA-02292); max_students cannot go below the
--           current number of Active enrollments (-20107).
--           Reads ENROLLMENTS, not COURSES -> no mutating table.
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count PLS_INTEGER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*) INTO v_count
          FROM enrollments WHERE course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_count || ' enrollments');
        END IF;

    ELSIF UPDATING THEN
        SELECT COUNT(*) INTO v_count
          FROM enrollments
         WHERE course_id = :NEW.course_id
           AND status    = reg_constants_pkg.c_enrollment_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :NEW.course_code || ' has ' || v_count || ' Active enrollments, cannot set '
                || :NEW.max_students || ' seats');
        END IF;
    END IF;
END trg_courses_protect;
/

-- Verify
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 WHERE trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
 ORDER BY table_name, trigger_name;

SELECT object_name, status FROM user_objects
 WHERE object_type = 'TRIGGER' ORDER BY object_name;
