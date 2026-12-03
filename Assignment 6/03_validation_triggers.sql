-- ===========================================
-- FILE: 03_validation_triggers.sql
-- PHASE: 2 - BEFORE Row-Level Validation Triggers
-- Purpose: enforce R1, R2, R3, R5, R6, R9 and R11.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON

PROMPT =========================================================
PROMPT PHASE 2 - BEFORE ROW-LEVEL VALIDATION TRIGGERS
PROMPT =========================================================

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Uwase helene Lissa | ID: 29009
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
    -- R1: trim and proper-case the names.
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));

    -- R1: e-mail is stored in lower case.
    IF :NEW.email IS NULL
       OR INSTR(:NEW.email, '@') <= 1
       OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'E-mail must contain @ and a . after @'
        );
    END IF;

    :NEW.email := LOWER(TRIM(:NEW.email));

    -- R1: missing status becomes Active.
    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- R1: only the four specified statuses are allowed.
    IF :NEW.status NOT IN
       ('Active', 'Inactive', 'Suspended', 'Graduated')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid status: ' || :NEW.status
        );
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Uwase Helene Lissa | ID: 29009
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
    v_level_number   NUMBER;
BEGIN
    -- R2: fill missing enrollment date and status.
    IF :NEW.enrollment_date IS NULL THEN
        :NEW.enrollment_date := SYSDATE;
    END IF;

    IF :NEW.status IS NULL THEN
        :NEW.status := 'Active';
    END IF;

    -- Foreign keys already reject unknown student/course IDs.
    SELECT status, gpa
    INTO v_student_status, v_student_gpa
    FROM students
    WHERE student_id = :NEW.student_id;

    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = :NEW.course_id;

    -- R3: only Active students may be enrolled.
    IF v_student_status <> 'Active' THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student ' || :NEW.student_id ||
            ' has status ' || v_student_status
        );
    END IF;

    -- R11: 500-level courses require GPA >= 3.0.
    v_level_number :=
        TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+'));

    IF v_level_number >= reg_constants_pkg.c_500_level
       AND NVL(v_student_gpa, 0) < reg_constants_pkg.c_500_min_gpa
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'Student ' || :NEW.student_id ||
            ' GPA ' || NVL(TO_CHAR(v_student_gpa), 'NULL') ||
            ' is below ' ||
            TO_CHAR(reg_constants_pkg.c_500_min_gpa) ||
            ' for ' || v_course_code
        );
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Uwase Helene Lissa | ID: 29009
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: a grade cannot be changed by itself.
    IF UPDATING('GRADE')
       AND NOT UPDATING('SCORE')
       AND NVL(:NEW.grade, '<<NULL>>') <> NVL(:OLD.grade, '<<NULL>>')
    THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Change the score instead'
        );
    END IF;

    -- R5: validate the score.
    IF :NEW.score IS NOT NULL THEN
        IF :NEW.score < reg_constants_pkg.c_score_min
           OR :NEW.score > reg_constants_pkg.c_score_max
        THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score ' || TO_CHAR(:NEW.score) ||
                ' must be between ' ||
                TO_CHAR(reg_constants_pkg.c_score_min) ||
                ' and ' ||
                TO_CHAR(reg_constants_pkg.c_score_max)
            );
        END IF;

        -- R5: store the score at the nearest 0.5.
        :NEW.score := reg_util_pkg.round_score(:NEW.score);

        -- R5: always derive the grade from the score.
        :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
    ELSE
        -- R5: NULL score means NULL grade.
        :NEW.grade := NULL;
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Uwase Helene Lissa | ID: 29009
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_enrollment_count NUMBER;
BEGIN
    IF DELETING THEN
        -- R9: reject any course that has enrollments.
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id;

        IF v_enrollment_count > 0 THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                :OLD.course_code ||
                ' has ' || v_enrollment_count ||
                ' enrollment(s)'
            );
        END IF;
    ELSIF UPDATING('MAX_STUDENTS') THEN
        -- R9: the new capacity cannot be below the
        -- current number of Active enrollments.
        SELECT COUNT(*)
        INTO v_enrollment_count
        FROM enrollments
        WHERE course_id = :OLD.course_id
          AND status = 'Active';

        IF :NEW.max_students < v_enrollment_count THEN
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                :OLD.course_code ||
                ' has ' || v_enrollment_count ||
                ' Active enrollment(s)'
            );
        END IF;
    END IF;
END;
/

PROMPT
PROMPT Validation triggers created.
PROMPT
PROMPT Note: R4 is intentionally NOT checked in a row-level
PROMPT ENROLLMENTS trigger. It is checked by the statement-level
PROMPT trigger in 04_audit_cascade_triggers.sql to avoid the
PROMPT mutating-table problem.
