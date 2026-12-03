-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 0: Setup and SQL Baseline
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN student_name FORMAT A22
COLUMN course_code  FORMAT A10
COLUMN object_name  FORMAT A26
COLUMN object_type  FORMAT A10
COLUMN status       FORMAT A8

-- ------------------------------------------------------------
-- 0.1 Log table and sequence
-- Created only when missing, so the script works both on a
-- fresh database and on one that still has them from A4.
-- Existing log rows are kept.
-- ------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO   v_count
    FROM   user_tables
    WHERE  table_name = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE registrar_log (
                log_id      NUMBER        CONSTRAINT registrar_log_pk PRIMARY KEY,
                action      VARCHAR2(30)  NOT NULL
                            CONSTRAINT registrar_log_action_chk
                            CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                                              'SCORE_REJECTED', 'GPA_UPDATE')),
                student_id  NUMBER,
                course_id   NUMBER,
                details     VARCHAR2(400),
                logged_by   VARCHAR2(30)  DEFAULT USER,
                logged_at   DATE          DEFAULT SYSDATE
            )]';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept');
    END IF;

    SELECT COUNT(*)
    INTO   v_count
    FROM   user_sequences
    WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        -- start after any rows already in the table
        SELECT NVL(MAX(log_id), 0) + 1
        INTO   v_count
        FROM   registrar_log;

        EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH '
                          || v_count || ' INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created, starts at ' || v_count);
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept');
    END IF;
END;
/

-- Structure check
SELECT column_name, data_type, data_length, nullable
FROM   user_tab_columns
WHERE  table_name = 'REGISTRAR_LOG'
ORDER  BY column_id;

-- ------------------------------------------------------------
-- 0.2 (a) Tuition baseline (R10)
-- LEFT JOINs with the status filter in the ON clause keep the
-- students who have no Active enrollment (they show 0).
-- ------------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name   AS student_name,
       COUNT(c.course_id)                   AS active_enrollments,
       NVL(SUM(c.credits), 0)               AS total_credits,
       NVL(SUM(c.credits), 0) * 150000      AS tuition
FROM   students s
LEFT JOIN enrollments e
       ON  e.student_id = s.student_id
       AND e.status     = 'Active'
LEFT JOIN courses c
       ON  c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

-- ------------------------------------------------------------
-- 0.2 (b) Grade distribution for Computer Science (R6)
-- The letter is calculated from the score with CASE, not read
-- from the stored grade column. COUNT(e.score) skips NULLs, so
-- enrollments minus graded = ungraded.
-- ------------------------------------------------------------
SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90                    THEN 1 ELSE 0 END) AS a_count,
       SUM(CASE WHEN e.score >= 80 AND e.score < 90   THEN 1 ELSE 0 END) AS b_count,
       SUM(CASE WHEN e.score >= 70 AND e.score < 80   THEN 1 ELSE 0 END) AS c_count,
       SUM(CASE WHEN e.score >= 60 AND e.score < 70   THEN 1 ELSE 0 END) AS d_count,
       SUM(CASE WHEN e.score <  60                    THEN 1 ELSE 0 END) AS f_count,
       COUNT(e.enrollment_id) - COUNT(e.score)                           AS ungraded
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
WHERE  c.department = 'Computer Science'
GROUP  BY c.course_code
ORDER  BY c.course_code;

-- ------------------------------------------------------------
-- 0.2 (c) Current standalone objects (to be replaced by packages)
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;