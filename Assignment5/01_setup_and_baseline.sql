-- ============================================================
-- FILE    : 01_setup_and_baseline.sql
-- PHASE   : 0 - Setup and SQL baseline (10 pts)
-- PURPOSE : Make sure REGISTRAR_LOG and the sequences exist,
--           then capture the plain-SQL baseline that Registrar
--           Module 2.0 must reproduce (tuition, grade
--           distribution, current standalone objects).
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================
-- SCHEMA ASSUMED BY EVERY SCRIPT IN THIS FOLDER
--   STUDENTS   (student_id, first_name, last_name, status, gpa)
--   COURSES    (course_id, course_code, course_name, credits,
--               max_students, semester, department)
--   ENROLLMENTS(enrollment_id, student_id, course_id,
--               enrollment_date, score, grade, status)
--   REGISTRAR_LOG (log_id, action, student_id, course_id,
--               details, logged_by, logged_at)
-- If a column in your database has a different name, change it
-- here and in the packages - nothing else is hard-coded.
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
SET FEEDBACK ON

PROMPT
PROMPT ============================================================
PROMPT 0.1  LOG TABLE AND SEQUENCES (create only when missing)
PROMPT ============================================================

DECLARE
   l_count NUMBER;
BEGIN
   SELECT COUNT(*)
     INTO l_count
     FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';

   IF l_count = 0 THEN
      EXECUTE IMMEDIATE '
         CREATE TABLE registrar_log (
            log_id     NUMBER        PRIMARY KEY,
            action     VARCHAR2(30)  NOT NULL,
            student_id NUMBER,
            course_id  NUMBER,
            details    VARCHAR2(400),
            logged_by  VARCHAR2(60)  DEFAULT USER,
            logged_at  DATE          DEFAULT SYSDATE,
            CONSTRAINT chk_reg_log_action CHECK (action IN
               (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                ''SCORE_REJECTED'',''GPA_UPDATE''))
         )';
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
   ELSE
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept as it is.');
   END IF;
END;
/

DECLARE
   l_count NUMBER;
BEGIN
   SELECT COUNT(*)
     INTO l_count
     FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

   IF l_count = 0 THEN
      EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq '
                     || 'START WITH 1 INCREMENT BY 1 NOCACHE';
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
   ELSE
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept.');
   END IF;
END;
/

-- registrar_pkg inserts new enrollments, so it needs a key source.
-- The sequence starts after the highest enrollment_id already stored,
-- which is derived from the data instead of being typed in.
DECLARE
   l_count NUMBER;
   l_start NUMBER;
BEGIN
   SELECT COUNT(*)
     INTO l_count
     FROM user_sequences
    WHERE sequence_name = 'ENROLLMENTS_SEQ';

   IF l_count = 0 THEN
      SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO l_start
        FROM enrollments;

      EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollments_seq START WITH '
                     || l_start || ' INCREMENT BY 1 NOCACHE';
      DBMS_OUTPUT.PUT_LINE('ENROLLMENTS_SEQ created, starting at ' || l_start);
   ELSE
      DBMS_OUTPUT.PUT_LINE('ENROLLMENTS_SEQ already exists - kept.');
   END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT 0.2 (a)  TUITION BASELINE - students 1001 .. 1010
PROMPT           tuition = Active credits * 150,000  (R10)
PROMPT ============================================================

COLUMN full_name FORMAT A30
COLUMN active_enrollments FORMAT 999
COLUMN total_credits FORMAT 999
COLUMN tuition_rwf FORMAT 999,999,999

SELECT s.student_id,
       s.first_name || ' ' || s.last_name          AS full_name,
       COUNT(e.enrollment_id)                      AS active_enrollments,
       NVL(SUM(c.credits), 0)                      AS total_credits,
       NVL(SUM(c.credits), 0) * 150000             AS tuition_rwf
  FROM students s
       LEFT JOIN enrollments e
              ON e.student_id = s.student_id
             AND e.status     = 'Active'
       LEFT JOIN courses c
              ON c.course_id  = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

PROMPT
PROMPT ============================================================
PROMPT 0.2 (b)  GRADE DISTRIBUTION - Computer Science courses
PROMPT           letter grades derived from the score with CASE (R6)
PROMPT ============================================================

COLUMN course_code FORMAT A10
COLUMN course_name FORMAT A32

SELECT c.course_code,
       c.course_name,
       COUNT(CASE WHEN e.score >= 90                      THEN 1 END) AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90     THEN 1 END) AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80     THEN 1 END) AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70     THEN 1 END) AS d_count,
       COUNT(CASE WHEN e.score <  60                      THEN 1 END) AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL                    THEN 1 END) AS ungraded
  FROM courses c
       LEFT JOIN enrollments e
              ON e.course_id = c.course_id
 WHERE c.department = 'Computer Science'
 GROUP BY c.course_code, c.course_name
 ORDER BY c.course_code;

PROMPT
PROMPT ============================================================
PROMPT 0.2 (c)  CURRENT OBJECTS - the standalone routines that
PROMPT           Registrar Module 2.0 replaces (dropped in Phase 5)
PROMPT ============================================================

COLUMN object_name FORMAT A32
COLUMN object_type FORMAT A12
COLUMN status      FORMAT A8

SELECT object_name,
       object_type,
       status,
       TO_CHAR(last_ddl_time, 'DD-MON-YYYY HH24:MI') AS last_changed
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;

PROMPT
PROMPT Phase 0 finished. Keep the three outputs above: Phase 4 and
PROMPT Phase 5 compare the package results against them.
