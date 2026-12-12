-- DBA setup for a LOCAL Oracle XE install (you are the DBA on your own machine).
-- Run ONCE as SYS in the pluggable database:
--   sqlplus sys@localhost:1521/XEPDB1 as sysdba @sql/00_dba_setup_local_xe.sql
-- Passwords are typed at the prompts (hidden) and are never stored in this file.
-- Before running: create the folder C:\cyber_data and copy
--   data\raw\AWS_Honeypot_marx-geo.csv into it.

SET VERIFY OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE

ACCEPT owner_pw    CHAR PROMPT 'Password for project schema CYBER_OWNER: ' HIDE
ACCEPT reader_pw   CHAR PROMPT 'Password for CYBER_AI_READER: ' HIDE
ACCEPT writer_pw   CHAR PROMPT 'Password for CYBER_ANALYST_WRITER: ' HIDE

CREATE USER cyber_owner IDENTIFIED BY "&owner_pw" QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE,
      CREATE ANY CONTEXT TO cyber_owner;

CREATE OR REPLACE DIRECTORY data_dir AS 'C:\cyber_data';
GRANT READ, WRITE ON DIRECTORY data_dir TO cyber_owner;

CREATE USER cyber_ai_reader IDENTIFIED BY "&reader_pw";
GRANT CREATE SESSION TO cyber_ai_reader;
CREATE USER cyber_analyst_writer IDENTIFIED BY "&writer_pw";
GRANT CREATE SESSION TO cyber_analyst_writer;

PROMPT Done. Next: connect as CYBER_OWNER and run sql/install.sql (F5).
EXIT
