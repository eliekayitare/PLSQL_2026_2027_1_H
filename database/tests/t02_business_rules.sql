-- =====================================================================
-- CourtEdge - tests/t02_business_rules.sql
-- Run as COURTEDGE (F5). Tests business rules R1-R4 in PKG_STATS.
-- It picks a real match and a squad player who has no statistics in that
-- match yet, so it can be run again (each run records one new valid row).
-- Each test prints PASS or FAIL.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  l_match      NUMBER;   -- a real match
  l_ps         NUMBER;   -- a home-team player without stats in that match
  l_team       NUMBER;   -- the home team
  l_away_ps    NUMBER;   -- a player of the away team
  l_away_team  NUMBER;
  l_other_team NUMBER;   -- a team that did not play in the match

  -- p_expect = 0 means the call must succeed, otherwise the expected ORA code
  PROCEDURE run(p_test VARCHAR2, p_expect NUMBER,
                p_user NUMBER, p_match NUMBER, p_ps NUMBER, p_team NUMBER,
                p_serv_tot NUMBER DEFAULT 10, p_serv_err NUMBER DEFAULT 1,
                p_att_tot  NUMBER DEFAULT 20, p_att_err  NUMBER DEFAULT 2,
                p_att_blo  NUMBER DEFAULT 1,  p_att_pt   NUMBER DEFAULT 9) IS
  BEGIN
    pkg_stats.record_player_stats(
      p_user_id => p_user, p_match_id => p_match, p_player_season_id => p_ps, p_team_id => p_team,
      p_pt_tot => 11, p_serv_tot => p_serv_tot, p_serv_err => p_serv_err, p_serv_pt => 1,
      p_rec_tot => 8, p_rec_err => 1, p_rec_pos_pct => 50, p_rec_perf_pct => 25,
      p_att_tot => p_att_tot, p_att_err => p_att_err, p_att_blo => p_att_blo,
      p_att_pt => p_att_pt, p_blo_pt => 1);
    IF p_expect = 0 THEN
      DBMS_OUTPUT.PUT_LINE('PASS ' || p_test);
    ELSE
      DBMS_OUTPUT.PUT_LINE('FAIL ' || p_test || ': it was accepted');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_expect THEN
        DBMS_OUTPUT.PUT_LINE('PASS ' || p_test);
      ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL ' || p_test);
      END IF;
      DBMS_OUTPUT.PUT_LINE('     ' || SQLERRM);
  END run;
BEGIN
  -- Test data: the latest match with a home-team squad player who has no stats in it
  SELECT m.match_id, ps.player_season_id, m.home_team_id, m.away_team_id
  INTO   l_match, l_ps, l_team, l_away_team
  FROM   matches m
  JOIN   team_seasons ts  ON ts.team_id = m.home_team_id AND ts.season_id = m.season_id
  JOIN   player_seasons ps ON ps.team_season_id = ts.team_season_id
  WHERE  NOT EXISTS (SELECT 1 FROM player_match_stats s
                     WHERE s.match_id = m.match_id AND s.player_season_id = ps.player_season_id)
  ORDER  BY m.match_date DESC, ps.player_season_id
  FETCH FIRST 1 ROW ONLY;

  SELECT MIN(ps.player_season_id) INTO l_away_ps
  FROM   matches m
  JOIN   team_seasons ts   ON ts.team_id = m.away_team_id AND ts.season_id = m.season_id
  JOIN   player_seasons ps ON ps.team_season_id = ts.team_season_id
  WHERE  m.match_id = l_match;

  SELECT MIN(team_id) INTO l_other_team
  FROM   teams WHERE team_id NOT IN (l_team, l_away_team);

  DBMS_OUTPUT.PUT_LINE('Test data: match ' || l_match || ', player season ' || l_ps ||
                       ', team ' || l_team || ', away player season ' || l_away_ps);
  DBMS_OUTPUT.PUT_LINE('--- Valid statistics ---');
  run('Manager records valid statistics',          0,     6, l_match, l_ps, l_team);

  DBMS_OUTPUT.PUT_LINE('--- R1 no duplicates ---');
  run('R1 same player and match again',            -20010, 6, l_match, l_ps, l_team);

  DBMS_OUTPUT.PUT_LINE('--- R2 valid references ---');
  run('R2 match does not exist',                   -20011, 6, 999999, l_ps, l_team);
  run('R2 player season does not exist',           -20011, 6, l_match, 999999, l_team);
  run('R2 team did not play in the match',         -20011, 6, l_match, l_ps, l_other_team);

  DBMS_OUTPUT.PUT_LINE('--- R3 valid statistics ---');
  run('R3 negative attacks',                       -20012, 6, l_match, l_away_ps, l_away_team,
      p_att_tot => -5, p_att_err => 0, p_att_blo => 0, p_att_pt => 0);
  run('R3 serve errors more than serves',          -20012, 6, l_match, l_away_ps, l_away_team,
      p_serv_tot => 3, p_serv_err => 5);
  run('R3 errors + blocked + kills > attacks',     -20012, 6, l_match, l_away_ps, l_away_team,
      p_att_tot => 10, p_att_err => 4, p_att_blo => 3, p_att_pt => 6);

  DBMS_OUTPUT.PUT_LINE('--- R4 one team per player ---');
  run('R4 away player recorded for the home team', -20013, 6, l_match, l_away_ps, l_team);

  DBMS_OUTPUT.PUT_LINE('--- Access ---');
  run('R5 inactive coach cannot record',           -20001, 3, l_match, l_away_ps, l_away_team);
  run('R6 scout cannot record statistics',         -20002, 4, l_match, l_away_ps, l_away_team);
END;
/

-- The valid row recorded by the test
SELECT s.stat_id, p.first_name || ' ' || p.last_name AS player, s.match_id, s.team_id,
       s.att_tot, s.att_err, s.att_blo, s.att_pt, s.att_pct, s.attack_eff, s.entered_by
FROM   player_match_stats s
JOIN   player_seasons ps ON ps.player_season_id = s.player_season_id
JOIN   players p         ON p.player_id = ps.player_id
WHERE  s.stat_id = (SELECT MAX(stat_id) FROM player_match_stats);
