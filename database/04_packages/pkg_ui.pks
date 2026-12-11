-- =====================================================================
-- CourtEdge - PKG_UI specification  (the interface, brief Option B)
-- Run as COURTEDGE (F5).
--
-- One procedure per user action. Run them in SQL Developer as
-- COURTEDGE_APP with DBMS_OUTPUT on, for example:
--   SET SERVEROUTPUT ON SIZE UNLIMITED
--   EXEC courtedge.pkg_ui.help(p_user_id => 4);
-- Every procedure calls the real business package (which checks the
-- user's role and the rules) and prints a clear result or a clear error.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_ui AS

  -- Everyone ---------------------------------------------------------
  PROCEDURE help(p_user_id IN NUMBER);                       -- what can this user do?
  PROCEDURE show_my_notifications(p_user_id IN NUMBER, p_mark_read IN VARCHAR2 DEFAULT 'Y');

  -- Analytics (VIEW_ANALYTICS: every role) ---------------------------
  PROCEDURE show_top_players(p_user_id     IN NUMBER,
                             p_season      IN VARCHAR2 DEFAULT '2018/19',
                             p_competition IN VARCHAR2 DEFAULT 'Men',
                             p_position    IN VARCHAR2 DEFAULT NULL,
                             p_top         IN NUMBER   DEFAULT 10);
  PROCEDURE show_player_profile(p_user_id IN NUMBER, p_player_name IN VARCHAR2);
  PROCEDURE compare_players(p_user_id IN NUMBER,
                            p_player1 IN VARCHAR2,
                            p_player2 IN VARCHAR2,
                            p_season  IN VARCHAR2 DEFAULT '2018/19');
  PROCEDURE show_team_report(p_user_id   IN NUMBER,
                             p_team_name IN VARCHAR2,
                             p_season    IN VARCHAR2 DEFAULT '2018/19');
  PROCEDURE show_alerts(p_user_id IN NUMBER, p_rows IN NUMBER DEFAULT 10);
  PROCEDURE show_predictions(p_user_id IN NUMBER, p_player_name IN VARCHAR2 DEFAULT NULL);

  -- Match statistics (RECORD_STATS: Admin, Coach, Manager) -----------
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
                               p_blo_pt           IN NUMBER DEFAULT 0);

  -- Scouting (Scout submits, Manager reviews) ------------------------
  PROCEDURE submit_scouting_report(p_user_id        IN NUMBER,
                                   p_player_name    IN VARCHAR2,
                                   p_rating         IN NUMBER,
                                   p_recommendation IN VARCHAR2,
                                   p_strengths      IN VARCHAR2 DEFAULT NULL,
                                   p_weaknesses     IN VARCHAR2 DEFAULT NULL);
  PROCEDURE show_pending_reports(p_user_id IN NUMBER);
  PROCEDURE review_scouting_report(p_user_id   IN NUMBER,
                                   p_report_id IN NUMBER,
                                   p_decision  IN VARCHAR2,
                                   p_comment   IN VARCHAR2 DEFAULT NULL);

  -- Coach -------------------------------------------------------------
  PROCEDURE record_team_evaluation(p_user_id        IN NUMBER,
                                   p_team_id        IN NUMBER,
                                   p_season         IN VARCHAR2,
                                   p_strengths      IN VARCHAR2,
                                   p_weaknesses     IN VARCHAR2,
                                   p_tactical_notes IN VARCHAR2 DEFAULT NULL);

  -- Administrator -----------------------------------------------------
  PROCEDURE show_users(p_user_id IN NUMBER);
  PROCEDURE create_user(p_user_id IN NUMBER, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_role_code IN VARCHAR2, p_email IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_user_status(p_user_id IN NUMBER, p_target_user_id IN NUMBER, p_status IN VARCHAR2);
  PROCEDURE assign_coach_team(p_user_id IN NUMBER, p_coach_id IN NUMBER, p_team_id IN NUMBER);
  PROCEDURE run_data_load(p_user_id IN NUMBER, p_reset IN VARCHAR2 DEFAULT 'N');
  PROCEDURE show_load_report(p_user_id IN NUMBER);
  PROCEDURE show_audit_history(p_user_id IN NUMBER, p_table IN VARCHAR2 DEFAULT NULL,
                               p_rows IN NUMBER DEFAULT 15);

END pkg_ui;
/
