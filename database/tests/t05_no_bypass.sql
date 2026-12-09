-- =====================================================================
-- CourtEdge - tests/t05_no_bypass.sql
-- Run as COURTEDGE_APP (not COURTEDGE!). Press F5.
-- Proves that working directly in SQL Developer cannot get round the
-- rules: tables cannot be touched, only the packages can be called,
-- and the packages still check roles and rules.
-- Errors in this script are EXPECTED - read the comment above each one.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Safety stop: as COURTEDGE (the owner) these statements would really change data
WHENEVER SQLERROR EXIT
BEGIN
  IF USER <> 'COURTEDGE_APP' THEN
    RAISE_APPLICATION_ERROR(-20903,
      'Wrong connection: run this test as COURTEDGE_APP, not ' || USER || '.');
  END IF;
END;
/
WHENEVER SQLERROR CONTINUE

SELECT 'Connected as ' || USER AS who FROM dual;

-- 1. Read a table directly -> ORA-00942 (no rights on tables, so Oracle says it does not exist)
SELECT COUNT(*) FROM courtedge.player_match_stats;

-- 2. Re-activate the inactive coach directly -> ORA-00942
UPDATE courtedge.app_users SET status = 'ACTIVE' WHERE user_id = 3;

-- 3. Insert impossible statistics directly -> ORA-00942
INSERT INTO courtedge.player_match_stats (match_id, player_season_id, team_id, serv_tot, serv_err)
VALUES (1, 1, 1, 3, 50);

-- 4. Delete the history directly -> ORA-00942
DELETE FROM courtedge.audit_log;

-- 5. Call the load package -> PLS-00201 (not granted)
EXEC courtedge.pkg_etl.run_load(p_user_id => 1);

-- 6. Through the package, the inactive coach is still blocked -> ORA-20001
EXEC courtedge.pkg_coach.record_team_evaluation(p_user_id => 3, p_team_id => 2, p_season_id => 6, p_strengths => 'x', p_weaknesses => 'y');

-- 7. Through the package, a scout still cannot record statistics -> ORA-20002
EXEC courtedge.pkg_stats.record_player_stats(p_user_id => 4, p_match_id => 1026, p_player_season_id => 103, p_team_id => 2);

-- 8. A correct action through the package works -> "Scouting report ... submitted"
EXEC courtedge.pkg_scouting.submit_report(p_user_id => 4, p_player_id => 1, p_rating => 7, p_recommendation => 'MONITOR', p_strengths => 'Submitted from COURTEDGE_APP');
