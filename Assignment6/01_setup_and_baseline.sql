-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
DECLARE n NUMBER; BEGIN
SELECT COUNT(*) INTO n FROM user_tables WHERE table_name='ENROLLMENT_AUDIT';
IF n=0 THEN EXECUTE IMMEDIATE 'CREATE TABLE enrollment_audit (audit_id NUMBER PRIMARY KEY,enrollment_id NUMBER,student_id NUMBER,course_id NUMBER,action CHAR(1) CHECK(action IN (''I'',''U'',''D'')),old_status VARCHAR2(20),new_status VARCHAR2(20),old_score NUMBER(5,2),new_score NUMBER(5,2),old_grade VARCHAR2(2),new_grade VARCHAR2(2),changed_by VARCHAR2(30) DEFAULT USER,changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)'; END IF;
SELECT COUNT(*) INTO n FROM user_sequences WHERE sequence_name='ENROLLMENT_AUDIT_SEQ'; IF n=0 THEN EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1'; END IF; END;
/
SELECT e.enrollment_id,s.first_name||' '||s.last_name student_name,c.course_code,e.score,e.grade stored_grade, CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B' WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D' ELSE 'F' END correct_grade FROM enrollments e JOIN students s ON s.student_id=e.student_id JOIN courses c ON c.course_id=e.course_id WHERE e.score IS NOT NULL AND NVL(e.grade,'?') <> CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B' WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D' ELSE 'F' END;
SELECT c.course_code,c.max_students,COUNT(*) active_count FROM courses c JOIN enrollments e ON e.course_id=c.course_id WHERE e.status='Active' GROUP BY c.course_code,c.max_students HAVING COUNT(*)>c.max_students;
SELECT student_id,first_name,last_name,email FROM students WHERE email<>LOWER(email) OR first_name<>INITCAP(TRIM(first_name)) OR last_name<>INITCAP(TRIM(last_name));

