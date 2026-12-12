-- Run as SYS inside FREEPDB1. Recreates the application schema from nothing.
WHENEVER SQLERROR EXIT FAILURE
SET ECHO OFF FEEDBACK OFF
ALTER SESSION SET CONTAINER = FREEPDB1;

BEGIN
  -- End any open sessions first (a long generator run, say): DROP USER needs none.
  FOR s IN (SELECT sid, serial# serial FROM v$session WHERE username IN ('UMUGANDA', 'UMUGANDA_AI')) LOOP
    EXECUTE IMMEDIATE 'ALTER SYSTEM KILL SESSION ''' || s.sid || ',' || s.serial || ''' IMMEDIATE';
  END LOOP;
  FOR u IN (SELECT username FROM dba_users WHERE username IN ('UMUGANDA', 'UMUGANDA_AI')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
  END LOOP;
END;
/

-- The AI assistant's account: it can log in and read the views it is
-- granted (by install.sql), and nothing else.
CREATE USER umuganda_ai IDENTIFIED BY "&2";
GRANT CREATE SESSION TO umuganda_ai;

CREATE USER umuganda IDENTIFIED BY "&1"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE,
      CREATE MATERIALIZED VIEW TO umuganda;

-- Raw files are read through external tables.
CREATE OR REPLACE DIRECTORY umuganda_data AS '/opt/umuganda/data';
CREATE OR REPLACE DIRECTORY umuganda_log  AS '/tmp';
GRANT READ ON DIRECTORY umuganda_data TO umuganda;
GRANT READ, WRITE ON DIRECTORY umuganda_log TO umuganda;

-- QR tokens come from a cryptographic random source, not DBMS_RANDOM.
GRANT EXECUTE ON sys.dbms_crypto TO umuganda;
EXIT
