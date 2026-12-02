-- 04_registrar_pkg.sql (Phase 3)
-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
-- recalculate_gpa, print_session_summary,
-- reset_session
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
PROCEDURE enroll_student (p_student_id IN NUMBER,
p_course_id IN NUMBER,
p_message OUT VARCHAR2);
PROCEDURE enroll_student (p_student_id  IN NUMBER,
p_course_code IN VARCHAR2,
p_message OUT VARCHAR2);
PROCEDURE record_score (p_enrollment_id IN NUMBER,
p_score IN NUMBER,
p_message OUT VARCHAR2);
PROCEDURE recalculate_gpa (p_student_id IN NUMBER,
p_old_gpa OUT NUMBER,
p_new_gpa OUT NUMBER);
PROCEDURE print_session_summary;
PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS
g_enrolled NUMBER := 0;
g_enroll_rejected NUMBER := 0;
g_scores_saved NUMBER := 0;
g_scores_rejected NUMBER := 0;
g_gpa_updates NUMBER := 0;
g_session_start TIMESTAMP;
g_semester courses.semester%TYPE;

-- ------------------------------------------
-- PRIVATE PROCEDURE: log_action
-- Purpose : writes one row into REGISTRAR_LOG
-- Params : p_action IN, p_student_id IN, p_course_id IN (default NULL),
-- p_details IN (default NULL)
-- Rules : R8, R9
-- ------------------------------------------
PROCEDURE log_action (p_action IN registrar_log.action%TYPE,
p_student_id IN NUMBER,
p_course_id  IN NUMBER   DEFAULT NULL,
p_details    IN VARCHAR2 DEFAULT NULL) IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
p_course_id, p_details);
END log_action;

-- ------------------------------------------
-- PRIVATE FUNCTION: can_enroll
-- Purpose : returns 'OK' or the first failing enrollment rule
-- Params  : p_student_id IN, p_course_id IN
-- Returns : VARCHAR2
-- Rules   : R1, R2, R3, R4
-- ------------------------------------------
FUNCTION can_enroll (p_student_id IN NUMBER,
p_course_id  IN NUMBER) RETURN VARCHAR2 IS
v_status students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
v_count NUMBER;
BEGIN
BEGIN
SELECT status, gpa
INTO v_status, v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'STUDENT NOT FOUND';
END;

IF v_status IS NULL OR v_status <> reg_constants_pkg.c_status_active THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;

BEGIN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
END;

SELECT COUNT(*)
INTO v_count
FROM enrollments
WHERE student_id = p_student_id
AND course_id  = p_course_id;
IF v_count > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF;

IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
RETURN 'COURSE FULL';
END IF;

IF REGEXP_SUBSTR(v_code, '[0-9]') = '5'
AND (v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_500) THEN
RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END can_enroll;

-- ------------------------------------------
-- PUBLIC PROCEDURE: enroll_student (by course ID)
-- Purpose : enrolls a student if can_enroll says 'OK', otherwise logs
-- the rejection; updates the session counters
-- Params : p_student_id IN, p_course_id IN, p_message OUT
-- Rules : R1-R4, R8, R9
-- ------------------------------------------
PROCEDURE enroll_student (
p_student_id IN NUMBER,
p_course_id IN NUMBER,
p_message OUT VARCHAR2
) IS
v_result VARCHAR2(30);
v_code courses.course_code%TYPE;
BEGIN
v_result := can_enroll(p_student_id, p_course_id);
IF v_result = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id,
enrollment_date, status, grade, score)
VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
SYSDATE, reg_constants_pkg.c_status_active, NULL, NULL);
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
log_action(reg_constants_pkg.c_log_enroll, p_student_id,
p_course_id, 'Enrollment successful');
g_enrolled := g_enrolled + 1;
p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
|| ' in ' || v_code || ' (' || g_semester || ')';
ELSE
log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
p_course_id, v_result);
g_enroll_rejected := g_enroll_rejected + 1;
p_message := 'Rejected: ' || v_result;
END IF;
END enroll_student;

-- ------------------------------------------
-- PUBLIC PROCEDURE: enroll_student (by course code)
-- Purpose : finds the course ID from the code, then calls the ID version
-- so the enrollment logic exists only once
-- Params : p_student_id IN, p_course_code IN, p_message OUT
-- Rules : R8, R9
-- ------------------------------------------
PROCEDURE enroll_student (
p_student_id  IN NUMBER,
p_course_code IN VARCHAR2,
p_message OUT VARCHAR2
) IS
v_id courses.course_id%TYPE;
BEGIN
BEGIN
SELECT course_id
INTO v_id
FROM courses
WHERE course_code = p_course_code;
EXCEPTION
WHEN NO_DATA_FOUND THEN
log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
NULL, 'COURSE NOT FOUND: ' || p_course_code);
g_enroll_rejected := g_enroll_rejected + 1;
p_message := 'Rejected: COURSE NOT FOUND';
RETURN;
END;
enroll_student(p_student_id, v_id, p_message);
END enroll_student;

-- ------------------------------------------
-- PUBLIC PROCEDURE: record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params : p_enrollment_id IN, p_score IN, p_message OUT
-- Rules : R5, R6, R8, R9
-- ------------------------------------------
PROCEDURE record_score (
p_enrollment_id IN NUMBER,
p_score IN NUMBER,
p_message OUT VARCHAR2
) IS
v_student_id enrollments.student_id%TYPE;
v_course_id enrollments.course_id%TYPE;
v_old enrollments.score%TYPE;
v_score NUMBER;
v_grade enrollments.grade%TYPE;
BEGIN
BEGIN
SELECT student_id, course_id, score
INTO v_student_id, v_course_id, v_old
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
log_action(reg_constants_pkg.c_log_score_rejected, NULL, NULL,
'Enrollment ' || p_enrollment_id || ' not found');
g_scores_rejected := g_scores_rejected + 1;
p_message := 'Rejected: enrollment not found';
RETURN;
END;

