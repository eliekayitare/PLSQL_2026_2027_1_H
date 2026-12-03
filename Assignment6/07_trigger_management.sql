-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SELECT trigger_name,table_name,trigger_type,triggering_event,status FROM user_triggers ORDER BY trigger_name;
ALTER TRIGGER trg_enrollments_audit DISABLE;
SELECT COUNT(*) audit_before FROM enrollment_audit;
UPDATE enrollments SET score=score WHERE enrollment_id=1;
SELECT COUNT(*) audit_after FROM enrollment_audit;
ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;
SELECT trigger_name,status FROM user_triggers ORDER BY trigger_name;
SELECT object_name,object_type,status FROM user_objects WHERE object_name IN ('TRG_SUPPORT_PKG','REPORT_PKG') OR object_type='TRIGGER' ORDER BY object_name,object_type;
SELECT e.enrollment_id,s.first_name||' '||s.last_name student_name,c.course_code,e.score,e.grade stored_grade, CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B' WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D' ELSE 'F' END correct_grade FROM enrollments e JOIN students s ON s.student_id=e.student_id JOIN courses c ON c.course_id=e.course_id WHERE e.score IS NOT NULL AND NVL(e.grade,'?') <> CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B' WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D' ELSE 'F' END;
SELECT c.course_code,c.max_students,COUNT(*) active_count FROM courses c JOIN enrollments e ON e.course_id=c.course_id WHERE e.status='Active' GROUP BY c.course_code,c.max_students HAVING COUNT(*)>c.max_students;
SELECT student_id,first_name,last_name,email FROM students WHERE email<>LOWER(email) OR first_name<>INITCAP(TRIM(first_name)) OR last_name<>INITCAP(TRIM(last_name));

