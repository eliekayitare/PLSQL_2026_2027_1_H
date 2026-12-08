
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- =====================================================================
-- 1. PRIMARY KEYS (one per table)
-- =====================================================================
ALTER TABLE roles                 ADD CONSTRAINT pk_roles                 PRIMARY KEY (role_id);
ALTER TABLE role_permissions      ADD CONSTRAINT pk_role_permissions      PRIMARY KEY (perm_id);
ALTER TABLE app_users             ADD CONSTRAINT pk_app_users             PRIMARY KEY (user_id);
ALTER TABLE competitions          ADD CONSTRAINT pk_competitions          PRIMARY KEY (competition_id);
ALTER TABLE seasons               ADD CONSTRAINT pk_seasons               PRIMARY KEY (season_id);
ALTER TABLE teams                 ADD CONSTRAINT pk_teams                 PRIMARY KEY (team_id);
ALTER TABLE team_seasons          ADD CONSTRAINT pk_team_seasons          PRIMARY KEY (team_season_id);
ALTER TABLE coach_teams           ADD CONSTRAINT pk_coach_teams           PRIMARY KEY (coach_team_id);
ALTER TABLE positions             ADD CONSTRAINT pk_positions             PRIMARY KEY (position_id);
ALTER TABLE players               ADD CONSTRAINT pk_players               PRIMARY KEY (player_id);
ALTER TABLE player_seasons        ADD CONSTRAINT pk_player_seasons        PRIMARY KEY (player_season_id);
ALTER TABLE matches               ADD CONSTRAINT pk_matches               PRIMARY KEY (match_id);
ALTER TABLE match_sets            ADD CONSTRAINT pk_match_sets            PRIMARY KEY (set_id);
ALTER TABLE player_match_stats    ADD CONSTRAINT pk_player_match_stats    PRIMARY KEY (stat_id);
ALTER TABLE player_season_summary ADD CONSTRAINT pk_player_season_summary PRIMARY KEY (player_season_id);
ALTER TABLE scouting_reports      ADD CONSTRAINT pk_scouting_reports      PRIMARY KEY (report_id);
ALTER TABLE team_evaluations      ADD CONSTRAINT pk_team_evaluations      PRIMARY KEY (evaluation_id);
ALTER TABLE performance_alerts    ADD CONSTRAINT pk_performance_alerts    PRIMARY KEY (alert_id);
ALTER TABLE notifications         ADD CONSTRAINT pk_notifications         PRIMARY KEY (notification_id);
ALTER TABLE predictions           ADD CONSTRAINT pk_predictions           PRIMARY KEY (prediction_id);
ALTER TABLE prediction_eval       ADD CONSTRAINT pk_prediction_eval       PRIMARY KEY (eval_id);
ALTER TABLE load_runs             ADD CONSTRAINT pk_load_runs             PRIMARY KEY (load_run_id);
ALTER TABLE load_rejects          ADD CONSTRAINT pk_load_rejects          PRIMARY KEY (reject_id);
ALTER TABLE audit_log             ADD CONSTRAINT pk_audit_log             PRIMARY KEY (audit_id);

-- =====================================================================
-- 2. UNIQUE constraints (natural keys and "no duplicates" rules)
-- =====================================================================
ALTER TABLE roles            ADD CONSTRAINT uq_roles_code          UNIQUE (role_code);
ALTER TABLE role_permissions ADD CONSTRAINT uq_role_perm_action    UNIQUE (role_id, action_code);
ALTER TABLE app_users        ADD CONSTRAINT uq_app_users_username  UNIQUE (username);
ALTER TABLE competitions     ADD CONSTRAINT uq_competitions_gender UNIQUE (gender_code);
ALTER TABLE seasons          ADD CONSTRAINT uq_seasons_source      UNIQUE (source_season);
ALTER TABLE teams            ADD CONSTRAINT uq_teams_source        UNIQUE (source_team_id);
ALTER TABLE team_seasons     ADD CONSTRAINT uq_team_seasons_team   UNIQUE (team_id, season_id);
ALTER TABLE coach_teams      ADD CONSTRAINT uq_coach_teams_pair    UNIQUE (user_id, team_id);
ALTER TABLE positions        ADD CONSTRAINT uq_positions_name      UNIQUE (position_name);
ALTER TABLE players          ADD CONSTRAINT uq_players_identity    UNIQUE (first_name, last_name, birth_date);
ALTER TABLE player_seasons   ADD CONSTRAINT uq_player_seasons_src  UNIQUE (team_season_id, source_player_id);
ALTER TABLE player_seasons   ADD CONSTRAINT uq_player_seasons_once UNIQUE (player_id, team_season_id);
ALTER TABLE matches          ADD CONSTRAINT uq_matches_source      UNIQUE (season_id, source_match_id);
ALTER TABLE match_sets       ADD CONSTRAINT uq_match_sets_set      UNIQUE (match_id, team_id, set_no);
-- Business rule R1: one statistics row per player per match
ALTER TABLE player_match_stats ADD CONSTRAINT uq_pms_match_player  UNIQUE (match_id, player_season_id);
ALTER TABLE prediction_eval  ADD CONSTRAINT uq_prediction_eval_run UNIQUE (method, test_period);

