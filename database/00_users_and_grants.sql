-- =====================================================================
-- CourtEdge - 00_users_and_grants.sql
-- Run as: SYS (AS SYSDBA), connected to the PLUGGABLE database
--         (service name XEPDB1 for 21c XE, FREEPDB1 for 23ai Free).
-- Purpose: create the 3 database users and the directory for the CSVs.
-- Safe to run again: it only creates what does not exist yet.
--
-- BEFORE RUNNING: change the 3 passwords below and write them down.
-- Never commit the real passwords: keep them only in .env (git-ignored).
-- =====================================================================
SET SERVEROUTPUT ON

-- 1. Stop if we are in the root container (users there would need a C## prefix)
DECLARE
  l_con VARCHAR2(128) := SYS_CONTEXT('USERENV', 'CON_NAME');
BEGIN
  IF l_con = 'CDB$ROOT' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'You are connected to CDB$ROOT. Connect to XEPDB1 or FREEPDB1 and run again.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Connected to container: ' || l_con);
END;
/

-- 2. Create the users if they do not exist
DECLARE
  PROCEDURE create_user_if_missing(p_user VARCHAR2, p_password VARCHAR2) IS
    l_count NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_count FROM dba_users WHERE username = p_user;
    IF l_count = 0 THEN
      EXECUTE IMMEDIATE 'CREATE USER ' || p_user || ' IDENTIFIED BY "' || p_password || '"'
                     || ' DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp';
      DBMS_OUTPUT.PUT_LINE('Created user ' || p_user);
    ELSE
      DBMS_OUTPUT.PUT_LINE('User ' || p_user || ' already exists - skipped');
    END IF;
  END;
BEGIN
  create_user_if_missing('COURTEDGE',     'ChangeMe_Owner1');   -- owns tables and packages
  create_user_if_missing('COURTEDGE_APP', 'ChangeMe_App1');     -- login used in the demo
  create_user_if_missing('AI_READER',     'ChangeMe_AI1');      -- read-only user for the AI
END;
/

-- 3. COURTEDGE: the schema owner, can create everything the project needs
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE, CREATE SYNONYM
   TO courtedge;
ALTER USER courtedge QUOTA UNLIMITED ON users;

-- 4. COURTEDGE_APP and AI_READER: may only log in.
--    Their EXECUTE / SELECT rights are granted later by COURTEDGE
--    (database/08_grants_app.sql), so they can never touch tables directly.
GRANT CREATE SESSION TO courtedge_app;
GRANT CREATE SESSION TO ai_reader;

-- 5. Folder that holds the CSV files (create it in Windows first)
CREATE OR REPLACE DIRECTORY courtedge_dir AS 'C:\courtedge\data';
GRANT READ, WRITE ON DIRECTORY courtedge_dir TO courtedge;

-- 6. Check the result
SELECT username, account_status, default_tablespace
FROM   dba_users
WHERE  username IN ('COURTEDGE', 'COURTEDGE_APP', 'AI_READER')
ORDER  BY username;

SELECT directory_name, directory_path
FROM   dba_directories
WHERE  directory_name = 'COURTEDGE_DIR';
