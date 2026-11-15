-- 03_procedures.sql (Phase2)

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row into REGISTRAR_LOG
-- Params : p_action IN registrar_log.action%TYPE,
-- p_student_id IN registrar_log.student_id%TYPE,
-- p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
-- p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Rules : R8, R9
-- Author : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure so that every other procedure logs in the same
-- way (R8) and I never repeat the INSERT. The log_id comes from
-- registrar_log_seq, so every row gets a new number. I do not give
-- logged_by and logged_at in the INSERT, because their column defaults
-- (USER and SYSDATE) fill them in automatically. p_course_id and p_details
-- have DEFAULT NULL, so the caller can leave them out when there is no
-- course or no details. There is no COMMIT or ROLLBACK here (R9): the
-- program that calls this procedure decides whether to save or undo.
CREATE OR REPLACE PROCEDURE pr_log_action (
p_action IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
p_details IN registrar_log.details%TYPE   DEFAULT NULL)
IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5 and hands it back
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5 (the rounding part), R9
-- Author   : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to round a score to the nearest 0.5 (R5). The
-- parameter is IN OUT, which means the procedure receives the value from the
-- caller, changes it and hands the new value back in the same variable, so
-- no second variable or function return is needed. To round to 0.5, I
-- multiply the score by 2, round it to a whole number and divide by 2
-- again, so 87.3 becomes 87.5. If the score is NULL it stays NULL, because
-- any calculation with NULL gives NULL. This procedure only rounds: the
-- check that the score is between 0 and 100 is done in pr_record_score.
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

--  test block for pr_round_score
SET SERVEROUTPUT ON
DECLARE
v_score NUMBER := 87.3;
BEGIN
DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
pr_round_score(v_score);
DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student in a course if the rules allow it
-- Params   : p_student_id IN students.student_id%TYPE,
-- p_course_id IN courses.course_id%TYPE,
-- p_message OUT VARCHAR2
-- Rules : R1, R2, R3, R4, R8, R9
-- Author : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to enroll a student only when the rules allow it.
-- I call fn_can_enroll first, so all the rules (R1 to R4) stay in one place
-- and I do not repeat them here. If the answer is 'OK', I insert the
-- enrollment with the next number from enrollment_seq, today's date, status
-- 'Active' and no grade or score, then I log 'ENROLL' and return a message
-- with the student's name (from fn_student_name) and the course code. If
-- the answer is anything else, I insert nothing, log 'ENROLL_REJECTED' with
-- the reason in the details and return 'Rejected:' followed by the reason.
-- The result goes back to the caller in the OUT parameter p_message. There
-- is no COMMIT or ROLLBACK (R9), so the caller decides whether to save.
CREATE OR REPLACE PROCEDURE pr_enroll_student (
p_student_id IN  students.student_id%TYPE,
p_course_id IN  courses.course_id%TYPE,
p_message OUT VARCHAR2)
IS
v_result VARCHAR2(30);
v_code courses.course_code%TYPE;
BEGIN
v_result := fn_can_enroll(p_student_id, p_course_id);
IF v_result = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id,
enrollment_date, status, grade, score)
VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
SYSDATE, 'Active', NULL, NULL);
SELECT course_code INTO v_code
FROM courses
WHERE course_id = p_course_id;
pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrollment successful');
p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
ELSE
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
p_message := 'Rejected: ' || v_result;
END IF;
END pr_enroll_student;
/

SET SERVEROUTPUT ON
DECLARE
    v_msg VARCHAR2(200);
BEGIN
    pr_enroll_student(1010, 103, v_msg);  DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(1001, 101, v_msg);  DBMS_OUTPUT.PUT_LINE(v_msg);
