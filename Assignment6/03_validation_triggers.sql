-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
-- TRIGGER: trg_students_validate | Table: students
-- Timing: BEFORE | Level: ROW | Events: INSERT OR UPDATE
-- Purpose: Enforce R1 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW 
BEGIN
 :NEW.first_name:=INITCAP(TRIM(:NEW.first_name)); :NEW.last_name:=INITCAP(TRIM(:NEW.last_name)); :NEW.email:=LOWER(TRIM(:NEW.email)); :NEW.status:=NVL(:NEW.status,'Active');
 IF :NEW.email IS NULL OR NOT REGEXP_LIKE(:NEW.email,'^[^@]+@[^@]+\.[^@]+$') OR :NEW.status NOT IN ('Active','Inactive','Suspended','Graduated') THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'Invalid email or status'); END IF;
END;
/
SHOW ERRORS
-- TRIGGER: trg_enrollments_before_insert | Table: enrollments
-- Timing: BEFORE | Level: ROW | Events: INSERT
-- Purpose: Enforce R2,R3,R11 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW 
DECLARE v_status students.status%TYPE; v_gpa students.gpa%TYPE; v_code courses.course_code%TYPE;
BEGIN
 :NEW.enrollment_date:=NVL(:NEW.enrollment_date,SYSDATE); :NEW.status:=NVL(:NEW.status,'Active');
 BEGIN SELECT status,gpa INTO v_status,v_gpa FROM students WHERE student_id=:NEW.student_id; EXCEPTION WHEN NO_DATA_FOUND THEN RETURN; END;
 IF NVL(v_status,'?')<>'Active' THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,TO_CHAR(:NEW.student_id)); END IF;
 BEGIN SELECT course_code INTO v_code FROM courses WHERE course_id=:NEW.course_id; EXCEPTION WHEN NO_DATA_FOUND THEN RETURN; END;
 IF TO_NUMBER(REGEXP_SUBSTR(v_code,'[0-9]+'))>=500 AND NVL(v_gpa,0)<reg_constants_pkg.c_gpa_500_min THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,v_code); END IF;
END;
/
SHOW ERRORS
-- TRIGGER: trg_enrollments_score | Table: enrollments
-- Timing: BEFORE | Level: ROW | Events: INSERT OR UPDATE OF score, grade
-- Purpose: Enforce R5,R6 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW 
BEGIN
 IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,'Update score instead'); END IF;
 IF :NEW.score<0 OR :NEW.score>100 THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,TO_CHAR(:NEW.score)); END IF;
 :NEW.score:=reg_util_pkg.round_score(:NEW.score); :NEW.grade:=reg_util_pkg.letter_grade(:NEW.score);
END;
/
SHOW ERRORS
-- TRIGGER: trg_courses_protect | Table: courses
-- Timing: BEFORE | Level: ROW | Events: DELETE OR UPDATE OF max_students
-- Purpose: Enforce R9 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW 
DECLARE n NUMBER; BEGIN
 IF DELETING THEN SELECT COUNT(*) INTO n FROM enrollments WHERE course_id=:OLD.course_id; IF n>0 THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,:OLD.course_code); END IF;
 ELSIF UPDATING THEN SELECT COUNT(*) INTO n FROM enrollments WHERE course_id=:OLD.course_id AND status='Active'; IF :NEW.max_students IS NULL OR :NEW.max_students<n THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,:OLD.course_code); END IF; END IF;
END;
/
SHOW ERRORS

