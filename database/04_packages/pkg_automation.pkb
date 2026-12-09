-- =====================================================================
-- CourtEdge - PKG_AUTOMATION body
-- Run as COURTEDGE (F5), after pkg_automation.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_automation AS

  PROCEDURE check_performance(p_stat_id          IN NUMBER,
                              p_player_season_id IN NUMBER,
                              p_team_id          IN NUMBER,
                              p_attack_eff       IN NUMBER,
                              p_att_tot          IN NUMBER) IS
    l_player_id   players.player_id%TYPE;
    l_player_name VARCHAR2(130);
    l_season_avg  player_season_summary.avg_attack_eff%TYPE;
    l_predicted   predictions.predicted_attack_eff%TYPE;
    l_expected    NUMBER;
    l_type        performance_alerts.alert_type%TYPE;
    l_threshold   NUMBER;
    l_message     VARCHAR2(400);
    l_alert_id    performance_alerts.alert_id%TYPE;
  BEGIN
    -- Too few attacks to judge, or nothing to measure
    IF p_attack_eff IS NULL OR NVL(p_att_tot, 0) < pkg_rules.c_min_attack_attempts THEN
      RETURN;
    END IF;

    SELECT p.player_id, p.first_name || ' ' || p.last_name
    INTO   l_player_id, l_player_name
    FROM   player_seasons ps JOIN players p ON p.player_id = ps.player_id
    WHERE  ps.player_season_id = p_player_season_id;

    -- Expected value: the latest stored prediction, otherwise the season average so far
    SELECT MAX(predicted_attack_eff) KEEP (DENSE_RANK LAST ORDER BY created_at)
    INTO   l_predicted
    FROM   predictions WHERE player_id = l_player_id;

    SELECT MAX(avg_attack_eff) INTO l_season_avg
    FROM   player_season_summary
    WHERE  player_season_id = p_player_season_id
    AND    total_attacks >= pkg_rules.c_min_attack_attempts;

    IF l_predicted IS NOT NULL THEN
      l_expected := l_predicted;
      l_type     := 'BELOW_PREDICTION';
    ELSIF l_season_avg IS NOT NULL THEN
      l_expected := l_season_avg;
      l_type     := 'PERFORMANCE_DROP';
    ELSE
      RETURN;                                   -- no history yet: nothing to compare with
    END IF;

    -- Alert when the value is more than c_alert_drop_pct % below what was expected
    l_threshold := l_expected - ABS(l_expected) * pkg_rules.c_alert_drop_pct / 100;
    IF p_attack_eff >= l_threshold THEN
      RETURN;
    END IF;

    l_message := l_player_name || ': attack efficiency ' || TO_CHAR(p_attack_eff, 'FM990.000') ||
                 ' is below the ' ||
                 CASE l_type WHEN 'BELOW_PREDICTION' THEN 'predicted ' ELSE 'season average ' END ||
                 TO_CHAR(l_expected, 'FM990.000') || ' by more than ' ||
                 pkg_rules.c_alert_drop_pct || '%.';

    INSERT INTO performance_alerts (player_id, stat_id, alert_type, actual_value, expected_value, message)
    VALUES (l_player_id, p_stat_id, l_type, p_attack_eff, l_expected, l_message)
    RETURNING alert_id INTO l_alert_id;

    -- Tell the coaches of that team
    INSERT INTO notifications (user_id, message, related_table, related_id)
    SELECT ct.user_id, 'Performance alert: ' || l_message, 'PERFORMANCE_ALERTS', l_alert_id
    FROM   coach_teams ct JOIN app_users u ON u.user_id = ct.user_id
    WHERE  ct.team_id = p_team_id AND u.status = 'ACTIVE';
  END check_performance;

  PROCEDURE update_season_totals(p_player_season_id IN NUMBER,
                                 p_d_matches  IN NUMBER,
                                 p_d_points   IN NUMBER,
                                 p_d_attacks  IN NUMBER,
                                 p_d_kills    IN NUMBER,
                                 p_d_att_err  IN NUMBER,
                                 p_d_att_blo  IN NUMBER,
                                 p_d_serves   IN NUMBER,
                                 p_d_serv_err IN NUMBER,
                                 p_d_aces     IN NUMBER,
                                 p_d_blocks   IN NUMBER) IS
  BEGIN
    MERGE INTO player_season_summary s
    USING (SELECT p_player_season_id AS player_season_id FROM dual) x
    ON    (s.player_season_id = x.player_season_id)
    WHEN MATCHED THEN UPDATE SET
      -- the right-hand side always uses the values from before this update
      s.matches_played  = s.matches_played  + p_d_matches,
      s.total_points    = s.total_points    + p_d_points,
      s.total_attacks   = s.total_attacks   + p_d_attacks,
      s.total_kills     = s.total_kills     + p_d_kills,
      s.total_att_err   = s.total_att_err   + p_d_att_err,
      s.total_att_blo   = s.total_att_blo   + p_d_att_blo,
      s.total_serves    = s.total_serves    + p_d_serves,
      s.total_serve_err = s.total_serve_err + p_d_serv_err,
      s.total_aces      = s.total_aces      + p_d_aces,
      s.total_blocks    = s.total_blocks    + p_d_blocks,
      s.avg_attack_eff  = ROUND(((s.total_kills + p_d_kills) - (s.total_att_err + p_d_att_err)
                                 - (s.total_att_blo + p_d_att_blo))
                                / NULLIF(s.total_attacks + p_d_attacks, 0), 3),
      s.last_updated    = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT
      (player_season_id, matches_played, total_points, total_attacks, total_kills,
       total_att_err, total_att_blo, total_serves, total_serve_err, total_aces,
       total_blocks, avg_attack_eff, last_updated)
    VALUES
      (p_player_season_id, p_d_matches, p_d_points, p_d_attacks, p_d_kills,
       p_d_att_err, p_d_att_blo, p_d_serves, p_d_serv_err, p_d_aces, p_d_blocks,
       ROUND((p_d_kills - p_d_att_err - p_d_att_blo) / NULLIF(p_d_attacks, 0), 3),
       SYSTIMESTAMP);
  END update_season_totals;

  PROCEDURE notify_report_submitted(p_report_id IN NUMBER, p_player_id IN NUMBER) IS
  BEGIN
    INSERT INTO notifications (user_id, message, related_table, related_id)
    SELECT u.user_id,
           'Scouting report ' || p_report_id || ' on ' ||
           (SELECT first_name || ' ' || last_name FROM players WHERE player_id = p_player_id) ||
           ' is waiting for your review.',
           'SCOUTING_REPORTS', p_report_id
    FROM   app_users u JOIN roles r ON r.role_id = u.role_id
    WHERE  r.role_code = 'MANAGER' AND u.status = 'ACTIVE';
  END notify_report_submitted;

  PROCEDURE notify_report_reviewed(p_report_id IN NUMBER, p_scout_id IN NUMBER,
                                   p_status    IN VARCHAR2) IS
  BEGIN
    INSERT INTO notifications (user_id, message, related_table, related_id)
    VALUES (p_scout_id, 'Your scouting report ' || p_report_id || ' was ' || LOWER(p_status) || '.',
            'SCOUTING_REPORTS', p_report_id);
  END notify_report_reviewed;

END pkg_automation;
/
