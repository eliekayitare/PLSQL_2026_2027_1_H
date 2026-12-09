-- =====================================================================
-- CourtEdge - 05_triggers.sql
-- Run as COURTEDGE (F5), after all packages are compiled.
--
-- 4 automatic actions:
--   T1 TRG_PMS_DERIVED       fills calculated values in each statistics row
--   T2 TRG_PMS_ALERT         creates a performance alert for a big drop
--   T3 TRG_PMS_SEASON_TOTALS keeps the season totals up to date
--   T4 TRG_REPORT_WORKFLOW   sets a new report to PENDING_REVIEW and notifies people
-- plus history (audit) triggers on the important tables.
-- During the historical load (pkg_etl.g_bulk_loading = TRUE) T2, T3 and
-- the audit triggers do nothing; the load rebuilds the totals itself.
-- =====================================================================
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- ---------------------------------------------------------------------
-- T1: calculated values (BEFORE, so it can change the row being saved)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_pms_derived
BEFORE INSERT OR UPDATE ON player_match_stats
FOR EACH ROW
BEGIN
  :NEW.attack_eff := pkg_stats.attack_efficiency(:NEW.att_pt, :NEW.att_err, :NEW.att_blo, :NEW.att_tot);
  :NEW.serve_err_rate := CASE WHEN :NEW.serv_tot > 0
                              THEN ROUND(:NEW.serv_err / :NEW.serv_tot, 3) END;
  :NEW.att_pct := CASE WHEN :NEW.att_tot > 0
                       THEN ROUND(:NEW.att_pt / :NEW.att_tot * 100, 2) ELSE 0 END;
  IF INSERTING AND :NEW.entered_by IS NULL THEN
    :NEW.entered_by := pkg_security.current_user_id;
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- T2: performance alert (runs BEFORE T3, so it compares with the
--     season average that does not yet include this match)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_pms_alert
AFTER INSERT ON player_match_stats
FOR EACH ROW
BEGIN
  IF NOT pkg_etl.g_bulk_loading THEN
    pkg_automation.check_performance(:NEW.stat_id, :NEW.player_season_id, :NEW.team_id,
                                     :NEW.attack_eff, :NEW.att_tot);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- T3: season totals. For an insert the change is the new values; for an
--     update it is new minus old; for a delete it is minus the old values.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_pms_season_totals
AFTER INSERT OR UPDATE OR DELETE ON player_match_stats
FOR EACH ROW
FOLLOWS trg_pms_alert
BEGIN
  IF pkg_etl.g_bulk_loading THEN
    RETURN;
  END IF;

  IF UPDATING AND :OLD.player_season_id <> :NEW.player_season_id THEN
    -- moved to another player-season: remove from the old one first
    pkg_automation.update_season_totals(:OLD.player_season_id, -1, -:OLD.pt_tot, -:OLD.att_tot,
      -:OLD.att_pt, -:OLD.att_err, -:OLD.att_blo, -:OLD.serv_tot, -:OLD.serv_err, -:OLD.serv_pt, -:OLD.blo_pt);
    pkg_automation.update_season_totals(:NEW.player_season_id, 1, :NEW.pt_tot, :NEW.att_tot,
      :NEW.att_pt, :NEW.att_err, :NEW.att_blo, :NEW.serv_tot, :NEW.serv_err, :NEW.serv_pt, :NEW.blo_pt);
  ELSIF UPDATING THEN
    pkg_automation.update_season_totals(:NEW.player_season_id, 0,
      :NEW.pt_tot - :OLD.pt_tot,     :NEW.att_tot - :OLD.att_tot,  :NEW.att_pt - :OLD.att_pt,
      :NEW.att_err - :OLD.att_err,   :NEW.att_blo - :OLD.att_blo,  :NEW.serv_tot - :OLD.serv_tot,
      :NEW.serv_err - :OLD.serv_err, :NEW.serv_pt - :OLD.serv_pt,  :NEW.blo_pt - :OLD.blo_pt);
  ELSIF INSERTING THEN
    pkg_automation.update_season_totals(:NEW.player_season_id, 1, :NEW.pt_tot, :NEW.att_tot,
      :NEW.att_pt, :NEW.att_err, :NEW.att_blo, :NEW.serv_tot, :NEW.serv_err, :NEW.serv_pt, :NEW.blo_pt);
  ELSE
    pkg_automation.update_season_totals(:OLD.player_season_id, -1, -:OLD.pt_tot, -:OLD.att_tot,
      -:OLD.att_pt, -:OLD.att_err, -:OLD.att_blo, -:OLD.serv_tot, -:OLD.serv_err, -:OLD.serv_pt, -:OLD.blo_pt);
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- T4: scouting report workflow (a compound trigger: one part runs
--     BEFORE the row is saved, the other AFTER)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_report_workflow
FOR INSERT OR UPDATE OF status ON scouting_reports
COMPOUND TRIGGER

  BEFORE EACH ROW IS
  BEGIN
    IF INSERTING THEN
      -- every new report starts as PENDING_REVIEW, whatever the caller sent
      :NEW.status         := 'PENDING_REVIEW';
      :NEW.submitted_at   := SYSTIMESTAMP;
      :NEW.reviewed_by    := NULL;
      :NEW.reviewed_at    := NULL;
      :NEW.review_comment := NULL;
    END IF;
  END BEFORE EACH ROW;

  AFTER EACH ROW IS
  BEGIN
    IF INSERTING THEN
      pkg_automation.notify_report_submitted(:NEW.report_id, :NEW.player_id);
    ELSIF :OLD.status <> :NEW.status THEN
      pkg_automation.notify_report_reviewed(:NEW.report_id, :NEW.scout_id, :NEW.status);
    END IF;
  END AFTER EACH ROW;

