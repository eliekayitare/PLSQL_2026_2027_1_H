-- ============================================================
-- Assignment 6 - Guarding the Registrar Data (Triggers)
-- Phase 2: Row-level validation triggers (BEFORE)
-- Author : Kwihangana Enock | ID: 20252SEN187
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : cleans names and e-mail, gives a missing status the
--           value 'Active', rejects an invalid e-mail or status
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
DECLARE
    v_at PLS_INTEGER;
BEGIN
    -- clean the values (R1)
    :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
    :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
    :NEW.email      := LOWER(TRIM(:NEW.email));
    :NEW.status     := NVL(TRIM(:NEW.status), reg_constants_pkg.c_status_active);

    -- e-mail: an '@' with text before it, and a '.' after the '@'
    IF :NEW.email IS NOT NULL THEN
        v_at := INSTR(:NEW.email, '@');
        IF v_at <= 1 OR INSTR(:NEW.email, '.', v_at + 2) = 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                'e-mail ' || :NEW.email || ' needs an @ and a . after it');
        END IF;
    END IF;

    -- status: one of the four allowed values
    IF :NEW.status NOT IN (reg_constants_pkg.c_status_active,
                           'Inactive', 'Suspended', 'Graduated') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'status ' || :NEW.status
            || ' is not Active, Inactive, Suspended or Graduated');
    END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : fills a missing enrollment date and status, and only
--           lets Active students enroll; 500-level courses need
--           the minimum GPA
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Note    : reads STUDENTS and COURSES only, never ENROLLMENTS
--           (no mutating-table error). Unknown students or courses
--           are rejected by the foreign keys, so the lookups
--           below always find a row.
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    -- R2: defaults
    :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
    :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_status_active);

    SELECT status, gpa
    INTO   v_status, v_gpa
    FROM   students
    WHERE  student_id = :NEW.student_id;

    SELECT course_code
    INTO   v_course_code
    FROM   courses
    WHERE  course_id = :NEW.course_id;

    -- R3: only Active students
    IF v_status != reg_constants_pkg.c_status_active THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :NEW.student_id || ' is ' || v_status);
    END IF;

    -- R11: 500-level course (first digit of the number is 5)
    IF TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]'))
           = reg_constants_pkg.c_restricted_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            v_course_code || ' needs '
            || TO_CHAR(reg_constants_pkg.c_min_gpa_500_level, 'FM0.00')
            || ', student ' || :NEW.student_id || ' has '
            || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'no GPA'));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL;   -- unknown student/course: the foreign key rejects the row
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : the grade can only change through the score; the
--           score is checked and rounded, and the grade is always
--           derived from it
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
    -- R6: an UPDATE that names grade but not score
    IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :OLD.enrollment_id || ' grade '
            || NVL(:OLD.grade, 'NULL') || ' -> ' || NVL(:NEW.grade, 'NULL'));
    END IF;

    -- R5: range
    IF :NEW.score < reg_constants_pkg.c_score_min
       OR :NEW.score > reg_constants_pkg.c_score_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
            'score ' || :NEW.score || ' must be between '
            || reg_constants_pkg.c_score_min || ' and '
            || reg_constants_pkg.c_score_max);
    END IF;

    -- R5: round, then derive the grade (NULL score -> NULL grade)
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : a course with enrollments cannot be deleted, and its
--           max_students cannot drop below its Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Note    : reads ENROLLMENTS, not COURSES (no mutating table)
-- Author  : Kwihangana Enock | ID: 20252SEN187
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
    v_count PLS_INTEGER;
BEGIN
    IF DELETING THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :OLD.course_id;

        IF v_count > 0 THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
        END IF;

    ELSIF UPDATING THEN
        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = :NEW.course_id
        AND    status    = reg_constants_pkg.c_status_active;

        IF :NEW.max_students < v_count THEN
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :NEW.course_code || ' has ' || v_count
                || ' Active enrollments, max_students cannot be '
                || :NEW.max_students);
        END IF;
    END IF;
END trg_courses_protect;
/

-- ------------------------------------------------------------
-- Proof 1: the four triggers exist and are ENABLED / VALID
-- ------------------------------------------------------------
COLUMN trigger_name      FORMAT A30
COLUMN table_name        FORMAT A12
COLUMN trigger_type      FORMAT A16
COLUMN triggering_event  FORMAT A24
SELECT t.trigger_name, t.table_name, t.trigger_type, t.triggering_event,
       t.status, o.status AS valid
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name
                      AND o.object_type = 'TRIGGER'
WHERE  t.trigger_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                          'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
ORDER  BY t.table_name, t.trigger_name;

-- ------------------------------------------------------------
-- Proof 2: quick test of every trigger, undone with ROLLBACK
-- (the complete test is the Go-Live test in Phase 5)
-- ------------------------------------------------------------
DECLARE
    v_id    NUMBER;
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
    v_email students.email%TYPE;
    v_stat  students.status%TYPE;
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
    v_date  enrollments.enrollment_date%TYPE;

    -- prints PASS when the error is the expected one; only the
    -- first line of SQLERRM is shown (the rest is the call stack)
    PROCEDURE expect (p_test IN VARCHAR2, p_code IN PLS_INTEGER) IS
        v_msg VARCHAR2(4000) := SQLERRM;
    BEGIN
        v_msg := SUBSTR(v_msg, 1, INSTR(v_msg || CHR(10), CHR(10)) - 1);
        IF SQLCODE = p_code THEN
            DBMS_OUTPUT.PUT_LINE(p_test || ' PASS: ' || v_msg);
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_test || ' FAIL: ' || v_msg);
        END IF;
    END expect;
BEGIN
    -- trg_students_validate: cleaning and default status
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, '  jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id, first_name, last_name, email, status
    INTO v_id, v_first, v_last, v_email, v_stat;
    DBMS_OUTPUT.PUT_LINE('T1 students insert stored: ' || v_first || ' / ' || v_last
                         || ' / ' || v_email || ' / ' || v_stat);

    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Bad', 'Mail', 'bad.mail-at-email');
        DBMS_OUTPUT.PUT_LINE('T2 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T2 invalid e-mail  ', trg_support_pkg.c_err_invalid_student);
    END;

    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('T3 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T3 invalid status  ', trg_support_pkg.c_err_invalid_student);
    END;

    -- trg_enrollments_before_insert: defaults, R3, R11
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id, enrollment_date, status INTO v_id, v_date, v_stat;
    DBMS_OUTPUT.PUT_LINE('T4 enrollment ' || v_id || ' stored with date '
                         || TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_stat);

    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('T5 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T5 student inactive', trg_support_pkg.c_err_student_not_active);
    END;

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('T6 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T6 GPA too low     ', trg_support_pkg.c_err_gpa_too_low);
    END;

    -- trg_enrollments_score: rounding + grade, R5, R6
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id
    RETURNING score, grade INTO v_score, v_grade;
    DBMS_OUTPUT.PUT_LINE('T7 score 87.3 stored as ' || v_score || ' (' || v_grade || ')');

    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('T8 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T8 invalid score   ', trg_support_pkg.c_err_invalid_score);
    END;

    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('T9 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T9 grade change    ', trg_support_pkg.c_err_grade_change);
    END;

    -- trg_courses_protect: R9
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('T10 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T10 course in use  ', trg_support_pkg.c_err_course_in_use);
    END;

    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('T11 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN expect('T11 capacity too low', trg_support_pkg.c_err_capacity_too_low);
    END;
END;
/
ROLLBACK;
