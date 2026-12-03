-- ===========================================
-- FILE: 07_trigger_management.sql
-- PHASE: 5 - Trigger Management
-- Purpose: lists, disables/re-enables, validates and
--          re-runs the Phase 0 baseline checks.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON

PROMPT =========================================================
PROMPT PHASE 5 - TRIGGER MANAGEMENT
PROMPT =========================================================

PROMPT
PROMPT 1. All Assignment 6 triggers
PROMPT ---------------------------------------------------------

SELECT
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

PROMPT
PROMPT 2. Disable audit trigger and prove that no audit row is written
PROMPT ---------------------------------------------------------

DECLARE
    v_before NUMBER;
    v_after  NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_before
    FROM enrollment_audit;

    EXECUTE IMMEDIATE
        'ALTER TRIGGER trg_enrollments_audit DISABLE';

    UPDATE enrollments
    SET score = score
    WHERE enrollment_id = 1;

    SELECT COUNT(*)
    INTO v_after
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Audit rows before disabled-trigger test: ' ||
        v_before
    );
    DBMS_OUTPUT.PUT_LINE(
        'Audit rows after disabled-trigger test:  ' ||
        v_after
    );

    IF v_after = v_before THEN
        DBMS_OUTPUT.PUT_LINE(
            'Disabled audit trigger test: PASS'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Disabled audit trigger test: FAIL'
        );
    END IF;

    ROLLBACK;

    EXECUTE IMMEDIATE
        'ALTER TRIGGER trg_enrollments_audit ENABLE';
END;
/

PROMPT
PROMPT 3. Trigger and package status
PROMPT ---------------------------------------------------------

SELECT
    trigger_name,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name IN (
    'TRG_SUPPORT_PKG',
    'REG_UTIL_PKG',
    'REPORT_PKG'
)
AND object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_name, object_type;

PROMPT
PROMPT 4. Phase 0 baseline queries after trigger installation
PROMPT ---------------------------------------------------------

PROMPT Grade mismatches:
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

PROMPT Capacity violations:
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

PROMPT Formatting violations:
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

PROMPT
PROMPT README Question 2:
PROMPT ALTER TRIGGER is DDL. DDL implicitly commits the current
PROMPT transaction before and after the DDL operation, so trigger
PROMPT management is kept outside the transactional Go-Live test.
