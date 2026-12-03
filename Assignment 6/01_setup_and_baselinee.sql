-- ===========================================
-- FILE: 01_setup_and_baseline.sql
-- PHASE: 0 - Setup and SQL Baseline
-- Purpose: creates ENROLLMENT_AUDIT and its sequence if
--          they do not already exist, then measures the
--          baseline data before triggers are installed.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON
SET VERIFY OFF

PROMPT =========================================================
PROMPT PHASE 0 - AUDIT TABLE AND BASELINE
PROMPT =========================================================

-- ------------------------------------------------------------
-- 0.1 Create the audit table only if it does not exist.
-- The column datatypes match ENROLLMENTS:
-- enrollment_id, student_id, course_id -> NUMBER
-- status -> VARCHAR2(20)
-- score -> NUMBER(5,2)
-- grade -> VARCHAR2(2)
-- ------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM user_tables
    WHERE table_name = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE enrollment_audit (
                audit_id      NUMBER PRIMARY KEY,
                enrollment_id NUMBER,
                student_id    NUMBER,
                course_id     NUMBER,
                action        CHAR(1) NOT NULL,
                old_status    VARCHAR2(20),
                new_status    VARCHAR2(20),
                old_score     NUMBER(5,2),
                new_score     NUMBER(5,2),
                old_grade     VARCHAR2(2),
                new_grade     VARCHAR2(2),
                changed_by    VARCHAR2(30) DEFAULT USER,
                changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP,
                CONSTRAINT chk_enrollment_audit_action
                    CHECK (action IN ('I','U','D'))
            )
        ]';

        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists; kept.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- Create the audit sequence only if it does not exist.
-- ------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM user_sequences
    WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';

        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists; kept.');
    END IF;
END;
/

PROMPT
PROMPT =========================================================
PROMPT BASELINE 1 - GRADE MISMATCHES
PROMPT =========================================================

SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade AS stored_grade,
    CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END AS correct_grade
FROM enrollments e
JOIN students s
    ON s.student_id = e.student_id
JOIN courses c
    ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND e.grade <>
      CASE
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          ELSE 'F'
      END
ORDER BY e.enrollment_id;

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments e
    WHERE e.score IS NOT NULL
      AND e.grade <>
          CASE
              WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              ELSE 'F'
          END;

    DBMS_OUTPUT.PUT_LINE('Baseline grade mismatch rows: ' || v_count);
END;
/

PROMPT
PROMPT =========================================================
PROMPT BASELINE 2 - CAPACITY CHECK
PROMPT =========================================================

SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM (
        SELECT c.course_id
        FROM courses c
        JOIN enrollments e
            ON e.course_id = c.course_id
           AND e.status = 'Active'
        GROUP BY c.course_id, c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students
    );

    DBMS_OUTPUT.PUT_LINE('Baseline capacity violation rows: ' || v_count);
END;
/

PROMPT
PROMPT =========================================================
PROMPT BASELINE 3 - FORMATTING CHECK
PROMPT =========================================================

SELECT
    student_id,
    first_name,
    last_name,
    email,
    status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
ORDER BY student_id;

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM students
    WHERE email <> LOWER(email)
       OR first_name <> INITCAP(first_name)
       OR last_name <> INITCAP(last_name);

    DBMS_OUTPUT.PUT_LINE('Baseline formatting violation rows: ' || v_count);
END;
/

PROMPT
PROMPT Expected baseline from the supplied lab data:
PROMPT   Grade mismatches: 13 rows
PROMPT   Capacity violations: 0 rows
PROMPT   Formatting violations: 0 rows
PROMPT
PROMPT Continue with 02_trg_support_pkg.sql.
