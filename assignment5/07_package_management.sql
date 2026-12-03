-- ============================================================
-- Assignment 5 - Registrar Module 2.0 (Packages)
-- Phase 5.2: Package management (DBA script)
-- Author : IRABIZI Yannick Noah | ID: 20252SEN113
-- ============================================================
SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;
COLUMN object_name      FORMAT A24
COLUMN object_type      FORMAT A14
COLUMN status           FORMAT A8
COLUMN name             FORMAT A20
COLUMN type             FORMAT A14
COLUMN referenced_name  FORMAT A24
COLUMN referenced_type  FORMAT A14

-- ------------------------------------------------------------
-- 1. The four packages (specification and body), their status
--    and number of source lines
-- ------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       (SELECT COUNT(*)
        FROM   user_source s
        WHERE  s.name = o.object_name
        AND    s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- ------------------------------------------------------------
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
-- ------------------------------------------------------------
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER  BY referenced_name, name, type;

-- ------------------------------------------------------------
-- 3. Recompile only the body of registrar_pkg and show that it
--    and the packages around it are still VALID
-- ------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status,
       TO_CHAR(last_ddl_time, 'YYYY-MM-DD HH24:MI:SS') AS last_ddl_time
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY object_name, object_type;

-- ------------------------------------------------------------
-- 4. Retire the standalone Assignment 4 objects
-- ------------------------------------------------------------

-- 4a. The objects that are going to be retired
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND    object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                       'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- 4b. Proof that no package uses them (expected: no rows)
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  type IN ('PACKAGE', 'PACKAGE BODY')
AND    referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');

-- 4c. Drop them. The loop only drops objects that exist, so the
--     script also runs without error on a database that never
--     had the Assignment 4 objects.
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
              ORDER  BY object_type DESC, object_name)   -- procedures first
    LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
    END LOOP;
END;
/

-- 4d. Objects left in the schema: only the four packages
--     (plus any tables, sequences and indexes)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;