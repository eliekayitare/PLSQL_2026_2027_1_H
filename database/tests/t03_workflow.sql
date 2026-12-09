-- =====================================================================
-- CourtEdge - tests/t03_workflow.sql
-- Run as COURTEDGE (F5). Tests the scouting workflow, coach evaluations
-- (rule R6: own teams only) and user management. Prints PASS or FAIL.
-- Safe to run again.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  l_team        NUMBER;   -- team assigned to coach_jean
  l_season      NUMBER;   -- latest season of that team
  l_other_team  NUMBER;   -- a team coach_jean is NOT assigned to
  l_player      NUMBER;   -- player the scout reports on
  l_report      NUMBER;

  PROCEDURE result(p_test VARCHAR2, p_expect NUMBER, p_code NUMBER, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_code = p_expect THEN 'PASS ' ELSE 'FAIL ' END || p_test);
    IF p_msg IS NOT NULL THEN
      DBMS_OUTPUT.PUT_LINE('     ' || p_msg);
    END IF;
  END result;
BEGIN
  -- Test data: the team with the most seasons, its latest season, and the season's top scorer
  SELECT team_id, season_id INTO l_team, l_season
  FROM  (SELECT team_id, MAX(season_id) AS season_id, COUNT(*) AS seasons
         FROM   team_seasons GROUP BY team_id
         ORDER  BY seasons DESC, team_id)
  FETCH FIRST 1 ROW ONLY;

  SELECT MIN(team_id) INTO l_other_team FROM teams WHERE team_id <> l_team;

  SELECT ps.player_id INTO l_player
  FROM   player_season_summary s
  JOIN   player_seasons ps ON ps.player_season_id = s.player_season_id
  JOIN   team_seasons ts   ON ts.team_season_id   = ps.team_season_id
  WHERE  ts.season_id = l_season
  ORDER  BY s.total_points DESC
  FETCH FIRST 1 ROW ONLY;

  DBMS_OUTPUT.PUT_LINE('Test data: team ' || l_team || ', season ' || l_season ||
                       ', other team ' || l_other_team || ', player ' || l_player);

  -- ---------------- Administration ----------------
  DBMS_OUTPUT.PUT_LINE('--- Administration ---');
  BEGIN
    pkg_admin.assign_coach_team(p_admin_id => 1, p_coach_id => 2, p_team_id => l_team);
    result('Admin assigns coach_jean to a team', 0, 0, NULL);
  EXCEPTION WHEN OTHERS THEN result('Admin assigns coach_jean to a team', 0, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_admin.assign_coach_team(p_admin_id => 1, p_coach_id => 4, p_team_id => l_team);
    result('A scout cannot be assigned as a coach', -20016, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('A scout cannot be assigned as a coach', -20016, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_admin.set_user_status(p_admin_id => 6, p_user_id => 3, p_status => 'ACTIVE');
    result('R6 manager cannot manage users', -20002, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('R6 manager cannot manage users', -20002, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_admin.set_user_status(p_admin_id => 1, p_user_id => 1, p_status => 'INACTIVE');
    result('Admin cannot deactivate own account', -20016, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('Admin cannot deactivate own account', -20016, SQLCODE, SQLERRM); END;

  -- ---------------- Scouting workflow ----------------
  DBMS_OUTPUT.PUT_LINE('--- Scouting workflow ---');
  BEGIN
    pkg_scouting.submit_report(p_user_id => 4, p_player_id => l_player, p_rating => 8,
                               p_recommendation => 'SIGN',
                               p_strengths => 'Top scorer, strong serve',
                               p_weaknesses => 'Reception under pressure');
    l_report := pkg_scouting.last_report_id;
    result('Scout submits a report', 0, 0, NULL);
  EXCEPTION WHEN OTHERS THEN result('Scout submits a report', 0, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_scouting.submit_report(p_user_id => 2, p_player_id => l_player, p_rating => 7,
                               p_recommendation => 'MONITOR');
    result('R6 coach cannot submit a report', -20002, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('R6 coach cannot submit a report', -20002, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_scouting.submit_report(p_user_id => 4, p_player_id => l_player, p_rating => 15,
                               p_recommendation => 'SIGN');
    result('Rating 15 is refused', -20016, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('Rating 15 is refused', -20016, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_scouting.review_report(p_user_id => 4, p_report_id => l_report, p_decision => 'APPROVED');
    result('R6 scout cannot review a report', -20002, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('R6 scout cannot review a report', -20002, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_scouting.review_report(p_user_id => 6, p_report_id => l_report, p_decision => 'APPROVED',
                               p_comment => 'Agreed, start contract talks');
    result('Manager approves the report', 0, 0, NULL);
  EXCEPTION WHEN OTHERS THEN result('Manager approves the report', 0, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_scouting.review_report(p_user_id => 6, p_report_id => l_report, p_decision => 'REJECTED');
    result('A report cannot be reviewed twice', -20015, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('A report cannot be reviewed twice', -20015, SQLCODE, SQLERRM); END;

  -- ---------------- Coach evaluations ----------------
  DBMS_OUTPUT.PUT_LINE('--- Coach evaluations (R6) ---');
  BEGIN
    pkg_coach.record_team_evaluation(p_user_id => 2, p_team_id => l_team, p_season_id => l_season,
                                     p_strengths => 'Strong block in sets 1 and 2',
                                     p_weaknesses => 'Too many serve errors in set 4',
                                     p_tactical_notes => 'Use float serves against their libero');
    result('Coach evaluates an assigned team', 0, 0, NULL);
  EXCEPTION WHEN OTHERS THEN result('Coach evaluates an assigned team', 0, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_coach.record_team_evaluation(p_user_id => 2, p_team_id => l_other_team, p_season_id => l_season,
                                     p_strengths => 'x', p_weaknesses => 'y');
    result('R6 coach cannot evaluate another team', -20003, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('R6 coach cannot evaluate another team', -20003, SQLCODE, SQLERRM); END;

  BEGIN
    pkg_coach.record_team_evaluation(p_user_id => 3, p_team_id => l_team, p_season_id => l_season,
                                     p_strengths => 'x', p_weaknesses => 'y');
    result('R5 inactive coach cannot evaluate', -20001, 0, 'it was accepted');
  EXCEPTION WHEN OTHERS THEN result('R5 inactive coach cannot evaluate', -20001, SQLCODE, SQLERRM); END;
END;
/

-- The scouting report and its review
SELECT report_id, player_id, scout_id, rating, recommendation, status, reviewed_by, review_comment
FROM   scouting_reports ORDER BY report_id DESC FETCH FIRST 3 ROWS ONLY;

-- The decision is in the history
EXEC pkg_audit.show_history(p_user_id => 1, p_rows => 5);
