-- =========================================
-- 01_setup_and_baseline.sql (Phase 0)
-- Purpose : log table (idempotent) + SQL baseline queries
-- Author  :Bisage Annah Melissa| ID:29800
-- =========================================
SET SERVEROUTPUT ON


-- 0.1 Log table and sequence: created only when missing -------------
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE registrar_log (
        log_id     NUMBER PRIMARY KEY,
        action     VARCHAR2(30) NOT NULL
                   CONSTRAINT chk_registrar_log_action CHECK
                   (action IN (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                               ''SCORE_REJECTED'',''GPA_UPDATE'')),
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(30) DEFAULT USER,
        logged_at  DATE DEFAULT SYSDATE
      )';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept.');
  END IF;

  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept.');
  END IF;
END;
/

-- 0.2 SQL baseline ----------------------------------------------------
PROMPT === Baseline 1: tuition for students 1001-1010 ===
SELECT s.student_id,
       s.first_name || ' ' || s.last_name         AS full_name,
       COUNT(e.enrollment_id)                      AS active_enrollments,
       NVL(SUM(c.credits), 0)                      AS total_credits,
       NVL(SUM(c.credits), 0) * 150000             AS tuition_rwf
FROM   students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

--Baseline 2: grade distribution, Computer Science courses 
SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END)                   AS a_count,
       SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END)  AS b_count,
       SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END)  AS c_count,
       SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END)  AS d_count,
       SUM(CASE WHEN e.score <  60 THEN 1 ELSE 0 END)                   AS f_count,
       SUM(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL
                THEN 1 ELSE 0 END)                                      AS ungraded
FROM   courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  UPPER(c.course_code) LIKE 'CS%'
GROUP  BY c.course_code
ORDER  BY c.course_code;

--Baseline 3: standalone functions and procedures ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;