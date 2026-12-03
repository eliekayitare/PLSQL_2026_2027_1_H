-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
SET AUTOCOMMIT OFF
DECLARE
 sid NUMBER; eid NUMBER; n NUMBER; a NUMBER; b NUMBER; c NUMBER; v_first students.first_name%TYPE; v_last students.last_name%TYPE; v_email students.email%TYPE; v_status students.status%TYPE; v_date DATE; v_score NUMBER; v_grade VARCHAR2(2); started TIMESTAMP:=SYSTIMESTAMP;
 PROCEDURE check_result(label VARCHAR2,ok BOOLEAN,detail VARCHAR2) IS BEGIN IF ok THEN DBMS_OUTPUT.PUT_LINE(label||' PASS: '||detail); ELSE DBMS_OUTPUT.PUT_LINE(label||' FAIL: '||detail); END IF; END;
BEGIN
 trg_support_pkg.set_maintenance_mode(FALSE);
 SELECT MAX(student_id)+1 INTO sid FROM students; SELECT MAX(enrollment_id)+1 INTO eid FROM enrollments;
 BEGIN
 UPDATE enrollments SET score=score WHERE score IS NOT NULL; a:=SQL%ROWCOUNT; SELECT COUNT(*) INTO n FROM enrollments WHERE score IS NOT NULL AND NVL(grade,'?')<>reg_util_pkg.letter_grade(score); check_result('G1',a=71 AND n=0,'Updated='||a||' mismatches='||n);
 EXCEPTION WHEN OTHERS THEN check_result('G1',FALSE,SQLERRM); END;
 BEGIN
 INSERT INTO students(student_id,first_name,last_name,email,status) VALUES(sid,' jane ',' DOE','Jane.Doe@Email.com',NULL); SELECT first_name,last_name,email,status INTO v_first,v_last,v_email,v_status FROM students WHERE student_id=sid; check_result('G2',v_first='Jane' AND v_last='Doe' AND v_email='jane.doe@email.com' AND v_status='Active',v_first||' '||v_last||' '||v_email||' '||v_status);
 EXCEPTION WHEN OTHERS THEN check_result('G2',FALSE,SQLERRM); END;
 BEGIN
 INSERT INTO students(student_id,first_name,last_name,email) VALUES(sid+1,'Jane','Doe','jane.doe-at-email');
 check_result('G3',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G3',SQLCODE=trg_support_pkg.c_err_invalid_student,SQLERRM); END;
 BEGIN
 UPDATE students SET status='Expelled' WHERE student_id=1001;
 check_result('G4',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G4',SQLCODE=trg_support_pkg.c_err_invalid_student,SQLERRM); END;
 BEGIN
 INSERT INTO enrollments(enrollment_id,student_id,course_id,enrollment_date,status) VALUES(eid,1010,103,NULL,NULL); SELECT enrollment_date,status INTO v_date,v_status FROM enrollments WHERE enrollment_id=eid; check_result('G5',TRUNC(v_date)=TRUNC(SYSDATE) AND v_status='Active',TO_CHAR(v_date,'YYYY-MM-DD')||' '||v_status);
 EXCEPTION WHEN OTHERS THEN check_result('G5',FALSE,SQLERRM); END;
 BEGIN
 INSERT INTO enrollments(enrollment_id,student_id,course_id) VALUES(eid+1,1016,110);
 check_result('G6',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G6',SQLCODE=trg_support_pkg.c_err_gpa_too_low,SQLERRM); END;
 BEGIN
 SELECT COUNT(*) INTO a FROM enrollments WHERE student_id=1049 AND status='Active'; UPDATE students SET status='Suspended' WHERE student_id=1049; SELECT COUNT(*) INTO n FROM enrollments WHERE student_id=1049 AND status='Active'; check_result('G7',a=1 AND n=0,'Dropped='||(a-n));
 EXCEPTION WHEN OTHERS THEN check_result('G7',FALSE,SQLERRM); END;
 BEGIN
 INSERT INTO enrollments(enrollment_id,student_id,course_id) VALUES(eid+1,1049,105);
 check_result('G8',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G8',SQLCODE=trg_support_pkg.c_err_student_not_active,SQLERRM); END;
 BEGIN
 UPDATE courses SET max_students=3 WHERE course_id=115; SELECT max_students INTO n FROM courses WHERE course_id=115; check_result('G9',n=3,'Capacity='||n);
 EXCEPTION WHEN OTHERS THEN check_result('G9',FALSE,SQLERRM); END;
 BEGIN
 INSERT INTO enrollments(enrollment_id,student_id,course_id) VALUES(eid+1,1020,115);
 check_result('G10',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G10',SQLCODE=trg_support_pkg.c_err_course_full,SQLERRM); END;
 BEGIN
 UPDATE courses SET max_students=2 WHERE course_id=115;
 check_result('G11',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G11',SQLCODE=trg_support_pkg.c_err_capacity_too_low,SQLERRM); END;
 BEGIN
 SELECT enrollment_id INTO eid FROM enrollments WHERE student_id=1010 AND course_id=103; UPDATE enrollments SET score=87.3 WHERE enrollment_id=eid; SELECT score,grade INTO v_score,v_grade FROM enrollments WHERE enrollment_id=eid; check_result('G12',v_score=87.5 AND v_grade='B',v_score||' '||v_grade);
 EXCEPTION WHEN OTHERS THEN check_result('G12',FALSE,SQLERRM); END;
 BEGIN
 UPDATE enrollments SET score=105 WHERE enrollment_id=5;
 check_result('G13',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G13',SQLCODE=trg_support_pkg.c_err_invalid_score,SQLERRM); END;
 BEGIN
 UPDATE enrollments SET grade='A' WHERE enrollment_id=5;
 check_result('G14',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G14',SQLCODE=trg_support_pkg.c_err_grade_change,SQLERRM); END;
 BEGIN
 DELETE FROM courses WHERE course_id=101;
 check_result('G15',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G15',SQLCODE=trg_support_pkg.c_err_course_in_use,SQLERRM); END;
 trg_support_pkg.set_maintenance_mode(TRUE);
 BEGIN
 DELETE FROM enrollments WHERE enrollment_id=75;
 check_result('G16',FALSE,'Expected error not raised');
 EXCEPTION WHEN OTHERS THEN check_result('G16',SQLCODE=trg_support_pkg.c_err_maintenance_mode,SQLERRM); END;
 trg_support_pkg.set_maintenance_mode(FALSE);
 BEGIN
 SELECT COUNT(CASE WHEN action='I' THEN 1 END),COUNT(CASE WHEN action='U' THEN 1 END),COUNT(CASE WHEN action='D' THEN 1 END) INTO a,b,c FROM enrollment_audit WHERE changed_at>=started; check_result('G17',a=1 AND b=73 AND c=0,'I='||a||' U='||b||' D='||c); report_pkg.audit_report(started);
 EXCEPTION WHEN OTHERS THEN check_result('G17',FALSE,SQLERRM); END;
 ROLLBACK;
 SELECT COUNT(*) INTO a FROM enrollments; SELECT COUNT(*) INTO b FROM students; SELECT max_students INTO c FROM courses WHERE course_id=115; SELECT COUNT(*) INTO n FROM enrollment_audit;
 check_result('G18',a=75 AND b=50 AND c=35 AND n=0,'Enrollments='||a||' Students='||b||' Capacity='||c||' Audit='||n);
EXCEPTION WHEN OTHERS THEN ROLLBACK; trg_support_pkg.set_maintenance_mode(FALSE); DBMS_OUTPUT.PUT_LINE('FAIL: '||SQLERRM);
END;
/
SELECT COUNT(*) enrollment_count FROM enrollments;
SELECT COUNT(*) student_count FROM students;
SELECT max_students FROM courses WHERE course_id=115;
SELECT COUNT(*) audit_count FROM enrollment_audit;

