-- =====================================================================
-- FILE    : 01_setup_and_baseline.sql            (Phase 0)
-- Purpose : 0.1 create REGISTRAR_LOG / REGISTRAR_LOG_SEQ if missing
--           0.2 SQL baseline queries (tuition, grade distribution,
--               current standalone objects)
-- Run as  : lecturer @ XEPDB1   (SQL Developer: Run Script / F5)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 0.1  Log table and sequence (works whether they already exist or not)
-- ---------------------------------------------------------------------
DECLARE
    v_count PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count
      FROM user_tables
     WHERE table_name = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE registrar_log (
                log_id      NUMBER        PRIMARY KEY,
                action      VARCHAR2(30)  NOT NULL
                            CONSTRAINT registrar_log_action_ck
                            CHECK (action IN ('ENROLL', 'ENROLL_REJECTED',
                                              'SCORE', 'SCORE_REJECTED',
                                              'GPA_UPDATE')),
                student_id  NUMBER,
                course_id   NUMBER,
                details     VARCHAR2(400),
                logged_by   VARCHAR2(128) DEFAULT USER,
                logged_at   DATE          DEFAULT SYSDATE
            )]';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept.');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM user_sequences
     WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept.');
    END IF;
END;
/

-- ---------------------------------------------------------------------
-- 0.2a Tuition baseline: students 1001-1010
--      (students without Active enrollments show 0)
-- ---------------------------------------------------------------------
SELECT s.student_id,
       s.first_name || ' ' || s.last_name      AS full_name,
       COUNT(e.enrollment_id)                  AS active_enrollments,
       NVL(SUM(c.credits), 0)                  AS total_credits,
       NVL(SUM(c.credits), 0) * 150000         AS tuition
  FROM students s
  LEFT JOIN enrollments e
         ON e.student_id = s.student_id
        AND e.status     = 'Active'
  LEFT JOIN courses c
         ON c.course_id  = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

-- ---------------------------------------------------------------------
-- 0.2b Grade distribution of every Computer Science course
--      (letter computed from the score with CASE, rule R6)
-- ---------------------------------------------------------------------
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90                    THEN 1 END) AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90   THEN 1 END) AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80   THEN 1 END) AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70   THEN 1 END) AS d_count,
       COUNT(CASE WHEN e.score <  60                    THEN 1 END) AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL                  THEN 1 END) AS ungraded
  FROM courses c
  LEFT JOIN enrollments e
         ON e.course_id = c.course_id
 WHERE c.department = 'Computer Science'
 GROUP BY c.course_code
 ORDER BY c.course_code;

-- ---------------------------------------------------------------------
-- 0.2c Current standalone functions and procedures
--      (the objects the packages will replace)
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status, created, last_ddl_time
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;
