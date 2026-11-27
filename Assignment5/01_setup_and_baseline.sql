-- ============================================================
-- Script 01 - Phase 0: Setup and SQL baseline
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
SET SERVEROUTPUT ON

-- ============================================================
-- TASK 0.1: Log table and sequence (keep them if they exist)
-- What the task asks: use REGISTRAR_LOG and REGISTRAR_LOG_SEQ from
-- Assignment 4 if they exist, otherwise create them. The script must
-- work in both cases.
-- My approach: look in USER_TABLES and USER_SEQUENCES first. Only when
-- the object is missing, create it with EXECUTE IMMEDIATE (DDL cannot
-- be written directly inside a PL/SQL block). The q'[ ... ]' quoting
-- lets me write the single quotes of the CHECK constraint normally.
-- ============================================================
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM   user_tables
  WHERE  table_name = 'REGISTRAR_LOG';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE registrar_log (
        log_id     NUMBER PRIMARY KEY,
        action     VARCHAR2(30) NOT NULL,
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(30) DEFAULT USER,
        logged_at  DATE DEFAULT SYSDATE,
        CONSTRAINT chk_registrar_log_action
          CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                            'SCORE_REJECTED', 'GPA_UPDATE'))
      )]';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG did not exist: table created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists: kept as it is.');
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM   user_sequences
  WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ did not exist: sequence created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists: kept as it is.');
  END IF;
END;
/

-- ============================================================
-- TASK 0.2 (a): Tuition baseline
-- What the task asks: for students 1001 to 1010, full name, number of
-- Active enrollments, total credits and tuition (credits * 150,000).
-- Students with no enrollments must show 0.
-- My approach: LEFT JOIN from STUDENTS so nobody disappears. The Active
-- condition goes in the ON clause (not in WHERE), otherwise the
-- students without Active enrollments would be filtered out.
-- NVL turns the NULL sum of a student with no credits into 0.
-- (A plain SQL query, so the rate is typed here; inside the packages it
-- will come from reg_constants_pkg.)
-- ============================================================
SELECT s.student_id,
       s.first_name || ' ' || s.last_name  AS full_name,
       COUNT(e.enrollment_id)              AS active_enrollments,
       NVL(SUM(c.credits), 0)              AS total_credits,
       NVL(SUM(c.credits), 0) * 150000     AS tuition_rwf
FROM   students s
LEFT JOIN enrollments e ON e.student_id = s.student_id
                       AND e.status     = 'Active'
LEFT JOIN courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- ============================================================
-- TASK 0.2 (b): Grade distribution of the Computer Science courses
-- What the task asks: for every Computer Science course, the number of
-- A, B, C, D and F scores by rule R6 (calculated from the score with
-- CASE, not from the stored grade) and the number of ungraded
-- enrollments.
-- My approach: COUNT ignores NULL, so COUNT(CASE WHEN ... THEN 1 END)
-- counts only the rows matching each score band. A NULL score matches
-- no band, so it is never counted as an F. Ungraded = an enrollment
-- row exists but its score is NULL. LEFT JOIN keeps courses without
-- enrollments. All enrollments of the course are used (the same rows
-- the course report will read later).
-- ============================================================
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                   AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END)  AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END)  AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END)  AS d_count,
       COUNT(CASE WHEN e.score <  60 THEN 1 END)                   AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END)                 AS ungraded
FROM   courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- ============================================================
-- TASK 0.2 (c): Current objects
-- What the task asks: every FUNCTION and PROCEDURE in the schema with
-- its status. These are the objects the packages will replace.
-- My approach: read USER_OBJECTS filtered on the two object types.
-- ============================================================
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- Quick check that the data is the original 75 enrollments
SELECT COUNT(*) AS enrollments_now FROM enrollments;