END;
/
SELECT * FROM registrar_log;
ROLLBACK;

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and saves a score and its letter grade
-- Params   : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--            p_score         IN NUMBER,
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to save a score safely. p_score is an IN
-- parameter, so I copy it into v_score to be able to round it without
-- changing the caller's value. First I read the student, course and old
-- score of the enrollment (if it does not exist they stay NULL). Then I
-- reject any score that is NULL or outside 0 to 100 (R5) and log it as
-- 'SCORE_REJECTED'. I check the range before rounding, so a value like
-- 100.2 is rejected and not rounded down to 100. A valid score is rounded
-- to the nearest 0.5 with pr_round_score, and its letter comes from
-- fn_letter_grade (R6). After the UPDATE, SQL%ROWCOUNT tells me whether a
-- row was really changed: 0 means the enrollment ID does not exist, so I log
-- 'SCORE_REJECTED'; otherwise I log 'SCORE' with the old and new score.
-- All logging goes through pr_log_action (R8), and there is no COMMIT or
-- ROLLBACK (R9).

CREATE OR REPLACE PROCEDURE pr_record_score (
p_enrollment_id IN  enrollments.enrollment_id%TYPE,
p_score         IN  NUMBER,
p_message       OUT VARCHAR2)
IS
v_score   NUMBER;
v_old enrollments.score%TYPE;
v_student enrollments.student_id%TYPE;
v_course enrollments.course_id%TYPE;
v_grade   enrollments.grade%TYPE;
BEGIN

BEGIN
SELECT student_id, course_id, score
INTO   v_student, v_course, v_old
FROM   enrollments
WHERE  enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN NULL;
END;
IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
pr_log_action('SCORE_REJECTED', v_student, v_course,
'Invalid score: ' || p_score);
p_message := 'Rejected: score must be between 0 and 100';
RETURN;
END IF;
v_score := p_score;
pr_round_score(v_score);
v_grade := fn_letter_grade(v_score);
UPDATE enrollments
SET score = v_score, grade = v_grade
WHERE enrollment_id = p_enrollment_id;
IF SQL%ROWCOUNT = 0 THEN
pr_log_action('SCORE_REJECTED', v_student, v_course,
'Enrollment ' || p_enrollment_id || ' not found');
p_message := 'Rejected: enrollment not found';
ELSE
pr_log_action('SCORE', v_student, v_course,
'Old score: ' || NVL(TO_CHAR(v_old), 'none') ||
', new score: ' || v_score);
p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END IF;
END pr_record_score;
/



-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates a student's GPA from their graded scores
-- Params   : p_student_id IN students.student_id%TYPE,
--            p_old_gpa    OUT students.gpa%TYPE,
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Author   : [Chrissie] | ID: [20251SEN068]
-- ===========================================
-- I wrote this procedure to apply rule R7. First I read the student's
-- current GPA into a local variable, so I can hand it back in the OUT
-- parameters. The average of the graded scores comes from
-- fn_student_average, so I do not repeat that query. If the average is
-- NULL, the student has no graded course, so both OUT parameters return the
-- current GPA and nothing changes. Otherwise the new GPA is the average
-- divided by 25, rounded to 2 decimals, and LEAST keeps it from going above
-- 4.00. I only run the UPDATE and write the 'GPA_UPDATE' log row (through
-- pr_log_action) when the new GPA is different from the old one, with both
-- values in the details. There is no COMMIT or ROLLBACK (R9).
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
p_student_id IN  students.student_id%TYPE,
p_old_gpa OUT students.gpa%TYPE,
p_new_gpa OUT students.gpa%TYPE)
IS
v_old students.gpa%TYPE;
v_avg NUMBER;
v_new students.gpa%TYPE;
BEGIN
SELECT gpa INTO v_old
FROM students
WHERE student_id = p_student_id;
v_avg := fn_student_average(p_student_id);
IF v_avg IS NULL THEN
p_old_gpa := v_old;
p_new_gpa := v_old;
ELSE
v_new := LEAST(ROUND(v_avg / 25, 2), 4.00);
p_old_gpa := v_old;
p_new_gpa := v_new;
IF v_old IS NULL OR v_old <> v_new THEN
UPDATE students
SET gpa = v_new
WHERE  student_id = p_student_id;
pr_log_action('GPA_UPDATE', p_student_id, NULL,
'Old GPA: ' || v_old || ', new GPA: ' || v_new);
END IF;
END IF;
END pr_recalculate_gpa;
/

