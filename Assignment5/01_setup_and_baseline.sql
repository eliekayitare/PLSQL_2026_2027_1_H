-- =====================================================
-- script : 01_setup_and_baseline.sql
-- Purpose : Create the audit objects when absent and capture SQL baselines.
-- Author  : Mugisha Adore Christian | ID: 28859
-- =====================================================

SET SERVEROUTPUT ON

DECLARE
  v_cnt NUMBER;
BEGIN
  -- Sequence
  SELECT COUNT(*) INTO v_cnt
    FROM user_sequences
   WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG_SEQ');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept');
  END IF;

  -- Table
  SELECT COUNT(*) INTO v_cnt
    FROM user_tables
   WHERE table_name = 'REGISTRAR_LOG';

  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE registrar_log (
        log_id     NUMBER PRIMARY KEY,
        action     VARCHAR2(30) NOT NULL
                   CONSTRAINT chk_reglog_action CHECK (action IN
                     (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                      ''SCORE_REJECTED'',''GPA_UPDATE'')),
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(50) DEFAULT USER,
        logged_at  DATE DEFAULT SYSDATE
      )';
    DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept');
  END IF;
END;
/

-- BASELINE 1: Tuition Baseline (Students 1001 to 1010)
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.course_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id AND e.status = 'Active'
LEFT JOIN courses c ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- BASELINE 2: Grade Distribution for CS Courses

SELECT 
    c.course_code,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS grade_a,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS grade_b,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS grade_c,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS grade_d,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS grade_f,
    SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- BASELINE 3: Current Objects in USER_OBJECTS

SELECT object_name, object_type, status 
FROM user_objects 
WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER BY object_type, object_name;

