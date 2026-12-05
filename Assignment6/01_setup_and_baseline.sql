-- ===========================================
-- PHASE 0: Setup and SQL baseline
-- Author : Nkurunziza Umberto Andy | ID: 29815
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- 0.1 Audit table (column types copied from ENROLLMENTS) and sequence
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE q'[CREATE TABLE enrollment_audit AS
      SELECT CAST(NULL AS NUMBER) AS audit_id,
             enrollment_id, student_id, course_id,
             CAST(NULL AS CHAR(1)) AS action,
             status AS old_status, status AS new_status,
             score  AS old_score,  score  AS new_score,
             grade  AS old_grade,  grade  AS new_grade,
             CAST(NULL AS VARCHAR2(30)) AS changed_by,
             CAST(NULL AS TIMESTAMP)    AS changed_at
      FROM enrollments WHERE 1 = 0]';
    EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id)';
    EXECUTE IMMEDIATE q'[ALTER TABLE enrollment_audit ADD CONSTRAINT ck_audit_action CHECK (action IN ('I','U','D'))]';
    EXECUTE IMMEDIATE 'ALTER TABLE enrollment_audit MODIFY (changed_by DEFAULT USER, changed_at DEFAULT SYSTIMESTAMP)';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists - kept');
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists - kept');
  END IF;
END;
/

-- 0.2a Grade mismatches (correct grade calculated with CASE, rule R5)
SELECT x.*
FROM  (SELECT e.enrollment_id,
              s.first_name || ' ' || s.last_name AS student_name,
              c.course_code, e.score, e.grade AS stored_grade,
              CASE WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   ELSE 'F' END AS correct_grade
       FROM   enrollments e
       JOIN   students s ON s.student_id = e.student_id
       JOIN   courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL) x
WHERE  NVL(x.stored_grade, '?') <> x.correct_grade
ORDER  BY x.enrollment_id;

-- 0.2b Capacity check (an empty result is a valid answer)
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- 0.2c Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;
