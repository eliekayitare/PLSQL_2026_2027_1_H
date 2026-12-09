-- =====================================================================
-- CourtEdge - PKG_AUTOMATION specification
-- Run as COURTEDGE (F5).
-- The work the triggers do. Each trigger is only a few lines that call
-- one of these procedures, so the logic is easy to read and test.
-- None of them query PLAYER_MATCH_STATS, which avoids the
-- "mutating table" error (ORA-04091) in triggers on that table.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_automation AS

  -- T2: compares a new performance with the player's stored prediction
  -- (or season average) and creates an alert when it is far below
  -- (pkg_rules.c_alert_drop_pct). Also notifies the team's coaches.
  PROCEDURE check_performance(p_stat_id          IN NUMBER,
                              p_player_season_id IN NUMBER,
                              p_team_id          IN NUMBER,
                              p_attack_eff       IN NUMBER,
                              p_att_tot          IN NUMBER);

  -- T3: adds (or, for an update, adjusts) one match to the season totals.
  -- The p_d_* values are changes: new value minus old value.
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
                                 p_d_blocks   IN NUMBER);

  -- T4: tells every active Manager that a report waits for review
  PROCEDURE notify_report_submitted(p_report_id IN NUMBER, p_player_id IN NUMBER);

  -- T4: tells the Scout that their report was approved or rejected
  PROCEDURE notify_report_reviewed(p_report_id IN NUMBER, p_scout_id IN NUMBER,
                                   p_status    IN VARCHAR2);

END pkg_automation;
/
