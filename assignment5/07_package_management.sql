-- 07_package_management.sql (Phase 5)
-- Author  : Clauvine Chrissie Irakoze Kayitesi | ID: 20251SEN068

-- Part 1 (my packages): I list the four packages of the module from
-- USER_OBJECTS, both the specification (PACKAGE) and the body (PACKAGE BODY),
-- with their status. The last column counts the lines of source of each part
-- from USER_SOURCE, where every line of code is one row, so I match the name
-- and the type of each object. reg_constants_pkg appears only once, because it
-- has a specification and no body. The names are in capital letters in the
-- data dictionary, so I write them that way in the filter.

-- Part 1: My four packages (specification and body)
-- with status and size
SELECT o.object_name,
o.object_type,
o.status,
(SELECT COUNT(*)
FROM user_source s
WHERE s.name = o.object_name
AND s.type = o.object_type) AS source_lines
FROM user_objects o
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND o.object_name IN (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG'
)
ORDER BY o.object_name, o.object_type;

-- Part 2 (dependencies): I ask USER_DEPENDENCIES which of my packages use
-- reg_constants_pkg and reg_util_pkg. Each row means that the object in the
-- NAME column uses the object in the REFERENCED_NAME column. I only look at the
-- three packages that can depend on them (reg_constants_pkg uses nothing), and
-- I sort the result by the referenced package so the dependencies of each one
-- are together. The result shows the order in which the packages must be
-- created: constants first, then util, then registrar and report.

SELECT name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND name IN ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY referenced_name, name, type;

-- Part 3 (recompile): I recompile only the body of registrar_pkg with ALTER
-- PACKAGE ... COMPILE BODY. The specification is not touched, so the other
-- objects that use the package should not be affected. Then I read the status
-- of both parts of the package from USER_OBJECTS (the name is in capital
-- letters there) to check that the specification and the body are still VALID.
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
AND object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

SELECT name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE name IN (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG'
)
AND referenced_name IN (
'FN_CAN_ENROLL',
'FN_LETTER_GRADE',
'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE',
'FN_STUDENT_NAME',
'PR_COURSE_REPORT',
'PR_ENROLL_STUDENT',
'PR_LOG_ACTION',
'PR_RECALCULATE_ALL_GPAS',
'PR_RECALCULATE_GPA',
'PR_RECORD_SCORE',
'PR_ROUND_SCORE'
);

DROP FUNCTION fn_can_enroll;
DROP FUNCTION fn_letter_grade;
DROP FUNCTION fn_seats_left;
DROP FUNCTION fn_student_average;
DROP FUNCTION fn_student_name;

DROP PROCEDURE pr_course_report;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_round_score;
-- Part 4c: List remaining standalone functions and procedures

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
