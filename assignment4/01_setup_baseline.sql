-- ============================================================
-- Assignment 4 - AUCA Registrar Module
-- Phase 0: Setup and SQL Baseline
-- Author :IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN column_name         FORMAT A12
COLUMN data_type           FORMAT A10
COLUMN data_default        FORMAT A10
COLUMN constraint_name     FORMAT A26
COLUMN search_condition_vc FORMAT A90
COLUMN course_name         FORMAT A28
COLUMN student_name        FORMAT A20

-- ------------------------------------------------------------
-- 0.1 The log table and its sequence
-- The DROP block lets the script be run again on the same
-- database (ORA-00942 / ORA-02289 = object does not exist yet).
-- ------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE registrar_log PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN
            RAISE;
        END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -2289 THEN
            RAISE;
        END IF;
END;
/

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
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- Show the structure that was created
SELECT column_name, data_type, data_length, nullable, data_default
FROM   user_tab_columns
WHERE  table_name = 'REGISTRAR_LOG'
ORDER  BY column_id;

SELECT constraint_name, constraint_type, search_condition_vc
FROM   user_constraints
WHERE  table_name = 'REGISTRAR_LOG';

-- ------------------------------------------------------------
-- 0.2 (a) Capacity overview
-- LEFT JOIN with the status filter in the ON clause keeps the
-- courses that have no Active enrollments.
-- ------------------------------------------------------------
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100 / c.max_students, 1)  AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON  e.course_id = c.course_id
       AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC, c.course_code;

-- ------------------------------------------------------------
-- 0.2 (b) GPA check
-- R7: GPA = average graded score / 25, 2 decimals, max 4.00.
-- Only students with at least one graded course are compared.
-- ------------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name  AS student_name,
       s.gpa                               AS stored_gpa,
       g.r7_gpa,
       ROUND(ABS(s.gpa - g.r7_gpa), 2)     AS difference
FROM   students s
JOIN  (SELECT student_id,
              LEAST(ROUND(AVG(score) / 25, 2), 4) AS r7_gpa
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP  BY student_id) g
       ON g.student_id = s.student_id
WHERE  ABS(s.gpa - g.r7_gpa) > 0.5
ORDER  BY difference DESC, s.student_id;

-- ------------------------------------------------------------
-- 0.2 (c) Waiting for grades
-- EXISTS + scalar subquery, no join.
-- ------------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL)           AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY s.student_id;