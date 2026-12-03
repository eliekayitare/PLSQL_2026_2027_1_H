-- ===========================================
-- FILE: 01_setup_and_baseline.sql
-- PHASE: 0 - Setup and SQL Baseline
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON
SET VERIFY OFF

-- -------------------------------------------------
-- 0.1 Create REGISTRAR_LOG only when it is missing. Also create REGISTRAR_LOG_SEQ when missing.
-- -------------------------------------------------

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE registrar_log (
                log_id      NUMBER PRIMARY KEY,
                action      VARCHAR2(30) NOT NULL,
                student_id  NUMBER,
                course_id   NUMBER,
                details     VARCHAR2(400),
                logged_by   VARCHAR2(30) DEFAULT USER,
                logged_at   DATE DEFAULT SYSDATE,
                CONSTRAINT registrar_log_action_ck
                    CHECK (action IN (
                        'ENROLL',
                        'ENROLL_REJECTED',
                        'SCORE',
                        'SCORE_REJECTED',
                        'GPA_UPDATE'
                    ))
            )
        ]';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists; kept.');
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists; kept.');
    END IF;
END;
/

-- -------------------------------------------------
-- 0.2A Tuition baseline
-- Active enrollments only. Students 1001-1010 are included even when they have no active enrollment.
-- -------------------------------------------------

COLUMN full_name FORMAT A25
COLUMN active_enrollments FORMAT 999
COLUMN total_credits FORMAT 999
COLUMN tuition FORMAT 999,999,999

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e
    ON e.student_id = s.student_id
   AND e.status = 'Active'
LEFT JOIN courses c
    ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
ORDER BY s.student_id;

-- Expected baseline tuition values from the supplied data:
-- 1001 = 14 credits = RWF 2,100,000
-- 1002 =  9 credits = RWF 1,350,000
-- 1003 = 10 credits = RWF 1,500,000
-- 1004 =  9 credits = RWF 1,350,000
-- 1005 = 10 credits = RWF 1,500,000
-- 1006 = 10 credits = RWF 1,500,000
-- 1007 = 10 credits = RWF 1,500,000
-- 1008 = 10 credits = RWF 1,500,000
-- 1009 = 10 credits = RWF 1,500,000
-- 1010 =  7 credits = RWF 1,050,000

-- -------------------------------------------------
-- 0.2B Computer Science grade distribution.
-- The grade is calculated from SCORE using CASE, not read from ENROLLMENTS.GRADE.
-- -------------------------------------------------

COLUMN course_code FORMAT A10
COLUMN a_count FORMAT 999
COLUMN b_count FORMAT 999
COLUMN c_count FORMAT 999
COLUMN d_count FORMAT 999
COLUMN f_count FORMAT 999
COLUMN ungraded_count FORMAT 999

SELECT
    c.course_code,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS a_count,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS b_count,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS c_count,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS d_count,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS f_count,
    SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded_count
FROM courses c
LEFT JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- Expected distribution from the supplied 75-row data:
-- CS101: A=2 B=5 C=3 D=0 F=0 Ungraded=0
-- CS201: A=4 B=4 C=1 D=0 F=0 Ungraded=0
-- CS202: A=2 B=5 C=1 D=0 F=0 Ungraded=2
-- CS301: A=1 B=4 C=1 D=0 F=0 Ungraded=0
-- CS302: A=3 B=2 C=1 D=0 F=0 Ungraded=0
-- CS401: A=1 B=2 C=1 D=0 F=0 Ungraded=0
-- CS402: A=0 B=2 C=1 D=0 F=0 Ungraded=1
-- CS403: A=1 B=2 C=1 D=0 F=0 Ungraded=0
-- CS404: A=2 B=1 C=1 D=0 F=0 Ungraded=0
-- CS501: A=0 B=0 C=0 D=0 F=0 Ungraded=0

-- -------------------------------------------------
-- 0.2C Current standalone FUNCTION/PROCEDURE objects that will be replaced
-- -------------------------------------------------

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
