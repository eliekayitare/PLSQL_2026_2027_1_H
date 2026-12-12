

SET SERVEROUTPUT ON SIZE UNLIMITED

PROMPT === 00 Dropping old tables and sequences ===
@@00_drop_all.sql

PROMPT === 01 Tables ===
@@01_tables.sql

PROMPT === 02 Sequences ===
@@02_sequences.sql

PROMPT === 03 Functions ===
@@03_functions.sql

PROMPT === 04 Packages ===
@@04_packages.sql

PROMPT === 05 Triggers ===
@@05_triggers.sql

PROMPT === 06 Reference data ===
@@06_reference_data.sql

PROMPT === 07 Views ===
@@07_views.sql

PROMPT === 08 Load data and prediction method 1 ===
@@08_load.sql

PROMPT === Recompiling anything left invalid ===
EXEC DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE);

PROMPT === Objects that failed to compile ===
SELECT object_type, object_name FROM user_objects WHERE status = 'INVALID';

PROMPT === Compile errors, if any ===
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;
