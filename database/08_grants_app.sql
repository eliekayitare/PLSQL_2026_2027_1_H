-- =====================================================================
-- CourtEdge - 08_grants_app.sql
-- Run as COURTEDGE (F5), after all packages and triggers exist.
--
-- COURTEDGE_APP is the login used to work with the system. It gets
-- EXECUTE on the business packages ONLY - no rights on any table.
-- So the only way to change data is through the packages, which always
-- check the user's role and the business rules first.
--
-- Not granted on purpose:
--   PKG_ETL        (has a public variable that switches alerts off)
--   PKG_AUDIT      (log_action could write fake history)
--   PKG_AUTOMATION (only the triggers should call it)
--   PKG_SECURITY   (internal)
-- PKG_UI (the interface) is the main door for users; run this script
-- again after creating PKG_UI.
-- =====================================================================
SET SERVEROUTPUT ON

-- Start clean: take back anything granted before (safe to run again)
BEGIN
  FOR g IN (SELECT table_name, privilege FROM user_tab_privs_made
            WHERE grantee = 'COURTEDGE_APP') LOOP
    EXECUTE IMMEDIATE 'REVOKE ' || g.privilege || ' ON ' || g.table_name || ' FROM courtedge_app';
  END LOOP;
END;
/

GRANT EXECUTE ON pkg_stats    TO courtedge_app;
GRANT EXECUTE ON pkg_scouting TO courtedge_app;
GRANT EXECUTE ON pkg_coach    TO courtedge_app;
GRANT EXECUTE ON pkg_admin    TO courtedge_app;

-- The interface (only if it has been created already)
DECLARE
  l_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_count FROM user_objects WHERE object_name = 'PKG_UI' AND object_type = 'PACKAGE';
  IF l_count > 0 THEN
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pkg_ui TO courtedge_app';
  END IF;
END;
/

-- Check: the ONLY privileges COURTEDGE_APP has on COURTEDGE objects
SELECT grantee, table_name AS object_name, privilege
FROM   user_tab_privs_made
WHERE  grantee = 'COURTEDGE_APP'
ORDER  BY table_name;
