-- =====================================================================
-- FILE    : 07_package_management.sql            (Phase 5.2)
-- Purpose : DBA script - inspect the four packages, their dependencies,
--           recompile registrar_pkg and retire the old standalone
--           Assignment 4 functions and procedures.
-- Run as  : lecturer @ XEPDB1 - SQL Developer "Run Script" (F5)
-- Author  : Ange Monia Ikirezi | ID: 20251SEN323
-- =====================================================================
SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. The four packages (spec and body), status and source line count
-- ---------------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       o.last_ddl_time,
       (SELECT COUNT(*)
          FROM user_source s
         WHERE s.name = o.object_name
           AND s.type = o.object_type) AS source_lines
  FROM user_objects o
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG',     'REPORT_PKG')
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 ORDER BY o.object_name, o.object_type;

-- ---------------------------------------------------------------------
-- 2. Which objects depend on reg_constants_pkg and reg_util_pkg
-- ---------------------------------------------------------------------
SELECT name            AS dependent_object,
       type            AS dependent_type,
       referenced_name AS depends_on,
       referenced_type
  FROM user_dependencies
 WHERE referenced_name  IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND referenced_owner = USER
 ORDER BY referenced_name, name, type;

-- ---------------------------------------------------------------------
-- 3. Recompile the body of registrar_pkg and show it is still VALID
-- ---------------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- ---------------------------------------------------------------------
-- 4a. Old standalone functions/procedures and any package that still
--     uses them. Expected: NO ROWS (the packages are self-contained).
-- ---------------------------------------------------------------------
SELECT d.name            AS package_name,
       d.type            AS package_part,
       d.referenced_name AS standalone_object,
       d.referenced_type
  FROM user_dependencies d
 WHERE d.type IN ('PACKAGE', 'PACKAGE BODY')
   AND d.referenced_owner = USER
   AND d.referenced_type IN ('FUNCTION', 'PROCEDURE');

-- Standalone objects about to be retired
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;

-- ---------------------------------------------------------------------
-- 4b. Drop every standalone FUNCTION / PROCEDURE that no package uses.
--     Names are read from the dictionary (nothing hardcoded), so the
--     script also runs without error on a fresh database (0 objects).
--     NOTE: if your schema holds standalone routines from OTHER
--     assignments that you want to keep, add their names to the
--     NOT IN list below before running.
-- ---------------------------------------------------------------------
DECLARE
    TYPE t_names IS TABLE OF user_objects.object_name%TYPE;
    TYPE t_types IS TABLE OF user_objects.object_type%TYPE;
    v_names t_names;
    v_types t_types;
BEGIN
    SELECT o.object_name, o.object_type
      BULK COLLECT INTO v_names, v_types
      FROM user_objects o
     WHERE o.object_type IN ('FUNCTION', 'PROCEDURE')
       AND o.object_name NOT IN ('#KEEP_NONE#')          -- objects to keep
       AND NOT EXISTS (SELECT 1
                         FROM user_dependencies d
                        WHERE d.type IN ('PACKAGE', 'PACKAGE BODY')
                          AND d.referenced_owner = USER
                          AND d.referenced_name  = o.object_name
                          AND d.referenced_type  = o.object_type)
     ORDER BY o.object_type, o.object_name;

    IF v_names.COUNT = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No standalone functions or procedures to retire.');
    END IF;

    FOR i IN 1 .. v_names.COUNT LOOP
        EXECUTE IMMEDIATE 'DROP ' || v_types(i) || ' '
                          || DBMS_ASSERT.ENQUOTE_NAME(v_names(i), FALSE);
        DBMS_OUTPUT.PUT_LINE('Dropped ' || v_types(i) || ' ' || v_names(i));
    END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- 4c. Objects after the clean-up: only packages (plus tables,
--     sequences, indexes) should remain, all VALID
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;