-- =====================================================================
-- 3. FOREIGN KEYS (the relationships in the ERD)
-- =====================================================================
-- Security
ALTER TABLE role_permissions ADD CONSTRAINT fk_role_perm_roles
  FOREIGN KEY (role_id) REFERENCES roles (role_id);
ALTER TABLE app_users ADD CONSTRAINT fk_app_users_roles
  FOREIGN KEY (role_id) REFERENCES roles (role_id);

-- Competition
ALTER TABLE team_seasons ADD CONSTRAINT fk_team_seasons_teams
  FOREIGN KEY (team_id) REFERENCES teams (team_id);
ALTER TABLE team_seasons ADD CONSTRAINT fk_team_seasons_seasons
  FOREIGN KEY (season_id) REFERENCES seasons (season_id);
ALTER TABLE team_seasons ADD CONSTRAINT fk_team_seasons_comp
  FOREIGN KEY (competition_id) REFERENCES competitions (competition_id);
ALTER TABLE coach_teams ADD CONSTRAINT fk_coach_teams_users
  FOREIGN KEY (user_id) REFERENCES app_users (user_id);
ALTER TABLE coach_teams ADD CONSTRAINT fk_coach_teams_teams
  FOREIGN KEY (team_id) REFERENCES teams (team_id);

-- Players
ALTER TABLE player_seasons ADD CONSTRAINT fk_player_seasons_players
  FOREIGN KEY (player_id) REFERENCES players (player_id);
ALTER TABLE player_seasons ADD CONSTRAINT fk_player_seasons_team_seas
  FOREIGN KEY (team_season_id) REFERENCES team_seasons (team_season_id);
ALTER TABLE player_seasons ADD CONSTRAINT fk_player_seasons_positions
  FOREIGN KEY (position_id) REFERENCES positions (position_id);

-- Matches
ALTER TABLE matches ADD CONSTRAINT fk_matches_seasons
  FOREIGN KEY (season_id) REFERENCES seasons (season_id);
ALTER TABLE matches ADD CONSTRAINT fk_matches_comp
  FOREIGN KEY (competition_id) REFERENCES competitions (competition_id);
ALTER TABLE matches ADD CONSTRAINT fk_matches_home_team
  FOREIGN KEY (home_team_id) REFERENCES teams (team_id);
ALTER TABLE matches ADD CONSTRAINT fk_matches_away_team
  FOREIGN KEY (away_team_id) REFERENCES teams (team_id);
ALTER TABLE match_sets ADD CONSTRAINT fk_match_sets_matches
  FOREIGN KEY (match_id) REFERENCES matches (match_id);
ALTER TABLE match_sets ADD CONSTRAINT fk_match_sets_teams
  FOREIGN KEY (team_id) REFERENCES teams (team_id);

-- Performance
ALTER TABLE player_match_stats ADD CONSTRAINT fk_pms_matches
  FOREIGN KEY (match_id) REFERENCES matches (match_id);
ALTER TABLE player_match_stats ADD CONSTRAINT fk_pms_player_seasons
  FOREIGN KEY (player_season_id) REFERENCES player_seasons (player_season_id);
ALTER TABLE player_match_stats ADD CONSTRAINT fk_pms_teams
  FOREIGN KEY (team_id) REFERENCES teams (team_id);
ALTER TABLE player_match_stats ADD CONSTRAINT fk_pms_entered_by
  FOREIGN KEY (entered_by) REFERENCES app_users (user_id);
ALTER TABLE player_season_summary ADD CONSTRAINT fk_pss_player_seasons
  FOREIGN KEY (player_season_id) REFERENCES player_seasons (player_season_id);

-- Workflow
ALTER TABLE scouting_reports ADD CONSTRAINT fk_scouting_players
  FOREIGN KEY (player_id) REFERENCES players (player_id);
ALTER TABLE scouting_reports ADD CONSTRAINT fk_scouting_scout
  FOREIGN KEY (scout_id) REFERENCES app_users (user_id);
ALTER TABLE scouting_reports ADD CONSTRAINT fk_scouting_reviewer
  FOREIGN KEY (reviewed_by) REFERENCES app_users (user_id);
ALTER TABLE team_evaluations ADD CONSTRAINT fk_team_eval_teams
  FOREIGN KEY (team_id) REFERENCES teams (team_id);
