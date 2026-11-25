-- =====================================================================
-- FILE: 07_package_management.sql
-- PURPOSE: Phase 5.2 - Package status, dependencies, compile, cleanup
-- AUTHOR: Mugisha Adore Christian | ID: 28859
-- =====================================================================

SET SERVEROUTPUT ON;

-- 1. Four packages from USER_OBJECTS with status and source line count from USER_SOURCE
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON s.name = o.object_name
   AND s.type = o.object_type
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Dependencies on reg_constants_pkg and reg_util_pkg
SELECT name,
       type,
       referenced_name,
       referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
 ORDER BY referenced_name, name, type;

-- 3. Recompile registrar_pkg body and check status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- 4. Check that no package still depends on old standalone objects
SELECT name,
       type,
       referenced_name,
       referenced_type
  FROM user_dependencies
 WHERE referenced_name IN (
         'FN_CAN_ENROLL',
         'FN_STUDENT_NAME',
         'FN_LETTER_GRADE',
         'FN_SEATS_LEFT',
         'FN_ROUND_SCORE',
         'FN_FORMAT_RWF',
         'PR_ENROLL_STUDENT',
         'PR_RECORD_SCORE',
         'PR_RECALCULATE_GPA',
         'PR_LOG_ACTION'
       )
 ORDER BY referenced_name, name;

-- Drop old standalone Assignment 4 functions and procedures that exist
BEGIN
  FOR r IN (
    SELECT object_name, object_type
      FROM user_objects
     WHERE object_type IN ('FUNCTION', 'PROCEDURE')
       AND object_name IN (
             'FN_CAN_ENROLL',
             'FN_STUDENT_NAME',
             'FN_LETTER_GRADE',
             'FN_SEATS_LEFT',
             'FN_ROUND_SCORE',
             'FN_FORMAT_RWF',
             'PR_ENROLL_STUDENT',
             'PR_RECORD_SCORE',
             'PR_RECALCULATE_GPA',
             'PR_LOG_ACTION'
           )
  ) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- Final USER_OBJECTS check
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;


 