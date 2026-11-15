-- =====================================================================
-- Assignment 4 - Registrar Module
-- Script  : 01_setup_and_baseline.sql   (Phase 0)
-- Purpose : creates REGISTRAR_LOG + REGISTRAR_LOG_SEQ and runs the
--           three baseline SQL queries (snapshot of the data BEFORE
--           the module is used).
-- Needs   : STUDENTS, COURSES, ENROLLMENTS already created from the
--           class starter script (XEPDB1, lecturer user).
-- Author  : Kibibi Consolee | ID: 20251SEN208
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET AUTOCOMMIT OFF
SET LINESIZE 200
SET PAGESIZE 100

-- ---------------------------------------------------------------------
-- 0.1  The log table and its sequence
-- The two guarded drops only make the script re-runnable; on a fresh
-- database they do nothing (ORA-00942 / ORA-02289 are ignored).
-- ---------------------------------------------------------------------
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
    log_id     NUMBER         PRIMARY KEY,
    action     VARCHAR2(30)   NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30)   DEFAULT USER,
    logged_at  DATE           DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_log_action
        CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                          'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

-- Proof for the report: structure of the new table and its constraints
DESC registrar_log

SELECT constraint_name, constraint_type
FROM   user_constraints
WHERE  table_name = 'REGISTRAR_LOG'
ORDER  BY constraint_type, constraint_name;

-- ---------------------------------------------------------------------
-- 0.2  SQL baseline - keep this output, it is compared with the module
-- ---------------------------------------------------------------------
COLUMN course_name FORMAT A30
COLUMN student_name FORMAT A20

-- (a) Capacity overview.
--     LEFT JOIN with the 'Active' test inside the ON clause, so that a
--     course without any enrollment still appears (with 0 enrollments).
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100
             / NULLIF(c.max_students, 0), 1)                    AS fill_rate_pct
FROM   courses c
       LEFT JOIN enrollments e
              ON e.course_id = c.course_id
             AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC NULLS LAST, c.course_code;

-- (b) GPA check: stored GPA vs the GPA rule R7 would give
--     R7 = average of graded scores / 25, 2 decimals, never above 4.00.
--     (The average is rounded to 2 decimals first, exactly as
--      fn_student_average will do later, so both sides are comparable.)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name                       AS student_name,
       s.gpa                                                    AS stored_gpa,
       r.r7_gpa,
       ABS(s.gpa - r.r7_gpa)                                    AS difference
FROM   students s
       JOIN (SELECT student_id,
                    LEAST(ROUND(ROUND(AVG(score), 2) / 25, 2), 4) AS r7_gpa
             FROM   enrollments
             WHERE  score IS NOT NULL
             GROUP  BY student_id) r
         ON r.student_id = s.student_id
WHERE  ABS(s.gpa - r.r7_gpa) > 0.5
ORDER  BY difference DESC, s.student_id;

-- (c) Waiting for grades: students with at least one enrollment that has
--     no score. EXISTS decides who is listed, a scalar subquery counts.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name                       AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e2
        WHERE  e2.student_id = s.student_id
        AND    e2.score IS NULL)                                AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;