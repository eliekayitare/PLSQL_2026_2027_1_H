--PHASE 5.2: 07_package_management.sql
-- 1. The four packages: status and source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
        WHERE s.name = o.object_name AND s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg
SELECT referenced_name, name AS dependent, type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    referenced_type = 'PACKAGE'
ORDER  BY referenced_name, name, type;

-- 3. Recompile registrar_pkg body and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4a. Does any package still use the old standalone objects? (expect NO ROWS)
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
AND    referenced_name IN ('FN_CAN_ENROLL','FN_LETTER_GRADE','FN_SEATS_LEFT',
       'FN_STUDENT_AVERAGE','FN_STUDENT_NAME','PR_COURSE_REPORT','PR_ENROLL_STUDENT',
       'PR_LOG_ACTION','PR_RECALCULATE_ALL_GPAS','PR_RECALCULATE_GPA',
       'PR_RECORD_SCORE','PR_ROUND_SCORE');

-- 4b. Drop the old objects (only the ones that exist, so the script never fails)
BEGIN
  FOR r IN (SELECT object_name, object_type FROM user_objects
            WHERE object_type IN ('FUNCTION', 'PROCEDURE')
            AND object_name IN ('FN_CAN_ENROLL','FN_LETTER_GRADE','FN_SEATS_LEFT',
                'FN_STUDENT_AVERAGE','FN_STUDENT_NAME','PR_COURSE_REPORT',
                'PR_ENROLL_STUDENT','PR_LOG_ACTION','PR_RECALCULATE_ALL_GPAS',
                'PR_RECALCULATE_GPA','PR_RECORD_SCORE','PR_ROUND_SCORE')) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
  END LOOP;
END;
/

-- 4c. List USER_OBJECTS again
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE','PACKAGE','PACKAGE BODY')
ORDER  BY object_type, object_name;