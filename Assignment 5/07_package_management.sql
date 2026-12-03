-- ===========================================
-- FILE: 07_package_management.sql
-- PHASE: 5 - Package Management
-- Purpose: inspect, verify, recompile and retire the old Assignment 4 standalone objects.
-- Author: Uwase Helene Lissa | ID: 29009
-- ===========================================

SET SERVEROUTPUT ON

-- -------------------------------------------------
-- 1. List the four packages, their specification/body status, and source-line counts.
-- -------------------------------------------------

SELECT
    o.object_name,
    o.object_type,
    o.status,
    (
        SELECT COUNT(*)
        FROM user_source s
        WHERE s.name = o.object_name
          AND s.type = o.object_type
    ) AS source_lines
FROM user_objects o
WHERE o.object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY o.object_name, o.object_type;

-- -------------------------------------------------
-- 2. Show package dependencies on the two shared packages.
-- -------------------------------------------------

SELECT
    name,
    type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY referenced_name, name;

-- -------------------------------------------------
-- 3. Recompile registrar_pkg body and prove it remains VALID.
-- -------------------------------------------------

ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

-- -------------------------------------------------
-- 4. Before dropping the old standalone Assignment 4 objects, show whether any package still depends on them.
-- -------------------------------------------------

SELECT
    name AS dependent_object,
    type AS dependent_type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'FN_LETTER_GRADE',
    'FN_STUDENT_NAME',
    'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE',
    'FN_CAN_ENROLL',
    'PR_LOG_ACTION',
    'PR_ROUND_SCORE',
    'PR_ENROLL_STUDENT',
    'PR_RECORD_SCORE',
    'PR_RECALCULATE_GPA',
    'PR_RECALCULATE_ALL_GPAS',
    'PR_COURSE_REPORT'
)
ORDER BY referenced_name, name;

-- -------------------------------------------------
-- 5. Drop old standalone Assignment 4 procedures
--    first, because they may depend on the old helper functions. The exception handler ignores ORA-04043 when an object is already absent.
-- -------------------------------------------------

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_course_report';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_recalculate_all_gpas';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_recalculate_gpa';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_record_score';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_enroll_student';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_round_score';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP PROCEDURE pr_log_action';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

-- -------------------------------------------------
-- 6. Drop old standalone Assignment 4 functions.
-- -------------------------------------------------

BEGIN
    EXECUTE IMMEDIATE 'DROP FUNCTION fn_can_enroll';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP FUNCTION fn_student_average';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP FUNCTION fn_seats_left';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP FUNCTION fn_student_name';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP FUNCTION fn_letter_grade';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -4043 THEN RAISE; END IF;
END;
/

-- -------------------------------------------------
-- 6. Final object list.
-- -------------------------------------------------

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN (
    'FUNCTION',
    'PROCEDURE',
    'PACKAGE',
    'PACKAGE BODY'
)
ORDER BY object_type, object_name;
