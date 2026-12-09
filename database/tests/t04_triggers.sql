-- =====================================================================
-- CourtEdge - tests/t04_triggers.sql
-- Run as COURTEDGE (F5). Fires each of the 4 automatic triggers and
-- checks its result. Prints PASS or FAIL. Safe to run again.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  l_match     NUMBER;
  l_ps        NUMBER;
  l_team      NUMBER;
  l_avg       NUMBER;
  l_stat      NUMBER;
  l_eff       NUMBER;
  l_before    NUMBER;
  l_after     NUMBER;
  l_alerts_0  NUMBER;
  l_alerts_1  NUMBER;
  l_notif_0   NUMBER;
  l_notif_1   NUMBER;
  l_report    NUMBER;
  l_status    VARCHAR2(20);
  l_player    NUMBER;

  PROCEDURE check_it(p_test VARCHAR2, p_ok BOOLEAN, p_detail VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_ok THEN 'PASS ' ELSE 'FAIL ' END || p_test);
    DBMS_OUTPUT.PUT_LINE('     ' || p_detail);
  END check_it;
BEGIN
  -- Test data: a strong attacker (season average >= 0.25, 100+ attacks) and a
  -- match of his team in that season in which he has no statistics yet
  SELECT ps.player_season_id, m.match_id, ts.team_id, s.avg_attack_eff
  INTO   l_ps, l_match, l_team, l_avg
  FROM   player_season_summary s
  JOIN   player_seasons ps ON ps.player_season_id = s.player_season_id
  JOIN   team_seasons ts   ON ts.team_season_id   = ps.team_season_id
  JOIN   matches m         ON m.season_id = ts.season_id
                          AND ts.team_id IN (m.home_team_id, m.away_team_id)
  WHERE  s.avg_attack_eff >= 0.25
  AND    s.total_attacks  >= 100
  AND    NOT EXISTS (SELECT 1 FROM player_match_stats x
                     WHERE x.match_id = m.match_id AND x.player_season_id = ps.player_season_id)
  ORDER  BY m.match_date DESC
  FETCH FIRST 1 ROW ONLY;

  DBMS_OUTPUT.PUT_LINE('Test data: player season ' || l_ps || ' (season average ' ||
                       TO_CHAR(l_avg, 'FM0.000') || '), match ' || l_match || ', team ' || l_team);

  SELECT matches_played INTO l_before FROM player_season_summary WHERE player_season_id = l_ps;
  SELECT COUNT(*) INTO l_alerts_0 FROM performance_alerts;

  -- A very poor match: 20 attacks, 3 kills, 8 errors, 2 blocked -> efficiency -0.350
  pkg_stats.record_player_stats(
    p_user_id => 6, p_match_id => l_match, p_player_season_id => l_ps, p_team_id => l_team,
    p_pt_tot => 4, p_serv_tot => 12, p_serv_err => 3, p_serv_pt => 0,
    p_rec_tot => 10, p_rec_err => 2, p_rec_pos_pct => 40, p_rec_perf_pct => 20,
    p_att_tot => 20, p_att_err => 8, p_att_blo => 2, p_att_pt => 3, p_blo_pt => 1);
  l_stat := pkg_stats.last_stat_id;

  -- T1: calculated value filled in automatically
  SELECT attack_eff INTO l_eff FROM player_match_stats WHERE stat_id = l_stat;
  check_it('T1 attack efficiency calculated by trigger', l_eff = -0.35,
           'attack_eff = ' || TO_CHAR(l_eff, 'FM990.000') || ' (expected -0.350)');

  -- T2: alert created because -0.350 is far below the season average
  SELECT COUNT(*) INTO l_alerts_1 FROM performance_alerts;
  check_it('T2 performance alert created', l_alerts_1 = l_alerts_0 + 1,
           'alerts before ' || l_alerts_0 || ', after ' || l_alerts_1);

  -- T3: season totals updated
  SELECT matches_played INTO l_after FROM player_season_summary WHERE player_season_id = l_ps;
  check_it('T3 season totals updated', l_after = l_before + 1,
           'matches played before ' || l_before || ', after ' || l_after);

  -- T4: new report becomes PENDING_REVIEW and managers are notified
  SELECT ps.player_id INTO l_player FROM player_seasons ps WHERE ps.player_season_id = l_ps;
  SELECT COUNT(*) INTO l_notif_0 FROM notifications;
  pkg_scouting.submit_report(p_user_id => 4, p_player_id => l_player, p_rating => 6,
                             p_recommendation => 'MONITOR',
                             p_weaknesses => 'Very poor attacking match');
  l_report := pkg_scouting.last_report_id;
  SELECT status INTO l_status FROM scouting_reports WHERE report_id = l_report;
  SELECT COUNT(*) INTO l_notif_1 FROM notifications;
  check_it('T4 new report set to PENDING_REVIEW', l_status = 'PENDING_REVIEW',
           'report ' || l_report || ' status ' || l_status);
  check_it('T4 managers notified', l_notif_1 >= l_notif_0 + 2,
           'notifications before ' || l_notif_0 || ', after ' || l_notif_1 ||
           ' (one per active manager)');

  -- T4: the scout is told the decision
  pkg_scouting.review_report(p_user_id => 7, p_report_id => l_report, p_decision => 'REJECTED',
                             p_comment => 'One bad match is not enough evidence');
  SELECT COUNT(*) INTO l_notif_0 FROM notifications
  WHERE  user_id = 4 AND related_id = l_report AND message LIKE '%rejected%';
  check_it('T4 scout notified of the decision', l_notif_0 = 1,
           'notifications for scout_eric about report ' || l_report || ': ' || l_notif_0);
END;
/

-- What the triggers produced
SELECT alert_id, alert_type, actual_value, expected_value, message
FROM   performance_alerts ORDER BY alert_id DESC FETCH FIRST 1 ROW ONLY;

SELECT n.notification_id, u.username, n.message
FROM   notifications n JOIN app_users u ON u.user_id = n.user_id
ORDER  BY n.notification_id DESC FETCH FIRST 3 ROWS ONLY;

-- History written by the audit triggers
EXEC pkg_audit.show_history(p_user_id => 1, p_rows => 6);