IF p_score IS NULL
OR p_score < reg_constants_pkg.c_score_min
OR p_score > reg_constants_pkg.c_score_max THEN
log_action(reg_constants_pkg.c_log_score_rejected, v_student_id,
v_course_id,
 'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL'));
g_scores_rejected := g_scores_rejected + 1;
p_message := 'Rejected: score must be between '
 || reg_constants_pkg.c_score_min || ' and '
 || reg_constants_pkg.c_score_max;
RETURN;
END IF;
v_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_score);

UPDATE enrollments
SET score = v_score,
grade = v_grade
WHERE  enrollment_id = p_enrollment_id;

log_action(reg_constants_pkg.c_log_score, v_student_id, v_course_id,
'Old score: ' || NVL(TO_CHAR(v_old), 'none') ||
', new score: ' || v_score);
g_scores_saved := g_scores_saved + 1;
p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END record_score;

-- ------------------------------------------
-- PUBLIC PROCEDURE: recalculate_gpa
-- Purpose : recalculates a student's GPA from the graded scores
-- Params : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Rules : R7, R8, R9
-- ------------------------------------------
PROCEDURE recalculate_gpa (
p_student_id IN NUMBER,
p_old_gpa OUT NUMBER,
p_new_gpa OUT NUMBER
) IS
v_average NUMBER;
BEGIN
SELECT gpa
INTO p_old_gpa
FROM students
WHERE student_id = p_student_id;
SELECT ROUND(AVG(score), 2)
INTO v_average
FROM enrollments
WHERE student_id = p_student_id
AND score IS NOT NULL;

IF v_average IS NULL THEN
p_new_gpa := p_old_gpa;
ELSE
p_new_gpa := LEAST(ROUND(v_average / reg_constants_pkg.c_gpa_divisor, 2),
reg_constants_pkg.c_gpa_max);
IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
UPDATE students
SET gpa = p_new_gpa
WHERE student_id = p_student_id;
log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, NULL, 
'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
', new GPA: ' || TO_CHAR(p_new_gpa));
g_gpa_updates := g_gpa_updates + 1;
END IF;
END IF;
END recalculate_gpa;

-- ------------------------------------------
-- PUBLIC PROCEDURE: print_session_summary
-- Purpose : prints the session counters and the session start time
-- Params  : none
-- Rules   : none
-- ------------------------------------------
 PROCEDURE print_session_summary IS
BEGIN
DBMS_OUTPUT.PUT_LINE('================================');
DBMS_OUTPUT.PUT_LINE('REGISTRAR SESSION SUMMARY');
DBMS_OUTPUT.PUT_LINE('================================');
DBMS_OUTPUT.PUT_LINE('Enrolled: '         || g_enrolled);
DBMS_OUTPUT.PUT_LINE('Rejected: '         || g_enroll_rejected);
DBMS_OUTPUT.PUT_LINE('Scores saved: '     || g_scores_saved);
DBMS_OUTPUT.PUT_LINE('Scores rejected: '  || g_scores_rejected);
DBMS_OUTPUT.PUT_LINE('GPA updates: '      || g_gpa_updates);
DBMS_OUTPUT.PUT_LINE('Session started: '  ||
TO_CHAR(g_session_start, 'DD-MON-YYYY HH24:MI:SS'));
DBMS_OUTPUT.PUT_LINE('================================');
END print_session_summary;

-- ------------------------------------------
-- PUBLIC PROCEDURE: reset_session
-- Purpose : sets the five session counters back to zero
-- Params  : none
-- Rules   : none
-- ------------------------------------------
PROCEDURE reset_session IS
BEGIN
g_enrolled := 0;
g_enroll_rejected := 0;
g_scores_saved := 0;
g_scores_rejected := 0;
g_gpa_updates := 0;
END reset_session;
    
BEGIN
g_session_start := SYSTIMESTAMP;
SELECT MAX(semester)
INTO g_semester
FROM courses;
DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for '
|| NVL(g_semester, 'Unknown semester'));
END registrar_pkg;
/

SET SERVEROUTPUT ON
DECLARE
v_msg VARCHAR2(200);
v_enr NUMBER;
v_old NUMBER;
v_new NUMBER;
BEGIN
registrar_pkg.enroll_student(1010, 103, v_msg);       DBMS_OUTPUT.PUT_LINE(v_msg);
registrar_pkg.enroll_student(1001, 'CS101', v_msg);   DBMS_OUTPUT.PUT_LINE(v_msg);
registrar_pkg.enroll_student(1030, 'XX999', v_msg);   DBMS_OUTPUT.PUT_LINE(v_msg);

SELECT enrollment_id INTO v_enr
FROM   enrollments
WHERE  student_id = 1010 AND course_id = 103;

registrar_pkg.record_score(v_enr, 87.3, v_msg);       DBMS_OUTPUT.PUT_LINE(v_msg);
registrar_pkg.recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('GPA: ' || v_old || ' -> ' || v_new);
END;
/

BEGIN
registrar_pkg.print_session_summary;
registrar_pkg.reset_session;
registrar_pkg.print_session_summary;
END;
/
ROLLBACK;
