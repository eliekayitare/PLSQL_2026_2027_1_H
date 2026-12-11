-- =====================================================================
-- CourtEdge - tests/t06_interface_demo.sql
-- Run as COURTEDGE_APP (F5). The interface (Option B) used by each role.
-- "ERROR:" lines are expected where a user is not allowed to do something.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Scout (eric) -------------------------------------------------------
EXEC courtedge.pkg_ui.help(p_user_id => 4);
EXEC courtedge.pkg_ui.show_top_players(p_user_id => 4, p_season => '2018/19', p_competition => 'Women', p_top => 5);
EXEC courtedge.pkg_ui.show_player_profile(p_user_id => 4, p_player_name => 'Kyle Russell');
EXEC courtedge.pkg_ui.compare_players(p_user_id => 4, p_player1 => 'Tim Broshog', p_player2 => 'Philipp Collin', p_season => '2018/19');
EXEC courtedge.pkg_ui.submit_scouting_report(p_user_id => 4, p_player_name => 'Tim Broshog', p_rating => 9, p_recommendation => 'SIGN', p_strengths => 'Most efficient attacker of 2018/19');
-- refused: a scout may not review
EXEC courtedge.pkg_ui.show_pending_reports(p_user_id => 4);

-- Manager (diane) ----------------------------------------------------
EXEC courtedge.pkg_ui.show_my_notifications(p_user_id => 6);
EXEC courtedge.pkg_ui.show_pending_reports(p_user_id => 6);
EXEC courtedge.pkg_ui.show_predictions(p_user_id => 6);

-- Coach (jean) -------------------------------------------------------
-- 'Berlin' alone also matches VCO Berlin (men and women), so give more of the name
EXEC courtedge.pkg_ui.show_team_report(p_user_id => 2, p_team_name => 'Berlin Recycling', p_season => '2018/19');
EXEC courtedge.pkg_ui.show_alerts(p_user_id => 2);

-- Inactive coach (alice): refused --------------------------------------
EXEC courtedge.pkg_ui.help(p_user_id => 3);
EXEC courtedge.pkg_ui.show_team_report(p_user_id => 3, p_team_name => 'Berlin');

-- Administrator (enock) ------------------------------------------------
EXEC courtedge.pkg_ui.show_users(p_user_id => 1);
EXEC courtedge.pkg_ui.show_load_report(p_user_id => 1);
EXEC courtedge.pkg_ui.show_audit_history(p_user_id => 1, p_rows => 8);
