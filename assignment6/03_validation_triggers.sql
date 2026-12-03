-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : Clean names (TRIM + INITCAP) and e-mail (TRIM + LOWER), default the
--           status to 'Active', reject an invalid e-mail or status (-20101).
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
:NEW.first_name := INITCAP(TRIM(:NEW.first_name));
:NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
:NEW.email      := LOWER(TRIM(:NEW.email));

IF :NEW.status IS NULL THEN
:NEW.status := 'Active';
END IF;

IF :NEW.first_name IS NULL OR :NEW.last_name IS NULL THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
'first name and last name are required');
END IF;

IF :NEW.email IS NOT NULL
AND (INSTR(:NEW.email, '@') = 0
OR INSTR(:NEW.email, '.', INSTR(:NEW.email, '@') + 1) = 0) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
    'e-mail ''' || :NEW.email || ''' must contain @ followed by a .');
END IF;

IF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
'status ''' || :NEW.status ||
''' must be Active, Inactive, Suspended or Graduated');
  END IF;
END trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : Default date and status (R2); only Active students may enrol (R3);
-- 500-level courses need GPA >= 3.0 (R11). Unknown students/courses are
-- left to the foreign keys; capacity (R4) is a statement-level rule.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
v_status students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
BEGIN
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, SYSDATE);
  :NEW.status          := NVL(:NEW.status, 'Active');

BEGIN
SELECT status, gpa INTO v_status, v_gpa
FROM   students
WHERE  student_id = :NEW.student_id;

SELECT course_code INTO v_code
FROM   courses
WHERE  course_id = :NEW.course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN;   -- the foreign key reports the unknown student/course
END;

IF NVL(v_status, '~') <> 'Active' THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
'student ' || :NEW.student_id || ' has status ' || NVL(v_status, 'NULL'));
END IF;

IF trg_support_pkg.course_level(v_code) = trg_support_pkg.c_restricted_level
AND NVL(v_gpa, 0) < trg_support_pkg.c_min_gpa_restricted THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
'student ' || :NEW.student_id || ' has GPA ' || NVL(TO_CHAR(v_gpa), 'NULL') ||
', course ' || v_code || ' needs ' ||
TO_CHAR(trg_support_pkg.c_min_gpa_restricted, 'FM0.0'));
END IF;
END trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Chrissie| ID: Clauvine
-- Purpose : Reject a grade changed without a score change (R6), reject a score
-- outside 0..100, round the score to 0.5 and derive the grade (R5).
-- Order   : FOLLOWS trg_enrollments_before_insert so the order is deterministic.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
IF UPDATING('GRADE')
AND trg_support_pkg.has_changed(:OLD.grade, :NEW.grade)
AND NOT trg_support_pkg.has_changed(:OLD.score, :NEW.score) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
'grade ' || NVL(:OLD.grade, 'NULL') || ' -> ' || NVL(:NEW.grade, 'NULL') ||
' attempted without a score change (enrollment ' || :OLD.enrollment_id || ')');
END IF;

IF INSERTING OR UPDATING('SCORE') THEN
IF :NEW.score IS NOT NULL AND (:NEW.score < 0 OR :NEW.score > 100) THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
'score ' || :NEW.score || ' must be between 0 and 100');
END IF;
:NEW.score := reg_util_pkg.round_score(:NEW.score);
END IF;

:NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
END trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Chrissie | ID: 20251SEN068
-- Purpose : A course with enrollments cannot be deleted (-20106) and max_students
-- cannot drop below the number of Active enrollments (-20107).
-- ===========================================
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
v_count NUMBER;
BEGIN
IF DELETING THEN
SELECT COUNT(*) INTO v_count
FROM   enrollments
WHERE  course_id = :OLD.course_id;

IF v_count > 0 THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
:OLD.course_code || ' still has ' || v_count || ' enrollment(s)');
END IF;

ELSIF UPDATING('MAX_STUDENTS') THEN
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  course_id = :OLD.course_id
    AND    status    = 'Active';

IF :NEW.max_students < v_count THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
:OLD.course_code || ' has ' || v_count ||
    ' active enrollments, max_students cannot be ' || :NEW.max_students);
END IF;
END IF;
END trg_courses_protect;
/