ALTER TABLE team_evaluations ADD CONSTRAINT fk_team_eval_coach
  FOREIGN KEY (coach_id) REFERENCES app_users (user_id);
ALTER TABLE team_evaluations ADD CONSTRAINT fk_team_eval_seasons
  FOREIGN KEY (season_id) REFERENCES seasons (season_id);
ALTER TABLE team_evaluations ADD CONSTRAINT fk_team_eval_matches
  FOREIGN KEY (match_id) REFERENCES matches (match_id);
ALTER TABLE performance_alerts ADD CONSTRAINT fk_alerts_players
  FOREIGN KEY (player_id) REFERENCES players (player_id);
ALTER TABLE performance_alerts ADD CONSTRAINT fk_alerts_stats
  FOREIGN KEY (stat_id) REFERENCES player_match_stats (stat_id);
ALTER TABLE notifications ADD CONSTRAINT fk_notifications_users
  FOREIGN KEY (user_id) REFERENCES app_users (user_id);

-- Prediction
ALTER TABLE predictions ADD CONSTRAINT fk_predictions_players
  FOREIGN KEY (player_id) REFERENCES players (player_id);
ALTER TABLE predictions ADD CONSTRAINT fk_predictions_matches
  FOREIGN KEY (target_match_id) REFERENCES matches (match_id);

-- Data management
ALTER TABLE load_runs ADD CONSTRAINT fk_load_runs_users
  FOREIGN KEY (run_by) REFERENCES app_users (user_id);
ALTER TABLE load_rejects ADD CONSTRAINT fk_load_rejects_runs
  FOREIGN KEY (load_run_id) REFERENCES load_runs (load_run_id);
-- audit_log has no foreign keys on purpose (history must outlive the records)

-- =====================================================================
-- 4. CHECK constraints (simple rules the database itself enforces)
-- =====================================================================
-- Security
ALTER TABLE roles ADD CONSTRAINT ck_roles_code
  CHECK (role_code IN ('ADMIN', 'COACH', 'SCOUT', 'MANAGER'));
ALTER TABLE app_users ADD CONSTRAINT ck_app_users_status
  CHECK (status IN ('ACTIVE', 'INACTIVE', 'SUSPENDED'));
ALTER TABLE app_users ADD CONSTRAINT ck_app_users_email
  CHECK (email IS NULL OR email LIKE '%_@_%._%');

-- Competition
ALTER TABLE competitions ADD CONSTRAINT ck_competitions_gender
  CHECK (gender_code IN ('M', 'W'));
ALTER TABLE seasons ADD CONSTRAINT ck_seasons_year
  CHECK (start_year BETWEEN 2000 AND 2100);
ALTER TABLE teams ADD CONSTRAINT ck_teams_spectators
  CHECK (max_spectators IS NULL OR max_spectators >= 0);

-- Players
ALTER TABLE players ADD CONSTRAINT ck_players_gender
  CHECK (gender IN ('M', 'F'));
ALTER TABLE players ADD CONSTRAINT ck_players_height
  CHECK (height_cm IS NULL OR height_cm BETWEEN 150 AND 230);
ALTER TABLE player_seasons ADD CONSTRAINT ck_player_seasons_shirt
  CHECK (shirt_number IS NULL OR shirt_number BETWEEN 0 AND 99);

-- Matches
ALTER TABLE matches ADD CONSTRAINT ck_matches_diff_teams
  CHECK (home_team_id <> away_team_id);
ALTER TABLE matches ADD CONSTRAINT ck_matches_sets
  CHECK (home_sets_won BETWEEN 0 AND 3 AND away_sets_won BETWEEN 0 AND 3
         AND (home_sets_won = 3 OR away_sets_won = 3)
         AND NOT (home_sets_won = 3 AND away_sets_won = 3));
ALTER TABLE matches ADD CONSTRAINT ck_matches_spectators
  CHECK (spectators IS NULL OR spectators >= 0);
ALTER TABLE matches ADD CONSTRAINT ck_matches_duration
  CHECK (duration_min IS NULL OR duration_min > 0);
ALTER TABLE match_sets ADD CONSTRAINT ck_match_sets_no
  CHECK (set_no BETWEEN 1 AND 5);
ALTER TABLE match_sets ADD CONSTRAINT ck_match_sets_points
  CHECK (points >= 0);
ALTER TABLE match_sets ADD CONSTRAINT ck_match_sets_duration
  CHECK (duration_min IS NULL OR duration_min > 0);

