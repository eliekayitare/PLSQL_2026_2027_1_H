-- 01_setup_and_baseline.sql (Phase 0)
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068

-- Task 0.1: I wrote this script so that it works whether or not the log table
-- already exists. First I count the rows in USER_TABLES for REGISTRAR_LOG (the
-- names there are in capital letters). If the count is 0, I create the table
-- with EXECUTE IMMEDIATE, because a CREATE TABLE cannot be written directly
-- inside a PL/SQL block. The same check is done for the sequence in
-- USER_SEQUENCES. If they already exist from Assignment 4, nothing happens and
-- their data stays safe. Inside the text, each quote is doubled ('') so that
-- Oracle reads it as one quote in the CREATE TABLE statement.

DECLARE
v_count NUMBER;
BEGIN
SELECT COUNT(*) INTO v_count
FROM user_tables
WHERE table_name = 'REGISTRAR_LOG';

IF v_count = 0 THEN
EXECUTE IMMEDIATE
'CREATE TABLE REGISTRAR_LOG (
log_id NUMBER PRIMARY KEY,
action VARCHAR2(30) NOT NULL
CHECK (action IN (
''ENROLL'',
''ENROLL_REJECTED'',
''SCORE'',
''SCORE_REJECTED'',
''GPA_UPDATE'')),
student_id NUMBER,
course_id NUMBER,
details VARCHAR2(400),
logged_by VARCHAR2(30) DEFAULT USER,
logged_at DATE DEFAULT SYSDATE)';
END IF;
SELECT COUNT(*) INTO v_count
FROM user_sequences
WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

IF v_count = 0 THEN
EXECUTE IMMEDIATE
'CREATE SEQUENCE REGISTRAR_LOG_SEQ START WITH 1 INCREMENT BY 1';
END IF;
END;
/

-- Task 0.2 (Tuition baseline): For students 1001 to 1010 I show the full name,
-- the number of Active enrollments, the total credits and the tuition (total
-- credits times 150,000). I used a LEFT JOIN from students to enrollments, and
-- I put the Active condition in the ON part, so students with no Active
-- enrollment still appear. A second LEFT JOIN brings in the credits from
-- courses. COUNT on enrollment_id counts real enrollments only, and NVL turns
-- an empty total into 0, so those students show 0 and not an empty value.
-- GROUP BY gives one row per student, and ORDER BY sorts them by ID.

SELECT s.student_id,
s.first_name || ' ' || s.last_name AS full_name,
COUNT(e.enrollment_id) AS active_enrollments,
NVL(SUM(c.credits), 0) AS total_credits,
NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e
ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c
ON c.course_id = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- Task 0.2 (Grade distribution): For every Computer Science course I show the
-- course code and how many scores are A, B, C, D and F, plus the number of
-- ungraded enrollments. Each count is a SUM over a CASE: the CASE gives 1 when
-- the score is inside the limits of rule R6 and 0 otherwise, so adding them up
-- counts the matching rows. I use the score itself and not the stored grade, as
-- the task asks. A missing score fits none of the five ranges, so it is not
-- counted as a letter. Ungraded enrollments are COUNT of enrollment_id minus
-- COUNT of score, because COUNT on a column skips empty values. I used a LEFT
-- JOIN so a course with no enrollments still appears, with zeros. GROUP BY
-- gives one row per course and ORDER BY sorts by course code.

SELECT c.course_code,
SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS a_count,
SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS b_count,
SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS c_count,
SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS d_count,
SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS f_count,
COUNT(e.enrollment_id) - COUNT(e.score) AS ungraded
FROM   courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- Task 0.2 (Current objects): I list every function and procedure in my
-- schema, with its type and status, from USER_OBJECTS. These are the standalone
-- objects from Assignment 4 that my packages will replace, so I keep this
-- output to compare with the list after they are dropped at the end of the
-- project. I filter on object_type for FUNCTION and PROCEDURE only, and I sort
-- by type and name so the list is easy to read. Objects from earlier
-- assignments also appear, because the task asks for all of them.

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
