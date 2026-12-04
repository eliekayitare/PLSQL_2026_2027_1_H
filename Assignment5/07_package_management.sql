SET LINESIZE 200
SET PAGESIZE 100
-- ===========================================
-- PHASE 5.2: Package management (for the DBA)
-- Names : NYIRIHIRWE Mike Oneal | ID: 20251SEN107
-- ===========================================

-- 1. Packages, status and source lines
SELECT object_name, object_type, status FROM user_objects
WHERE  object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY object_name, object_type;

SELECT name, type, COUNT(*) AS source_lines FROM user_source
WHERE  type IN ('PACKAGE', 'PACKAGE BODY')
AND    name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
GROUP  BY name, type ORDER BY name, type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg
SELECT referenced_name, name AS dependent_object, type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER  BY referenced_name, name, type;

-- 3. Recompile the body and check it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4. Retire the old standalone objects
-- 4a. No package may still use them (this should return no rows)
SELECT name, type, referenced_name FROM user_dependencies
WHERE  name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
AND    referenced_name IN ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
       'FN_STUDENT_AVERAGE','FN_CAN_ENROLL','PR_LOG_ACTION','PR_ROUND_SCORE',
       'PR_ENROLL_STUDENT','PR_RECORD_SCORE','PR_RECALCULATE_GPA',
       'PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT');

-- 4b. Drop them
DROP FUNCTION  fn_letter_grade;
DROP FUNCTION  fn_student_name;
DROP FUNCTION  fn_seats_left;
DROP FUNCTION  fn_student_average;
DROP FUNCTION  fn_can_enroll;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_round_score;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_course_report;

-- 4c. Objects left in the schema
SELECT object_name, object_type, status FROM user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;