END trg_report_workflow;
/

-- ---------------------------------------------------------------------
-- History (audit) triggers
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_pms
AFTER INSERT OR UPDATE OR DELETE ON player_match_stats
FOR EACH ROW
BEGIN
  IF pkg_etl.g_bulk_loading THEN
    RETURN;                                   -- the load has its own report
  END IF;
  pkg_audit.log_action(
    p_action    => CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    p_table     => 'PLAYER_MATCH_STATS',
    p_record_id => NVL(:NEW.stat_id, :OLD.stat_id),
    p_old_value => CASE WHEN NOT INSERTING THEN
                     'match ' || :OLD.match_id || ', points ' || :OLD.pt_tot ||
                     ', attacks ' || :OLD.att_tot || ', eff ' || :OLD.attack_eff END,
    p_new_value => CASE WHEN NOT DELETING THEN
                     'match ' || :NEW.match_id || ', points ' || :NEW.pt_tot ||
                     ', attacks ' || :NEW.att_tot || ', eff ' || :NEW.attack_eff END);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_reports
AFTER INSERT OR UPDATE OR DELETE ON scouting_reports
FOR EACH ROW
BEGIN
  pkg_audit.log_action(
    p_action    => CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    p_table     => 'SCOUTING_REPORTS',
    p_record_id => NVL(:NEW.report_id, :OLD.report_id),
    p_old_value => CASE WHEN NOT INSERTING THEN :OLD.status || ', rating ' || :OLD.rating END,
    p_new_value => CASE WHEN NOT DELETING THEN
                     :NEW.status || ', rating ' || :NEW.rating || ', ' || :NEW.recommendation END);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
BEGIN
  pkg_audit.log_action(
    p_action    => CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    p_table     => 'APP_USERS',
    p_record_id => NVL(:NEW.user_id, :OLD.user_id),
    p_old_value => CASE WHEN NOT INSERTING THEN
                     :OLD.username || ', role ' || :OLD.role_id || ', ' || :OLD.status END,
    p_new_value => CASE WHEN NOT DELETING THEN
                     :NEW.username || ', role ' || :NEW.role_id || ', ' || :NEW.status END);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_evaluations
AFTER INSERT OR UPDATE OR DELETE ON team_evaluations
FOR EACH ROW
BEGIN
  pkg_audit.log_action(
    p_action    => CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
    p_table     => 'TEAM_EVALUATIONS',
    p_record_id => NVL(:NEW.evaluation_id, :OLD.evaluation_id),
    p_new_value => CASE WHEN NOT DELETING THEN
                     'team ' || :NEW.team_id || ': ' || SUBSTR(:NEW.weaknesses, 1, 200) END);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_coach_teams
AFTER INSERT OR DELETE ON coach_teams
FOR EACH ROW
BEGIN
  pkg_audit.log_action(
    p_action    => CASE WHEN INSERTING THEN 'INSERT' ELSE 'DELETE' END,
    p_table     => 'COACH_TEAMS',
    p_record_id => NVL(:NEW.coach_team_id, :OLD.coach_team_id),
    p_new_value => CASE WHEN INSERTING THEN
                     'coach ' || :NEW.user_id || ' -> team ' || :NEW.team_id END);
END;
/

-- ---------------------------------------------------------------------
-- One-time sync: rows recorded before the triggers existed
-- (e.g. by the earlier tests) get their calculated values and totals
-- ---------------------------------------------------------------------
BEGIN
  pkg_etl.g_bulk_loading := TRUE;            -- no alerts or audit rows for this sync
  UPDATE player_match_stats SET att_tot = att_tot WHERE attack_eff IS NULL AND att_tot > 0;
  DELETE FROM player_season_summary;
  INSERT INTO player_season_summary
    (player_season_id, matches_played, total_points, total_attacks, total_kills,
     total_att_err, total_att_blo, total_serves, total_serve_err, total_aces,
     total_blocks, avg_attack_eff, last_updated)
  SELECT player_season_id, COUNT(*), SUM(pt_tot), SUM(att_tot), SUM(att_pt),
         SUM(att_err), SUM(att_blo), SUM(serv_tot), SUM(serv_err), SUM(serv_pt), SUM(blo_pt),
         ROUND((SUM(att_pt) - SUM(att_err) - SUM(att_blo)) / NULLIF(SUM(att_tot), 0), 3),
         SYSTIMESTAMP
  FROM   player_match_stats GROUP BY player_season_id;
  pkg_etl.g_bulk_loading := FALSE;
  COMMIT;
EXCEPTION
  WHEN OTHERS THEN
    pkg_etl.g_bulk_loading := FALSE;
    RAISE;
END;
/

-- Check: every trigger, its event and table
SELECT trigger_name, trigger_type, triggering_event, table_name, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;
