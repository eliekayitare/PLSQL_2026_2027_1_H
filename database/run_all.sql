-- =====================================================================
-- CourtEdge - run_all.sql
-- Rebuilds the whole CourtEdge database from scratch, in the right order.
--
-- BEFORE RUNNING (once per PC):
--   1. As SYS (SYSDBA, service XEPDB1): run 00_users_and_grants.sql
--      (with your own passwords - never commit them).
--   2. Copy data\raw\*.csv to C:\courtedge\data
--
-- THEN: open this file in SQL Developer as COURTEDGE and press F5.
-- It stops at the first error. It drops and recreates every table, so
-- all data (including predictions, reports and history) starts fresh.
-- AFTERWARDS: run notebooks\03_prediction.ipynb to store the predictions.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE

PROMPT ===== 1. Tables, constraints, staging, reference data =====
@@01_tables.sql
@@02_constraints_indexes.sql
@@03_external_staging.sql
@@07_seed_reference_data.sql

PROMPT ===== 2. Package specifications =====
@@04_packages/pkg_rules.pks
@@04_packages/pkg_security.pks
@@04_packages/pkg_audit.pks
@@04_packages/pkg_etl.pks
@@04_packages/pkg_stats.pks
@@04_packages/pkg_scouting.pks
@@04_packages/pkg_coach.pks
@@04_packages/pkg_admin.pks
@@04_packages/pkg_automation.pks
@@04_packages/pkg_prediction.pks

PROMPT ===== 3. Package bodies =====
@@04_packages/pkg_security.pkb
@@04_packages/pkg_audit.pkb
@@04_packages/pkg_etl.pkb
@@04_packages/pkg_stats.pkb
@@04_packages/pkg_scouting.pkb
@@04_packages/pkg_coach.pkb
@@04_packages/pkg_admin.pkb
@@04_packages/pkg_automation.pkb
@@04_packages/pkg_prediction.pkb

PROMPT ===== 4. Load and clean the data (BULK COLLECT / FORALL) =====
EXEC pkg_etl.run_load(p_user_id => 1);

PROMPT ===== 5. Triggers =====
@@05_triggers.sql

PROMPT ===== 6. Views, interface package, grants =====
@@06_views.sql
@@04_packages/pkg_ui.pks
@@04_packages/pkg_ui.pkb
@@08_grants_app.sql

PROMPT ===== 7. Demo set-up: coach_jean may evaluate Berlin Recycling Volleys =====
DECLARE
  l_team NUMBER;
BEGIN
  SELECT MIN(team_id) INTO l_team FROM team_seasons WHERE team_name LIKE 'BERLIN RECYCLING%';
  pkg_admin.assign_coach_team(p_admin_id => 1, p_coach_id => 2, p_team_id => l_team);
END;
/

PROMPT ===== 8. Final checks =====
-- Must return no rows
SELECT object_name, object_type, status FROM user_objects WHERE status <> 'VALID';

SELECT (SELECT COUNT(*) FROM user_tables WHERE table_name NOT LIKE 'STG%') AS tables,
       (SELECT COUNT(*) FROM user_views)                                     AS views,
       (SELECT COUNT(*) FROM user_objects WHERE object_type = 'PACKAGE')     AS packages,
       (SELECT COUNT(*) FROM user_triggers)                                  AS triggers,
       (SELECT COUNT(*) FROM player_match_stats)                             AS match_stats,
       (SELECT COUNT(*) FROM load_rejects)                                   AS rejected_or_fixed
FROM dual;

PROMPT ===== CourtEdge rebuilt. Next: run notebooks/03_prediction.ipynb =====