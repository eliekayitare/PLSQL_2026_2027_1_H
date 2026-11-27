-- ============================================================
-- Script 07 - Phase 5.2: Package management (DBA script)
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Author : ITURINDE Ange | ID: 20251SEN077
-- ============================================================
-- What the task asks: (1) list the four packages with status and source
-- lines, (2) show who depends on reg_constants_pkg and reg_util_pkg,
-- (3) recompile registrar_pkg and show it is still VALID, (4) retire the
-- old Assignment 4 standalone objects safely.
-- My approach: the data dictionary views USER_OBJECTS, USER_SOURCE and
-- USER_DEPENDENCIES answer (1), (2) and the safety check of (4).
-- Only the 12 Assignment 4 objects are dropped; any other function or
-- procedure in the schema is left alone.
-- ============================================================
SET SERVEROUTPUT ON

-- ------------------------------------------------------------
-- 1. The four packages: status and number of source lines
-- ------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       (SELECT COUNT(*)
        FROM   user_source s
        WHERE  s.name = o.object_name
        AND    s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY o.object_name, o.object_type;

-- ------------------------------------------------------------
-- 2. Who depends on reg_constants_pkg and reg_util_pkg?
-- ------------------------------------------------------------
SELECT d.referenced_name AS depends_on,
       d.name            AS dependent_object,
       d.type            AS dependent_type
FROM   user_dependencies d
WHERE  d.referenced_owner = USER
AND    d.referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    d.type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY d.referenced_name, d.name, d.type;

-- ------------------------------------------------------------
-- 3. Recompile the body of registrar_pkg and check the status
-- (a body recompile does not invalidate the packages that call it)
-- ------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- ------------------------------------------------------------
-- 4a. Is anything still using the old standalone objects?
-- Dependents of the 12 old objects that are NOT themselves one of the
-- 12 (packages included). Expected: no rows selected.
-- ------------------------------------------------------------
SELECT d.name AS dependent_object, d.type AS dependent_type,
       d.referenced_name AS uses_old_object
FROM   user_dependencies d
WHERE  d.referenced_owner = USER
AND    d.referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                             'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                             'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                             'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                             'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
AND    d.name NOT IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                      'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                      'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                      'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                      'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER BY d.name;

-- ------------------------------------------------------------
-- 4b. Drop the old objects (only those that exist, so the script runs
-- without error on any database)
-- ------------------------------------------------------------
BEGIN
  FOR r IN (SELECT object_name, object_type
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND    object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME',
                                   'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                                   'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                                   'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                                   'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                                   'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
            ORDER BY object_type, object_name) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- ------------------------------------------------------------
-- 4c. List the standalone objects again
-- (compare with the Phase 0 list in script 01)
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- The four packages must still be VALID after the clean-up
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;