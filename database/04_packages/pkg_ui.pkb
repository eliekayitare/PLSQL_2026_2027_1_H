-- =====================================================================
-- CourtEdge - PKG_UI body
-- Run as COURTEDGE (F5), after pkg_ui.pks. Then grant it to the app
-- user: GRANT EXECUTE ON pkg_ui TO courtedge_app; (in 08_grants_app.sql)
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_ui AS

  -- -------------------------------------------------------------------
  -- Output helpers
  -- -------------------------------------------------------------------
  PROCEDURE out(p_text IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_text);
  END out;

  PROCEDURE title(p_text IN VARCHAR2) IS
  BEGIN
    out;
    out('=== ' || p_text || ' ===');
  END title;

  -- Every procedure ends here when something is refused: undo, then show the reason
  PROCEDURE fail(p_message IN VARCHAR2) IS
  BEGIN
    ROLLBACK;
    out;
    out('ERROR: ' || REGEXP_REPLACE(p_message, CHR(10) || 'ORA-06512.*', '', 1, 0, 'n'));
  END fail;

  FUNCTION f3(p_value IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(TO_CHAR(p_value, 'FM990.000'), '-');
  END f3;

  FUNCTION f1(p_value IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(TO_CHAR(p_value, 'FM9990.0'), '-');
  END f1;

  -- Finds one player by name (exact name first, then part of the name)
  FUNCTION find_player(p_name IN VARCHAR2) RETURN NUMBER IS
    l_id    players.player_id%TYPE;
    l_count PLS_INTEGER;
    l_list  VARCHAR2(400);
  BEGIN
    SELECT COUNT(*), MIN(player_id) INTO l_count, l_id
    FROM   players
    WHERE  LOWER(first_name || ' ' || last_name) = LOWER(TRIM(p_name));
    IF l_count = 1 THEN
      RETURN l_id;
    END IF;

    SELECT COUNT(*), MIN(player_id),
           SUBSTR(LISTAGG(first_name || ' ' || last_name, ', ' ON OVERFLOW TRUNCATE) WITHIN GROUP (ORDER BY last_name), 1, 300)
    INTO   l_count, l_id, l_list
    FROM   players
    WHERE  LOWER(first_name || ' ' || last_name) LIKE '%' || LOWER(TRIM(p_name)) || '%';

    IF l_count = 0 THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference, 'No player found for "' || p_name || '".');
    ELSIF l_count > 1 THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        l_count || ' players match "' || p_name || '": ' || l_list || '. Please give the full name.');
    END IF;
    RETURN l_id;
  END find_player;

  FUNCTION season_id_of(p_label IN VARCHAR2) RETURN NUMBER IS
    l_id seasons.season_id%TYPE;
  BEGIN
    SELECT season_id INTO l_id FROM seasons WHERE season_label = p_label;
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'Unknown season ' || p_label || '. Use a label such as 2018/19.');
  END season_id_of;

  -- -------------------------------------------------------------------
  -- Everyone
  -- -------------------------------------------------------------------
  PROCEDURE help(p_user_id IN NUMBER) IS
    CURSOR c_actions(cp_user NUMBER) IS
      SELECT p.action_code
      FROM   app_users u JOIN role_permissions p ON p.role_id = u.role_id
      WHERE  u.user_id = cp_user
      ORDER  BY p.action_code;
    l_name   app_users.full_name%TYPE;
    l_role   roles.role_name%TYPE;
    l_status app_users.status%TYPE;
  BEGIN
    BEGIN
      SELECT u.full_name, r.role_name, u.status INTO l_name, l_role, l_status
      FROM   app_users u JOIN roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_unknown_user, 'Unknown user id ' || p_user_id || '.');
    END;

    title('CourtEdge - ' || l_name || ' (' || l_role || ', ' || l_status || ')');
    IF l_status <> 'ACTIVE' THEN
      out('Your account is ' || LOWER(l_status) || '. You cannot use CourtEdge. Contact the administrator.');
      RETURN;
    END IF;
    out('You can run (always add p_user_id => ' || p_user_id || '):');
    out('  pkg_ui.show_my_notifications');
    FOR a IN c_actions(p_user_id) LOOP
      out(CASE a.action_code
            WHEN 'VIEW_ANALYTICS'    THEN '  pkg_ui.show_top_players / show_player_profile / compare_players / show_team_report / show_alerts'
            WHEN 'VIEW_PREDICTIONS'  THEN '  pkg_ui.show_predictions'
            WHEN 'RECORD_STATS'      THEN '  pkg_ui.record_match_stats'
            WHEN 'SUBMIT_REPORT'     THEN '  pkg_ui.submit_scouting_report'
            WHEN 'REVIEW_REPORT'     THEN '  pkg_ui.show_pending_reports / review_scouting_report'
            WHEN 'RECORD_EVALUATION' THEN '  pkg_ui.record_team_evaluation'
            WHEN 'MANAGE_USERS'      THEN '  pkg_ui.show_users / create_user / set_user_status / assign_coach_team'
            WHEN 'RUN_LOAD'          THEN '  pkg_ui.run_data_load / show_load_report'
            WHEN 'VIEW_AUDIT'        THEN '  pkg_ui.show_audit_history'
            WHEN 'SAVE_PREDICTION'   THEN '  (prediction notebook 03_prediction.ipynb)'
          END);
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END help;

  PROCEDURE show_my_notifications(p_user_id IN NUMBER, p_mark_read IN VARCHAR2 DEFAULT 'Y') IS
    CURSOR c_notes(cp_user NUMBER) IS
      SELECT notification_id, created_at, message, is_read
      FROM   notifications
      WHERE  user_id = cp_user
      ORDER  BY notification_id DESC
      FETCH FIRST 15 ROWS ONLY;
    l_found BOOLEAN := FALSE;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');
    title('Your notifications (* = new)');
    FOR n IN c_notes(p_user_id) LOOP
      l_found := TRUE;
      out(CASE n.is_read WHEN 'N' THEN '* ' ELSE '  ' END ||
          TO_CHAR(n.created_at, 'DD-MON HH24:MI') || '  ' || n.message);
    END LOOP;
    IF NOT l_found THEN
      out('No notifications.');
    END IF;
    IF UPPER(p_mark_read) = 'Y' THEN
      UPDATE notifications SET is_read = 'Y' WHERE user_id = p_user_id AND is_read = 'N';
      COMMIT;
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_my_notifications;

  -- -------------------------------------------------------------------
  -- Analytics
  -- -------------------------------------------------------------------
  PROCEDURE show_top_players(p_user_id     IN NUMBER,
                             p_season      IN VARCHAR2 DEFAULT '2018/19',
                             p_competition IN VARCHAR2 DEFAULT 'Men',
                             p_position    IN VARCHAR2 DEFAULT NULL,
                             p_top         IN NUMBER   DEFAULT 10) IS
    CURSOR c_top(cp_season VARCHAR2, cp_comp VARCHAR2, cp_pos VARCHAR2, cp_min NUMBER) IS
      SELECT player_name, team_name, position, matches_played, total_attacks, kill_pct, attack_eff
      FROM   v_player_season_stats
      WHERE  season = cp_season
      AND    LOWER(competition) = LOWER(cp_comp)
      AND   (cp_pos IS NULL OR LOWER(position) = LOWER(cp_pos))
      AND    total_attacks >= cp_min
      ORDER  BY attack_eff DESC;
    l_rank PLS_INTEGER := 0;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');
    title('Top ' || p_top || ' attackers - ' || p_competition || ' ' || p_season ||
          CASE WHEN p_position IS NOT NULL THEN ' - ' || p_position END ||
          ' (min ' || pkg_rules.c_min_season_attacks || ' attacks)');
    out(RPAD('#', 4) || RPAD('PLAYER', 28) || RPAD('TEAM', 28) || RPAD('POSITION', 16) ||
        LPAD('MATCHES', 8) || LPAD('ATTACKS', 9) || LPAD('KILL %', 8) || LPAD('EFF', 8));
    FOR r IN c_top(p_season, p_competition, p_position, pkg_rules.c_min_season_attacks) LOOP
      l_rank := l_rank + 1;
      EXIT WHEN l_rank > p_top;
      out(RPAD(l_rank, 4) || RPAD(SUBSTR(r.player_name, 1, 27), 28) ||
          RPAD(SUBSTR(r.team_name, 1, 27), 28) || RPAD(r.position, 16) ||
          LPAD(r.matches_played, 8) || LPAD(r.total_attacks, 9) ||
          LPAD(f1(r.kill_pct), 8) || LPAD(f3(r.attack_eff), 8));
    END LOOP;
    IF l_rank = 0 THEN
      out('No players found. Seasons are 2013/14 to 2018/19; competition is Men or Women.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_top_players;

  PROCEDURE show_player_profile(p_user_id IN NUMBER, p_player_name IN VARCHAR2) IS
    CURSOR c_seasons(cp_player NUMBER) IS
      SELECT season, competition, team_name, position, matches_played, points_per_match,
             total_attacks, kill_pct, attack_eff, total_aces, total_blocks, positive_reception_pct
      FROM   v_player_season_stats
      WHERE  player_id = cp_player
      ORDER  BY start_year;
    l_player  players%ROWTYPE;
    l_id      players.player_id%TYPE;
    l_pred    NUMBER;
    l_reports PLS_INTEGER;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');
    l_id := find_player(p_player_name);        -- private function: call it outside the SQL
    SELECT * INTO l_player FROM players WHERE player_id = l_id;

    title(l_player.first_name || ' ' || l_player.last_name);
    out('Born ' || NVL(TO_CHAR(l_player.birth_date, 'DD-MON-YYYY'), '-') ||
        ' | ' || NVL(l_player.nationality, '-') ||
        ' | height ' || NVL(TO_CHAR(l_player.height_cm), '-') || ' cm');
    out;
    out(RPAD('SEASON', 9) || RPAD('TEAM', 28) || RPAD('POSITION', 16) || LPAD('MATCHES', 8) ||
        LPAD('PTS/M', 7) || LPAD('ATTACKS', 9) || LPAD('KILL %', 8) || LPAD('EFF', 8) ||
        LPAD('ACES', 6) || LPAD('BLOCKS', 8) || LPAD('POS REC %', 11));
    FOR s IN c_seasons(l_player.player_id) LOOP
      out(RPAD(s.season, 9) || RPAD(SUBSTR(s.team_name, 1, 27), 28) || RPAD(s.position, 16) ||
          LPAD(s.matches_played, 8) || LPAD(f1(s.points_per_match), 7) || LPAD(s.total_attacks, 9) ||
          LPAD(f1(s.kill_pct), 8) || LPAD(f3(s.attack_eff), 8) || LPAD(s.total_aces, 6) ||
          LPAD(s.total_blocks, 8) || LPAD(f1(s.positive_reception_pct), 11));
    END LOOP;

    SELECT MAX(predicted_attack_eff) KEEP (DENSE_RANK LAST ORDER BY created_at)
    INTO   l_pred FROM predictions WHERE player_id = l_player.player_id AND target_match_id IS NULL;
    SELECT COUNT(*) INTO l_reports FROM scouting_reports WHERE player_id = l_player.player_id;
    out;
    out('Predicted attack efficiency next match: ' || f3(l_pred) ||
        ' | scouting reports: ' || l_reports);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_player_profile;

  PROCEDURE compare_players(p_user_id IN NUMBER,
                            p_player1 IN VARCHAR2,
                            p_player2 IN VARCHAR2,
                            p_season  IN VARCHAR2 DEFAULT '2018/19') IS
    CURSOR c_stats(cp_player NUMBER, cp_season VARCHAR2) IS
      SELECT * FROM v_player_season_stats
      WHERE  player_id = cp_player AND season = cp_season
      ORDER  BY matches_played DESC;
    a c_stats%ROWTYPE;
    b c_stats%ROWTYPE;

    PROCEDURE show_row(p_label VARCHAR2, p_a VARCHAR2, p_b VARCHAR2) IS
    BEGIN
      out(RPAD(p_label, 22) || RPAD(NVL(p_a, '-'), 30) || NVL(p_b, '-'));
    END show_row;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');

    OPEN c_stats(find_player(p_player1), p_season); FETCH c_stats INTO a; CLOSE c_stats;
    OPEN c_stats(find_player(p_player2), p_season); FETCH c_stats INTO b; CLOSE c_stats;

    title('Player comparison - ' || p_season);
    show_row('',                     NVL(a.player_name, p_player1), NVL(b.player_name, p_player2));
    show_row('Team',                 a.team_name,                     b.team_name);
    show_row('Position',             a.position,                      b.position);
    show_row('Matches',              a.matches_played,                b.matches_played);
    show_row('Points per match',     f1(a.points_per_match),          f1(b.points_per_match));
    show_row('Attacks',              a.total_attacks,                 b.total_attacks);
    show_row('Kill %',               f1(a.kill_pct),                  f1(b.kill_pct));
    show_row('Attack efficiency',    f3(a.attack_eff),                f3(b.attack_eff));
    show_row('Aces',                 a.total_aces,                    b.total_aces);
    show_row('Serve error %',        f1(a.serve_error_pct),           f1(b.serve_error_pct));
    show_row('Blocks',               a.total_blocks,                  b.total_blocks);
    show_row('Positive reception %', f1(a.positive_reception_pct),    f1(b.positive_reception_pct));
    IF a.player_id IS NULL OR b.player_id IS NULL THEN
      out('(-) = no data for that player in ' || p_season);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END compare_players;

  PROCEDURE show_team_report(p_user_id   IN NUMBER,
                             p_team_name IN VARCHAR2,
                             p_season    IN VARCHAR2 DEFAULT '2018/19') IS
    CURSOR c_team(cp_name VARCHAR2, cp_season VARCHAR2) IS
      SELECT * FROM v_ai_team_season
      WHERE  season = cp_season AND LOWER(team_name) LIKE '%' || LOWER(TRIM(cp_name)) || '%';
    CURSOR c_scorers(cp_team VARCHAR2, cp_season VARCHAR2) IS
      SELECT player_name, position, matches_played, total_points, attack_eff
      FROM   v_player_season_stats
      WHERE  team_name = cp_team AND season = cp_season
      ORDER  BY total_points DESC
      FETCH FIRST 5 ROWS ONLY;
    t     c_team%ROWTYPE;
    l_n   PLS_INTEGER := 0;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');
    OPEN c_team(p_team_name, p_season);
    FETCH c_team INTO t;
    CLOSE c_team;
    IF t.team_name IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        'No team matching "' || p_team_name || '" in ' || p_season || '.');
    END IF;

    title(t.team_name || ' - ' || t.competition || ' ' || t.season);
    out('Record ............ ' || t.wins || ' wins, ' || t.losses || ' losses (' || f1(t.win_pct) || '%)');
    out('Sets .............. ' || t.sets_won || ' won, ' || t.sets_lost || ' lost');
    out('Attack efficiency . ' || f3(t.avg_attack_eff) || ' per match');
    out('Positive reception  ' || f1(t.avg_positive_reception_pct) || '%');
    out('Aces .............. ' || f1(t.avg_ace_pct) || '% of serves');
    out('Serve errors ...... ' || f1(t.avg_serve_error_pct) || '% of serves');
    out;
    out('Top scorers:');
    FOR s IN c_scorers(t.team_name, p_season) LOOP
      l_n := l_n + 1;
      out('  ' || l_n || '. ' || RPAD(s.player_name, 28) || RPAD(s.position, 16) ||
          LPAD(s.total_points, 5) || ' points in ' || s.matches_played || ' matches, eff ' ||
          f3(s.attack_eff));
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_team_report;

  PROCEDURE show_alerts(p_user_id IN NUMBER, p_rows IN NUMBER DEFAULT 10) IS
    CURSOR c_alerts(cp_rows NUMBER) IS
      SELECT created_at, alert_type, message
      FROM   v_ai_alerts ORDER BY created_at DESC FETCH FIRST cp_rows ROWS ONLY;
    l_found BOOLEAN := FALSE;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_ANALYTICS');
    title('Latest performance alerts');
    FOR a IN c_alerts(p_rows) LOOP
      l_found := TRUE;
      out(TO_CHAR(a.created_at, 'DD-MON HH24:MI') || '  ' || RPAD(a.alert_type, 18) || a.message);
    END LOOP;
    IF NOT l_found THEN
      out('No alerts.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_alerts;

  PROCEDURE show_predictions(p_user_id IN NUMBER, p_player_name IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_eval IS
      SELECT method, test_period, n_obs, mae, rmse, is_chosen FROM prediction_eval ORDER BY mae;
    CURSOR c_next(cp_player NUMBER) IS
      SELECT player_name, predicted_attack_eff, last_training_date
      FROM   v_q7_player_forecast
      WHERE  forecast_for = 'Next match'
      AND   (cp_player IS NULL OR player_id = cp_player)
      ORDER  BY predicted_attack_eff DESC
      FETCH FIRST 10 ROWS ONLY;
    l_player NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'VIEW_PREDICTIONS');
    IF p_player_name IS NOT NULL THEN
      l_player := find_player(p_player_name);
    END IF;

    title('Prediction methods (test on the same matches)');
    out(RPAD('METHOD', 20) || RPAD('TEST PERIOD', 16) || LPAD('MATCHES', 8) ||
        LPAD('MAE', 8) || LPAD('RMSE', 8) || '  CHOSEN');
    FOR e IN c_eval LOOP
      out(RPAD(e.method, 20) || RPAD(e.test_period, 16) || LPAD(e.n_obs, 8) ||
          LPAD(TO_CHAR(e.mae, 'FM0.0000'), 8) || LPAD(TO_CHAR(e.rmse, 'FM0.0000'), 8) ||
          '  ' || e.is_chosen);
    END LOOP;

    title('Predicted attack efficiency for the next match');
    FOR n IN c_next(l_player) LOOP
      out(RPAD(n.player_name, 30) || LPAD(f3(n.predicted_attack_eff), 8) ||
          '   (based on matches up to ' || TO_CHAR(n.last_training_date, 'DD-MON-YYYY') || ')');
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_predictions;

  -- -------------------------------------------------------------------
  -- Match statistics
  -- -------------------------------------------------------------------
  PROCEDURE record_match_stats(p_user_id          IN NUMBER,
                               p_match_id         IN NUMBER,
                               p_player_season_id IN NUMBER,
                               p_team_id          IN NUMBER,
                               p_pt_tot           IN NUMBER DEFAULT 0,
                               p_serv_tot         IN NUMBER DEFAULT 0,
                               p_serv_err         IN NUMBER DEFAULT 0,
                               p_serv_pt          IN NUMBER DEFAULT 0,
                               p_rec_tot          IN NUMBER DEFAULT 0,
                               p_rec_err          IN NUMBER DEFAULT 0,
                               p_att_tot          IN NUMBER DEFAULT 0,
                               p_att_err          IN NUMBER DEFAULT 0,
                               p_att_blo          IN NUMBER DEFAULT 0,
                               p_att_pt           IN NUMBER DEFAULT 0,
                               p_blo_pt           IN NUMBER DEFAULT 0) IS
    CURSOR c_alert(cp_stat NUMBER) IS
      SELECT message FROM performance_alerts WHERE stat_id = cp_stat;
  BEGIN
    title('Record match statistics');
    pkg_stats.record_player_stats(
      p_user_id => p_user_id, p_match_id => p_match_id, p_player_season_id => p_player_season_id,
      p_team_id => p_team_id, p_pt_tot => p_pt_tot, p_serv_tot => p_serv_tot,
      p_serv_err => p_serv_err, p_serv_pt => p_serv_pt, p_rec_tot => p_rec_tot,
      p_rec_err => p_rec_err, p_att_tot => p_att_tot, p_att_err => p_att_err,
      p_att_blo => p_att_blo, p_att_pt => p_att_pt, p_blo_pt => p_blo_pt);
    FOR a IN c_alert(pkg_stats.last_stat_id) LOOP
      out('ALERT created automatically: ' || a.message);
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END record_match_stats;

  -- -------------------------------------------------------------------
  -- Scouting
  -- -------------------------------------------------------------------
  PROCEDURE submit_scouting_report(p_user_id        IN NUMBER,
                                   p_player_name    IN VARCHAR2,
                                   p_rating         IN NUMBER,
                                   p_recommendation IN VARCHAR2,
                                   p_strengths      IN VARCHAR2 DEFAULT NULL,
                                   p_weaknesses     IN VARCHAR2 DEFAULT NULL) IS
    l_player NUMBER;
  BEGIN
    title('Submit scouting report');
    pkg_security.check_access(p_user_id, 'SUBMIT_REPORT');
    l_player := find_player(p_player_name);
    pkg_scouting.submit_report(p_user_id, l_player, p_rating, p_recommendation,
                               p_strengths, p_weaknesses);
    out('The managers have been notified automatically.');
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END submit_scouting_report;

  PROCEDURE show_pending_reports(p_user_id IN NUMBER) IS
    CURSOR c_pending IS
      SELECT r.report_id, r.submitted_at, p.first_name || ' ' || p.last_name AS player_name,
             u.username AS scout, r.rating, r.recommendation, r.strengths, r.weaknesses
      FROM   scouting_reports r
      JOIN   players p   ON p.player_id = r.player_id
      JOIN   app_users u ON u.user_id   = r.scout_id
      WHERE  r.status = 'PENDING_REVIEW'
      ORDER  BY r.report_id;
    l_found BOOLEAN := FALSE;
  BEGIN
    pkg_security.check_access(p_user_id, 'REVIEW_REPORT');
    title('Scouting reports waiting for review');
    FOR r IN c_pending LOOP
      l_found := TRUE;
      out('Report ' || r.report_id || ' - ' || r.player_name || ' - by ' || r.scout ||
          ' on ' || TO_CHAR(r.submitted_at, 'DD-MON-YYYY'));
      out('   rating ' || r.rating || ', ' || r.recommendation ||
          ' | strengths: ' || NVL(r.strengths, '-') || ' | weaknesses: ' || NVL(r.weaknesses, '-'));
    END LOOP;
    IF NOT l_found THEN
      out('Nothing to review.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_pending_reports;

  PROCEDURE review_scouting_report(p_user_id   IN NUMBER,
                                   p_report_id IN NUMBER,
                                   p_decision  IN VARCHAR2,
                                   p_comment   IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    title('Review scouting report ' || p_report_id);
    pkg_scouting.review_report(p_user_id, p_report_id, p_decision, p_comment);
    out('The scout has been notified automatically.');
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END review_scouting_report;

  -- -------------------------------------------------------------------
  -- Coach
  -- -------------------------------------------------------------------
  PROCEDURE record_team_evaluation(p_user_id        IN NUMBER,
                                   p_team_id        IN NUMBER,
                                   p_season         IN VARCHAR2,
                                   p_strengths      IN VARCHAR2,
                                   p_weaknesses     IN VARCHAR2,
                                   p_tactical_notes IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    title('Record team evaluation');
    pkg_coach.record_team_evaluation(p_user_id, p_team_id, season_id_of(p_season),
                                     p_strengths, p_weaknesses, p_tactical_notes);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END record_team_evaluation;

  -- -------------------------------------------------------------------
  -- Administrator
  -- -------------------------------------------------------------------
  PROCEDURE show_users(p_user_id IN NUMBER) IS
    CURSOR c_users IS
      SELECT u.user_id, u.username, u.full_name, r.role_code, u.status,
             (SELECT LISTAGG(ct.team_id, ',') WITHIN GROUP (ORDER BY ct.team_id)
              FROM coach_teams ct WHERE ct.user_id = u.user_id) AS teams
      FROM   app_users u JOIN roles r ON r.role_id = u.role_id
      ORDER  BY u.user_id;
  BEGIN
    pkg_security.check_access(p_user_id, 'MANAGE_USERS');
    title('CourtEdge users');
    out(RPAD('ID', 5) || RPAD('USERNAME', 18) || RPAD('NAME', 22) || RPAD('ROLE', 10) ||
        RPAD('STATUS', 11) || 'COACHES TEAMS');
    FOR u IN c_users LOOP
      out(RPAD(u.user_id, 5) || RPAD(u.username, 18) || RPAD(SUBSTR(u.full_name, 1, 21), 22) ||
          RPAD(u.role_code, 10) || RPAD(u.status, 11) || NVL(u.teams, '-'));
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_users;

  PROCEDURE create_user(p_user_id IN NUMBER, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_role_code IN VARCHAR2, p_email IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    title('Create user');
    pkg_admin.create_user(p_user_id, p_username, p_full_name, p_role_code, p_email);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END create_user;

  PROCEDURE set_user_status(p_user_id IN NUMBER, p_target_user_id IN NUMBER, p_status IN VARCHAR2) IS
  BEGIN
    title('Change user status');
    pkg_admin.set_user_status(p_user_id, p_target_user_id, p_status);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END set_user_status;

  PROCEDURE assign_coach_team(p_user_id IN NUMBER, p_coach_id IN NUMBER, p_team_id IN NUMBER) IS
  BEGIN
    title('Assign coach to team');
    pkg_admin.assign_coach_team(p_user_id, p_coach_id, p_team_id);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END assign_coach_team;

  PROCEDURE run_data_load(p_user_id IN NUMBER, p_reset IN VARCHAR2 DEFAULT 'N') IS
  BEGIN
    title('Data load');
    pkg_etl.run_load(p_user_id, UPPER(p_reset) = 'Y');
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END run_data_load;

  PROCEDURE show_load_report(p_user_id IN NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'RUN_LOAD');
    title('Latest data load');
    pkg_etl.print_report;
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_load_report;

  PROCEDURE show_audit_history(p_user_id IN NUMBER, p_table IN VARCHAR2 DEFAULT NULL,
                               p_rows IN NUMBER DEFAULT 15) IS
  BEGIN
    pkg_audit.show_history(p_user_id, p_table, p_rows);
  EXCEPTION
    WHEN OTHERS THEN fail(SQLERRM);
  END show_audit_history;

END pkg_ui;
/
