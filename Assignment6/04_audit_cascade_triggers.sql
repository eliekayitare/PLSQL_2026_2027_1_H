-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
-- TRIGGER: trg_enrollments_before_insert | Table: enrollments
-- Timing: BEFORE | Level: ROW | Events: INSERT
-- Purpose: Enforce R4 temporary experiment | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW 
DECLARE n NUMBER; BEGIN SELECT COUNT(*) INTO n FROM enrollments WHERE course_id=:NEW.course_id; END;
/
SHOW ERRORS
BEGIN
 BEGIN INSERT INTO enrollments(enrollment_id,student_id,course_id) SELECT (SELECT MAX(enrollment_id)+1 FROM enrollments),1010,103 FROM dual; DBMS_OUTPUT.PUT_LINE('FAIL: expected mutating table error'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Mutating table experiment: '||SQLCODE||' '||SQLERRM); END;
END;
/
ROLLBACK;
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
-- TRIGGER: trg_enrollments_audit | Table: enrollments
-- Timing: AFTER | Level: ROW | Events: INSERT OR UPDATE OR DELETE
-- Purpose: Enforce R7 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW 
DECLARE a CHAR(1); BEGIN
 IF INSERTING THEN a:='I'; ELSIF UPDATING THEN a:='U'; ELSE a:='D'; END IF;
 INSERT INTO enrollment_audit(audit_id,enrollment_id,student_id,course_id,action,old_status,new_status,old_score,new_score,old_grade,new_grade) VALUES(enrollment_audit_seq.NEXTVAL,NVL(:NEW.enrollment_id,:OLD.enrollment_id),NVL(:NEW.student_id,:OLD.student_id),NVL(:NEW.course_id,:OLD.course_id),a,:OLD.status,:NEW.status,:OLD.score,:NEW.score,:OLD.grade,:NEW.grade);
END;
/
SHOW ERRORS
-- TRIGGER: trg_students_status_cascade | Table: students
-- Timing: AFTER | Level: ROW | Events: UPDATE OF status
-- Purpose: Enforce R8 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW WHEN (OLD.status='Active' AND NEW.status<>'Active')
BEGIN UPDATE enrollments SET status='Dropped' WHERE student_id=:NEW.student_id AND status='Active'; DBMS_OUTPUT.PUT_LINE('Dropped enrollments: '||SQL%ROWCOUNT); END;
/
SHOW ERRORS
-- TRIGGER: trg_enrollments_capacity | Table: enrollments
-- Timing: AFTER | Level: STATEMENT | Events: INSERT OR UPDATE OF status
-- Purpose: Enforce R4 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
 
BEGIN FOR r IN (SELECT c.course_code,c.max_students,COUNT(*) n FROM courses c JOIN enrollments e ON e.course_id=c.course_id WHERE e.status='Active' GROUP BY c.course_code,c.max_students HAVING COUNT(*)>c.max_students) LOOP trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,r.course_code||' has '||r.n||' of '||r.max_students||' seats taken'); END LOOP; END;
/
SHOW ERRORS
-- TRIGGER: trg_enrollments_maintenance | Table: enrollments
-- Timing: BEFORE | Level: STATEMENT | Events: INSERT OR UPDATE OR DELETE
-- Purpose: Enforce R10 | Author: Cyuzuzo Nyayiha Arsene | ID: 20251SEN176
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
 
BEGIN -- One check per statement, before any rows change.
 IF trg_support_pkg.is_maintenance_mode THEN trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,'Enrollment changes blocked'); END IF; END;
/
SHOW ERRORS

