-- Cyuzuzo Nyayiha Arsene | 20251SEN176
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
CREATE OR REPLACE PACKAGE report_pkg AS
 FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
 FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
 PROCEDURE student_transcript(p_student_id IN NUMBER);
 PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
 PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END;
/
CREATE OR REPLACE PACKAGE BODY report_pkg AS
 FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS BEGIN RETURN p_credits*reg_constants_pkg.c_tuition_per_credit; END;
 FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS n NUMBER; BEGIN SELECT NVL(SUM(c.credits),0) INTO n FROM enrollments e JOIN courses c ON c.course_id=e.course_id WHERE e.student_id=p_student_id AND e.status='Active'; RETURN tuition_for_credits(n); END;
 PROCEDURE student_transcript(p_student_id IN NUMBER) IS g NUMBER; n NUMBER:=0; BEGIN SELECT gpa INTO g FROM students WHERE student_id=p_student_id; DBMS_OUTPUT.PUT_LINE(reg_util_pkg.student_name(p_student_id)); FOR r IN (SELECT c.course_code,c.course_name,c.credits,e.score,e.grade,e.status FROM enrollments e JOIN courses c ON c.course_id=e.course_id WHERE e.student_id=p_student_id) LOOP DBMS_OUTPUT.PUT_LINE(r.course_code||' '||r.course_name||' '||r.credits||' '||NVL(TO_CHAR(r.score),'Not graded')||' '||r.grade); IF r.status='Active' THEN n:=n+r.credits; END IF; END LOOP; DBMS_OUTPUT.PUT_LINE('GPA '||g||' Credits '||n||' Tuition '||reg_util_pkg.format_rwf(tuition_for_student(p_student_id))); END;
 PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS CURSOR cs IS SELECT * FROM courses WHERE p_department IS NULL OR UPPER(department)=UPPER(p_department); r cs%ROWTYPE; CURSOR es(id NUMBER) IS SELECT score FROM enrollments WHERE course_id=id; a NUMBER;b NUMBER;c NUMBER;d NUMBER;f NUMBER;u NUMBER; BEGIN OPEN cs; LOOP FETCH cs INTO r; EXIT WHEN cs%NOTFOUND; a:=0;b:=0;c:=0;d:=0;f:=0;u:=0; FOR e IN es(r.course_id) LOOP CASE reg_util_pkg.letter_grade(e.score) WHEN 'A' THEN a:=a+1; WHEN 'B' THEN b:=b+1; WHEN 'C' THEN c:=c+1; WHEN 'D' THEN d:=d+1; WHEN 'F' THEN f:=f+1; ELSE u:=u+1; END CASE; END LOOP; DBMS_OUTPUT.PUT_LINE(r.course_code||' Seats '||reg_util_pkg.seats_left(r.course_id)||' A='||a||' B='||b||' C='||c||' D='||d||' F='||f||' Ungraded='||u); END LOOP; CLOSE cs; END;
 PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
 CURSOR outer_c IS SELECT DISTINCT enrollment_id FROM enrollment_audit WHERE changed_at>=p_since ORDER BY enrollment_id;
 CURSOR inner_c(p_enrollment_id NUMBER) IS SELECT * FROM enrollment_audit WHERE enrollment_id=p_enrollment_id AND changed_at>=p_since ORDER BY changed_at,audit_id;
 v_id NUMBER; i NUMBER:=0;u NUMBER:=0;d NUMBER:=0; first_row BOOLEAN; code courses.course_code%TYPE;
 BEGIN OPEN outer_c; LOOP FETCH outer_c INTO v_id; EXIT WHEN outer_c%NOTFOUND; first_row:=TRUE;
 FOR r IN inner_c(v_id) LOOP IF first_row THEN SELECT MAX(course_code) INTO code FROM courses WHERE course_id=r.course_id; DBMS_OUTPUT.PUT_LINE('Enrollment '||v_id||' | '||reg_util_pkg.student_name(r.student_id)||' | '||code); first_row:=FALSE; END IF;
 DBMS_OUTPUT.PUT_LINE(r.action||' | status '||NVL(r.old_status,'NULL')||' -> '||NVL(r.new_status,'NULL')||' | score '||NVL(TO_CHAR(r.old_score),'NULL')||' -> '||NVL(TO_CHAR(r.new_score),'NULL')||' | grade '||NVL(r.old_grade,'NULL')||' -> '||NVL(r.new_grade,'NULL')||' | by '||r.changed_by||' at '||TO_CHAR(r.changed_at,'HH24:MI:SS'));
 CASE r.action WHEN 'I' THEN i:=i+1; WHEN 'U' THEN u:=u+1; WHEN 'D' THEN d:=d+1; END CASE;
 END LOOP; END LOOP; CLOSE outer_c; DBMS_OUTPUT.PUT_LINE('I='||i||' U='||u||' D='||d); END;
END;
/
SHOW ERRORS

