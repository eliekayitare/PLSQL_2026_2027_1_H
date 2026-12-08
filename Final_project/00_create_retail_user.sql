/* Task 0: 00_create_retail_user.sql
   I create my own project user so my tables stay separate from the
   system's tables. Run this as SYSTEM. Change the password first. */

CREATE USER retail IDENTIFIED BY "CHANGE_ME_123"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
 CREATE PROCEDURE, CREATE TRIGGER TO retail;