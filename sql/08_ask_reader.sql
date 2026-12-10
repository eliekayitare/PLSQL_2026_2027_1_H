-- =====================================================================
-- File 08: a database user that can ONLY read the views (for Ask-your-system)
-- The AI feature connects as this user, so even a wrong generated query
-- cannot change data or read other tables.
--
-- PART A - run as an admin user (SYSTEM or a DBA) connected to YOUR pluggable database:
-- =====================================================================
-- CREATE USER ask_reader IDENTIFIED BY "ChangeMe_Ask#1" QUOTA 0 ON USERS;
-- GRANT CREATE SESSION TO ask_reader;

-- =====================================================================
-- PART B - run as YOUR project user (the owner of the views):
-- =====================================================================
BEGIN
  FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'V\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO ask_reader';
  END LOOP;
END;
/
-- Check:  SELECT table_name, privilege FROM user_tab_privs_made WHERE grantee = 'ASK_READER';
-- Only the v_* views must appear - never a table.
