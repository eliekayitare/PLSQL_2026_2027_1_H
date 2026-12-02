-- ============================================================
-- FILE    : 07_package_management.sql
-- PHASE   : 5.2 - Package management for the DBA (7 pts)
-- PURPOSE : inventory, dependencies, recompilation, and the
--           safe retirement of the Assignment 4 standalone
--           functions and procedures.
-- Author  : Christian KARURANGA | ID: 27839
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON

COLUMN object_name     FORMAT A26
COLUMN object_type     FORMAT A14
COLUMN status          FORMAT A8
COLUMN package_name    FORMAT A26
COLUMN name            FORMAT A26
COLUMN type            FORMAT A14
COLUMN referenced_name FORMAT A26
COLUMN referenced_type FORMAT A14

PROMPT
PROMPT ============================================================
PROMPT 1. INVENTORY - the four packages, specification and body,
PROMPT    with their status and their number of source lines
PROMPT ============================================================

SELECT o.object_name,
       o.object_type,
       o.status,
       (SELECT COUNT(*)
          FROM user_source s
         WHERE s.name = o.object_name
           AND s.type = o.object_type) AS source_lines,
       TO_CHAR(o.last_ddl_time, 'DD-MON-YYYY HH24:MI') AS last_compiled
  FROM user_objects o
 WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY o.object_name, o.object_type;

PROMPT
PROMPT ---- any package that is not VALID (the list must be empty) ----
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND status <> 'VALID'
 ORDER BY object_name;

PROMPT
PROMPT ============================================================
PROMPT 2. DEPENDENCIES - who depends on reg_constants_pkg and
PROMPT    reg_util_pkg
PROMPT ============================================================

PROMPT ---- dependents of REG_CONSTANTS_PKG ----
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE referenced_name = 'REG_CONSTANTS_PKG'
 ORDER BY type, name;

PROMPT ---- dependents of REG_UTIL_PKG ----
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE referenced_name = 'REG_UTIL_PKG'
 ORDER BY type, name;

PROMPT ---- the whole dependency map of the module ----
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                           'REGISTRAR_PKG', 'REPORT_PKG')
   AND name <> referenced_name
 ORDER BY referenced_name, name;

PROMPT
PROMPT ============================================================
PROMPT 3. RECOMPILE registrar_pkg's body and prove it stays VALID
PROMPT ============================================================

PROMPT ---- status before ----
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

ALTER PACKAGE registrar_pkg COMPILE BODY;

SHOW ERRORS PACKAGE BODY registrar_pkg

PROMPT ---- status after ----
SELECT object_name, object_type, status,
       TO_CHAR(last_ddl_time, 'DD-MON-YYYY HH24:MI:SS') AS recompiled_at
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

PROMPT
PROMPT ---- recompiling every package at once, for completeness ----
ALTER PACKAGE reg_constants_pkg COMPILE PACKAGE;
ALTER PACKAGE reg_util_pkg      COMPILE PACKAGE;
ALTER PACKAGE reg_util_pkg      COMPILE BODY;
ALTER PACKAGE registrar_pkg     COMPILE PACKAGE;
ALTER PACKAGE registrar_pkg     COMPILE BODY;
ALTER PACKAGE report_pkg        COMPILE PACKAGE;
ALTER PACKAGE report_pkg        COMPILE BODY;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY object_name, object_type;

PROMPT
PROMPT ============================================================
PROMPT 4. RETIRE THE ASSIGNMENT 4 STANDALONE OBJECTS
PROMPT ============================================================

PROMPT ---- 4a. the standalone objects still in the schema ----
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;

PROMPT
PROMPT ---- 4b. does anything still depend on them? ----
PROMPT      (an empty result means the packages are self-contained)
SELECT d.referenced_name AS old_object,
       d.referenced_type AS old_type,
       d.name            AS used_by,
       d.type            AS used_by_type
  FROM user_dependencies d
 WHERE d.referenced_type IN ('FUNCTION', 'PROCEDURE')
   AND d.referenced_name IN (SELECT object_name
                               FROM user_objects
                              WHERE object_type IN ('FUNCTION', 'PROCEDURE'))
   AND d.name <> d.referenced_name
 ORDER BY d.referenced_name, d.name;

PROMPT
PROMPT ---- 4c. drop every standalone routine nothing depends on ----
PROMPT      CAUTION: this loop retires EVERY standalone FUNCTION and
PROMPT      PROCEDURE listed in 4a. Check that list first - if your
PROMPT      schema holds standalone code from another course, name the
PROMPT      Assignment 4 objects explicitly in the cursor instead.
DECLARE
   l_users   PLS_INTEGER;
   l_dropped PLS_INTEGER := 0;
   l_kept    PLS_INTEGER := 0;
BEGIN
   FOR r IN (SELECT object_name, object_type
               FROM user_objects
              WHERE object_type IN ('FUNCTION', 'PROCEDURE')
              ORDER BY object_type, object_name)
   LOOP
      -- is anybody else still using it?
      SELECT COUNT(*)
        INTO l_users
        FROM user_dependencies
       WHERE referenced_name = r.object_name
         AND referenced_type = r.object_type
         AND name           <> r.object_name;

      IF l_users > 0 THEN
         l_kept := l_kept + 1;
         DBMS_OUTPUT.PUT_LINE('KEPT    ' || RPAD(r.object_type, 10)
                              || r.object_name || ' - still used by '
                              || l_users || ' object(s), look at 4b above');
      ELSE
         EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
         l_dropped := l_dropped + 1;
         DBMS_OUTPUT.PUT_LINE('DROPPED ' || RPAD(r.object_type, 10)
                              || r.object_name);
      END IF;
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
   DBMS_OUTPUT.PUT_LINE('Standalone routines dropped : ' || l_dropped);
   DBMS_OUTPUT.PUT_LINE('Standalone routines kept    : ' || l_kept);

   IF l_dropped = 0 AND l_kept = 0 THEN
      DBMS_OUTPUT.PUT_LINE('Nothing to retire - the schema holds no '
                           || 'standalone function or procedure.');
   END IF;
END;
/

PROMPT
PROMPT ---- 4d. USER_OBJECTS again: only packages should remain ----
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;

PROMPT
PROMPT ---- 4e. the packages are still VALID after the drops ----
SELECT COUNT(*) AS invalid_objects
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND status <> 'VALID';

PROMPT
PROMPT ============================================================
PROMPT Registrar Module 2.0 is now the only registrar code in the
PROMPT schema: four packages, one public interface each.
PROMPT ============================================================