-- Performance (business rule R3 is also enforced here as a safety net)
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_counts_non_negative
  CHECK (pt_tot >= 0 AND pt_bp >= 0 AND serv_tot >= 0 AND serv_err >= 0 AND serv_pt >= 0
         AND rec_tot >= 0 AND rec_err >= 0 AND att_tot >= 0 AND att_err >= 0
         AND att_blo >= 0 AND att_pt >= 0 AND blo_pt >= 0);
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_serve_errors
  CHECK (serv_err + serv_pt <= serv_tot);
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_reception_errors
  CHECK (rec_err <= rec_tot);
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_attack_outcomes
  CHECK (att_err + att_blo + att_pt <= att_tot);
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_percentages
  CHECK (rec_pos_pct BETWEEN 0 AND 100 AND rec_perf_pct BETWEEN 0 AND 100
         AND att_pct BETWEEN 0 AND 100);
ALTER TABLE player_match_stats ADD CONSTRAINT ck_pms_vote
  CHECK (vote IS NULL OR vote BETWEEN 0 AND 10);

-- Workflow
ALTER TABLE scouting_reports ADD CONSTRAINT ck_scouting_rating
  CHECK (rating BETWEEN 1 AND 10);
ALTER TABLE scouting_reports ADD CONSTRAINT ck_scouting_recommendation
  CHECK (recommendation IN ('SIGN', 'MONITOR', 'NOT_SUITABLE'));
ALTER TABLE scouting_reports ADD CONSTRAINT ck_scouting_status
  CHECK (status IN ('PENDING_REVIEW', 'APPROVED', 'REJECTED'));
ALTER TABLE performance_alerts ADD CONSTRAINT ck_alerts_type
  CHECK (alert_type IN ('PERFORMANCE_DROP', 'BELOW_PREDICTION'));
ALTER TABLE performance_alerts ADD CONSTRAINT ck_alerts_resolved
  CHECK (is_resolved IN ('Y', 'N'));
ALTER TABLE notifications ADD CONSTRAINT ck_notifications_read
  CHECK (is_read IN ('Y', 'N'));

-- Prediction
ALTER TABLE predictions ADD CONSTRAINT ck_predictions_method
  CHECK (method IN ('MOVING_AVG_3', 'LINEAR_REGRESSION'));
ALTER TABLE prediction_eval ADD CONSTRAINT ck_prediction_eval_method
  CHECK (method IN ('MOVING_AVG_3', 'LINEAR_REGRESSION'));
ALTER TABLE prediction_eval ADD CONSTRAINT ck_prediction_eval_errors
  CHECK (mae >= 0 AND rmse >= 0 AND n_obs > 0);
ALTER TABLE prediction_eval ADD CONSTRAINT ck_prediction_eval_chosen
  CHECK (is_chosen IN ('Y', 'N'));

-- Data management
ALTER TABLE load_runs ADD CONSTRAINT ck_load_runs_status
  CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED'));
ALTER TABLE load_runs ADD CONSTRAINT ck_load_runs_counts
  CHECK (rows_read >= 0 AND rows_loaded >= 0 AND rows_rejected >= 0 AND rows_fixed >= 0);
ALTER TABLE load_rejects ADD CONSTRAINT ck_load_rejects_outcome
  CHECK (outcome IN ('REJECTED', 'FIXED'));

-- =====================================================================
-- 5. INDEXES on foreign keys that are not already the first column
--    of a primary key or unique constraint (speeds up joins and deletes)
-- =====================================================================
CREATE INDEX ix_app_users_role        ON app_users (role_id);
CREATE INDEX ix_team_seasons_season   ON team_seasons (season_id);
CREATE INDEX ix_coach_teams_team      ON coach_teams (team_id);
CREATE INDEX ix_player_seasons_pos    ON player_seasons (position_id);
CREATE INDEX ix_matches_date          ON matches (match_date);
CREATE INDEX ix_matches_home          ON matches (home_team_id);
CREATE INDEX ix_matches_away          ON matches (away_team_id);
CREATE INDEX ix_pms_player_season     ON player_match_stats (player_season_id);
CREATE INDEX ix_pms_team              ON player_match_stats (team_id);
CREATE INDEX ix_scouting_player       ON scouting_reports (player_id);
CREATE INDEX ix_scouting_scout        ON scouting_reports (scout_id);
CREATE INDEX ix_team_eval_team        ON team_evaluations (team_id);
CREATE INDEX ix_alerts_player         ON performance_alerts (player_id);
CREATE INDEX ix_notifications_user    ON notifications (user_id);
CREATE INDEX ix_predictions_player    ON predictions (player_id);
CREATE INDEX ix_load_rejects_run      ON load_rejects (load_run_id);
CREATE INDEX ix_audit_log_record      ON audit_log (table_name, record_id);

-- =====================================================================
-- 6. Proof query (demo step 4): constraints per table
-- =====================================================================
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) AS fk,
       COUNT(CASE WHEN constraint_type = 'U' THEN 1 END) AS uq,
       COUNT(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK%' THEN 1 END) AS chk
FROM   user_constraints
WHERE  table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;