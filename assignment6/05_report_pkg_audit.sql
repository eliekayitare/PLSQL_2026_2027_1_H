-- 05_report_pkg_audit.sql (Phase 4)
-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), printed reports and the audit report
-- Public  : tuition_for_student, tuition_for_credits,
-- student_transcript, course_report, audit_report
-- Author  : Chrissie | ID: 20251SEN068
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
    FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript (p_student_id IN NUMBER);
    PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);
    PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
BEGIN
RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
END tuition_for_credits;

FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
v_credits NUMBER;
BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO   v_credits
        FROM   enrollments e
        JOIN   courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status = reg_constants_pkg.c_status_active;
        RETURN tuition_for_credits(v_credits);
END tuition_for_student;

PROCEDURE student_transcript (p_student_id IN NUMBER) IS
        v_gpa     students.gpa%TYPE;
        v_credits NUMBER := 0;
BEGIN
BEGIN
SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
RETURN;
END;

DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('             STUDENT TRANSCRIPT           ');
DBMS_OUTPUT.PUT_LINE('==========================================');
DBMS_OUTPUT.PUT_LINE('Student: ' || reg_util_pkg.student_name(p_student_id));
DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
DBMS_OUTPUT.PUT_LINE('------------------------------------------');
DBMS_OUTPUT.PUT_LINE('COURSE CODE | COURSE NAME | CREDITS | SCORE | GRADE');
DBMS_OUTPUT.PUT_LINE('------------------------------------------');

FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.grade
                  FROM   enrollments e
                  JOIN   courses c ON c.course_id = e.course_id
                  WHERE  e.student_id = p_student_id
                  ORDER BY c.course_code)
LOOP
DBMS_OUTPUT.PUT_LINE(r.course_code || ' | ' || r.course_name || ' | ' ||
                                 r.credits || ' | ' ||
                                 NVL(TO_CHAR(r.score), 'Not graded') || ' | ' ||
                                 NVL(r.grade, 'Not graded'));
END LOOP;

        SELECT NVL(SUM(c.credits), 0)
        INTO   v_credits
        FROM   enrollments e
        JOIN   courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.status = reg_constants_pkg.c_status_active;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'Not available'));
        DBMS_OUTPUT.PUT_LINE('Total Active Credits: ' || v_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition: ' ||
                             reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
        DBMS_OUTPUT.PUT_LINE('==========================================');
END student_transcript;

PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name, instructor
FROM   courses
WHERE  p_department IS NULL
OR  UPPER(department) = UPPER(p_department)
ORDER BY course_code;

CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
SELECT score FROM enrollments WHERE course_id = p_course_id;

        v_course      c_courses%ROWTYPE;
        v_graded      NUMBER;
        v_sum         NUMBER;
        v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
        v_tot_courses NUMBER := 0;
        v_tot_graded  NUMBER := 0;
        v_tot_sum     NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('=== Course report: ' ||
                             NVL(p_department, 'All departments') || ' ===');
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;

            v_graded := 0; v_sum := 0;
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

FOR r IN c_enr(v_course.course_id) LOOP
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum    := v_sum + r.score;
CASE reg_util_pkg.letter_grade(r.score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        ELSE v_f := v_f + 1;
END CASE;
END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
                                 ' | Instructor: ' || v_course.instructor);
DBMS_OUTPUT.PUT_LINE('   Seats left: ' ||
                                 reg_util_pkg.seats_left(v_course.course_id) ||
                                 ' | Graded: ' || v_graded ||
                                 ' | Average: ' ||
                                 CASE WHEN v_graded > 0
                                      THEN TO_CHAR(ROUND(v_sum / v_graded, 2))
                                      ELSE 'N/A' END);
DBMS_OUTPUT.PUT_LINE('   A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                                 ' D=' || v_d || ' F=' || v_f);

            v_tot_courses := v_tot_courses + 1;
            v_tot_graded  := v_tot_graded + v_graded;
            v_tot_sum     := v_tot_sum + v_sum;
END LOOP;
CLOSE c_courses;

DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_tot_courses || ' courses, ' ||
                             v_tot_graded || ' graded, average ' ||
                             CASE WHEN v_tot_graded > 0
                                  THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2))
                                  ELSE 'N/A' END);
END course_report;

-- ------------------------------------------
-- PROCEDURE: audit_report
-- Purpose : for every enrollment changed since p_since, prints the student
-- and course, then one line per audit row, then totals
-- Params  : p_since IN TIMESTAMP (default: today at 00:00)
-- Rules   : R7
-- ------------------------------------------
PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

    
CURSOR c_enr IS
            SELECT DISTINCT enrollment_id, student_id, course_id
            FROM   enrollment_audit
            WHERE  changed_at >= p_since;           

       
CURSOR c_aud (p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
SELECT action, old_score, new_score, old_grade, new_grade,
changed_by, changed_at
FROM   enrollment_audit
WHERE  enrollment_id = p_enrollment_id         
AND    changed_at >= p_since
ORDER BY audit_id;                      

        v_enr  c_enr%ROWTYPE;
        v_code courses.course_code%TYPE;
        v_ins  NUMBER := 0;
        v_upd  NUMBER := 0;
        v_del  NUMBER := 0;
BEGIN
DBMS_OUTPUT.PUT_LINE('=== Audit report since ' ||
                             TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS') || ' ===');

OPEN c_enr;
LOOP
FETCH c_enr INTO v_enr;
EXIT WHEN c_enr%NOTFOUND;

BEGIN
SELECT course_code INTO v_code           -- BLANK 3: which column
FROM   courses
WHERE  course_id = v_enr.course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN v_code := 'unknown course';
END;

DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' ||
                                 reg_util_pkg.student_name(v_enr.student_id) ||
                                 ' | ' || v_code);

FOR r IN c_aud(v_enr.enrollment_id) LOOP
DBMS_OUTPUT.PUT_LINE('  ' || r.action ||
                    ' | score ' || NVL(TO_CHAR(r.old_score), '-') || ' -> ' ||
                                   NVL(TO_CHAR(r.new_score), '-') ||
                    ' | grade ' || NVL(r.old_grade, '-') || ' -> ' ||
                                   NVL(r.new_grade, '-') ||
                    ' | by ' || r.changed_by || ' at ' ||
                    TO_CHAR(r.changed_at, 'HH24:MI:SS'));

CASE r.action
                    WHEN 'I' THEN v_ins := v_ins + 1;
                    WHEN 'U' THEN v_upd := v_upd + 1;
                    ELSE          v_del := v_del + 1;
END CASE;
END LOOP;
END LOOP;
CLOSE c_enr;

DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_ins || ', updates: ' || v_upd ||
                             ', deletes: ' || v_del);
END audit_report;

END report_pkg;
/

4.1 Test of 4.1(a)
SET SERVEROUTPUT ON
UPDATE enrollments SET score = score WHERE enrollment_id = 16;
BEGIN report_pkg.audit_report; END;
/
ROLLBACK;
