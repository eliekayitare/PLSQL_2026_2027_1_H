-- ===========================================================
-- SCRIPT  : 07_package_management.sql   
-- Author  : [Kibibi Consolee] | ID: [20251SEN208]
-- ===========================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN object_name FORMAT A22
COLUMN name FORMAT A22
COLUMN referenced_name FORMAT A22

PROMPT === 1. The four packages (specification and body) with status ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER BY object_name, object_type;

PROMPT === 1b. Number of source lines ===
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
AND    type IN ('PACKAGE','PACKAGE BODY')
GROUP BY name, type
ORDER BY name, type;

PROMPT === 2. Who depends on reg_constants_pkg and reg_util_pkg ===
SELECT referenced_name, name AS dependent, type AS dependent_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
AND    name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER BY referenced_name, name, type;

PROMPT === 3. Recompile registrar_pkg body and confirm it is VALID ===
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

PROMPT === 4a. Do any packages still use a standalone function/procedure? ===
-- Expected: no rows
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  type IN ('PACKAGE','PACKAGE BODY')
AND    name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
AND    referenced_type IN ('FUNCTION','PROCEDURE');

PROMPT === 4b. Standalone objects BEFORE the drop ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE')
ORDER BY object_type, object_name;

PROMPT === 4c. Dropping standalone objects that no package depends on ===
-- Review the list in 4b first: every standalone function/procedure in this
-- schema that is not used by one of the four packages is dropped here.
BEGIN
  FOR r IN (SELECT object_name, object_type
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION','PROCEDURE')
            ORDER BY object_type, object_name) LOOP
    DECLARE
      v_used NUMBER;
    BEGIN
      SELECT COUNT(*) INTO v_used
      FROM   user_dependencies
      WHERE  referenced_name = r.object_name
      AND    referenced_type = r.object_type
      AND    type IN ('PACKAGE','PACKAGE BODY');

      IF v_used = 0 THEN
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
      ELSE
        DBMS_OUTPUT.PUT_LINE('KEPT ' || r.object_name || ' (used by a package)');
      END IF;
    END;
  END LOOP;
END;
/

PROMPT === 4d. USER_OBJECTS after the clean-up ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE','PACKAGE','PACKAGE BODY')
ORDER BY object_type, object_name;