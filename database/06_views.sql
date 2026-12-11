-- =====================================================================
-- CourtEdge - 06_views.sql
-- Run as COURTEDGE (F5), after the data is loaded.
--
-- v_player_season_stats  base view used by the others
-- v_q1 ... v_q7          one view per analytical question in the proposal
-- v_ai_*                 read-only views for the AI assistant (AI_READER
--                        can read these and nothing else)
-- =====================================================================
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- ---------------------------------------------------------------------
-- Base: one row per player per team per season
-- attack_eff = (kills - errors - blocked) / attacks
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_player_season_stats AS
SELECT ps.player_season_id,
       p.player_id,
       p.first_name || ' ' || p.last_name                         AS player_name,
       DECODE(c.gender_code, 'M', 'Men', 'W', 'Women')            AS competition,
       se.season_label                                            AS season,
       se.start_year,
       ts.team_id,
       ts.team_name,
       NVL(pos.position_name, 'Unknown')                          AS position,
       s.matches_played,
       s.total_points,
       ROUND(s.total_points / NULLIF(s.matches_played, 0), 2)     AS points_per_match,
       s.total_attacks,
       s.total_kills,
       s.avg_attack_eff                                           AS attack_eff,
       ROUND(s.total_kills / NULLIF(s.total_attacks, 0) * 100, 1) AS kill_pct,
       s.total_serves,
       s.total_aces,
       ROUND(s.total_serve_err / NULLIF(s.total_serves, 0) * 100, 1) AS serve_error_pct,
       s.total_blocks,
       r.receptions,
       r.positive_reception_pct
FROM   player_season_summary s
JOIN   player_seasons ps ON ps.player_season_id = s.player_season_id
JOIN   players p         ON p.player_id         = ps.player_id
JOIN   team_seasons ts   ON ts.team_season_id   = ps.team_season_id
JOIN   seasons se        ON se.season_id        = ts.season_id
JOIN   competitions c    ON c.competition_id    = ts.competition_id
LEFT JOIN positions pos  ON pos.position_id     = ps.position_id
LEFT JOIN (SELECT player_season_id,
                  SUM(rec_tot) AS receptions,
                  -- weighted by number of receptions, not a plain average of percentages
                  ROUND(SUM(rec_pos_pct * rec_tot) / NULLIF(SUM(rec_tot), 0), 1) AS positive_reception_pct
           FROM   player_match_stats
           GROUP  BY player_season_id) r ON r.player_season_id = s.player_season_id;

-- ---------------------------------------------------------------------
-- Q1: Which players have the strongest attacking efficiency?
--     Minimum 100 attacks in the season (pkg_rules.c_min_season_attacks)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q1_top_attackers AS
SELECT season, competition, player_name, team_name, position,
       matches_played, total_attacks, total_kills, kill_pct, attack_eff,
       RANK() OVER (PARTITION BY season, competition ORDER BY attack_eff DESC) AS rank_in_season
FROM   v_player_season_stats
WHERE  total_attacks >= 100;

-- ---------------------------------------------------------------------
-- Q2: Which teams have the best serving and reception efficiency?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q2_team_serve_reception AS
SELECT se.season_label                                             AS season,
       DECODE(c.gender_code, 'M', 'Men', 'W', 'Women')             AS competition,
       ts.team_id,
       ts.team_name,
       COUNT(DISTINCT s.match_id)                                  AS matches,
       SUM(s.serv_tot)                                             AS serves,
       SUM(s.serv_pt)                                              AS aces,
       ROUND(SUM(s.serv_pt)  / NULLIF(SUM(s.serv_tot), 0) * 100, 1) AS ace_pct,
       ROUND(SUM(s.serv_err) / NULLIF(SUM(s.serv_tot), 0) * 100, 1) AS serve_error_pct,
       SUM(s.rec_tot)                                              AS receptions,
       ROUND(SUM(s.rec_pos_pct * s.rec_tot) / NULLIF(SUM(s.rec_tot), 0), 1)  AS positive_reception_pct,
       ROUND(SUM(s.rec_err) / NULLIF(SUM(s.rec_tot), 0) * 100, 1)  AS reception_error_pct
FROM   player_match_stats s
JOIN   matches m       ON m.match_id  = s.match_id
JOIN   team_seasons ts ON ts.team_id  = s.team_id AND ts.season_id = m.season_id
JOIN   seasons se      ON se.season_id = m.season_id
JOIN   competitions c  ON c.competition_id = ts.competition_id
GROUP  BY se.season_label, c.gender_code, ts.team_id, ts.team_name;

-- ---------------------------------------------------------------------
-- Q3: Which players are the most consistent?
--     Spread (standard deviation) of attack efficiency across matches;
--     only matches with 5+ attacks, players with 10+ such matches.
--     Lower spread = more consistent.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q3_player_consistency AS
SELECT v.season, v.competition, v.player_name, v.team_name, v.position,
       x.matches_counted,
       ROUND(x.avg_eff, 3)    AS avg_match_eff,
       ROUND(x.stddev_eff, 3) AS stddev_match_eff,
       RANK() OVER (PARTITION BY v.season, v.competition ORDER BY x.stddev_eff) AS consistency_rank
FROM  (SELECT player_season_id,
              COUNT(*)              AS matches_counted,
              AVG(attack_eff)       AS avg_eff,
              STDDEV(attack_eff)    AS stddev_eff
       FROM   player_match_stats
       WHERE  att_tot >= 5
       GROUP  BY player_season_id
       HAVING COUNT(*) >= 10) x
JOIN   v_player_season_stats v ON v.player_season_id = x.player_season_id;

-- ---------------------------------------------------------------------
-- Q4: How do indicators differ by position and between men and women?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q4_position_gender AS
SELECT competition, position,
       COUNT(*)                                                     AS player_seasons,
       SUM(matches_played)                                          AS matches,
       ROUND(SUM(total_points) / NULLIF(SUM(matches_played), 0), 2) AS points_per_match,
       ROUND(SUM(total_kills)  / NULLIF(SUM(total_attacks), 0) * 100, 1) AS kill_pct,
       ROUND(SUM(total_aces)   / NULLIF(SUM(matches_played), 0), 2) AS aces_per_match,
       ROUND(SUM(total_blocks) / NULLIF(SUM(matches_played), 0), 2) AS blocks_per_match,
       ROUND(SUM(positive_reception_pct * receptions) / NULLIF(SUM(receptions), 0), 1) AS positive_reception_pct
FROM   v_player_season_stats
GROUP  BY competition, position;

-- ---------------------------------------------------------------------
-- Q5: Which players improved or declined across consecutive seasons?
--     Same person, 100+ attacks in both seasons
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q5_season_change AS
SELECT player_name, competition, position,
       prev_season, season, prev_team, team_name,
       prev_eff, attack_eff,
       ROUND(attack_eff - prev_eff, 3) AS change_in_eff
FROM  (SELECT player_id, player_name, competition, position, season, team_name, attack_eff,
              start_year,
              LAG(season)     OVER (PARTITION BY player_id ORDER BY start_year) AS prev_season,
              LAG(team_name)  OVER (PARTITION BY player_id ORDER BY start_year) AS prev_team,
              LAG(attack_eff) OVER (PARTITION BY player_id ORDER BY start_year) AS prev_eff,
              LAG(start_year) OVER (PARTITION BY player_id ORDER BY start_year) AS prev_year
       FROM   v_player_season_stats
       WHERE  total_attacks >= 100)
WHERE  prev_year = start_year - 1;          -- consecutive seasons only

-- ---------------------------------------------------------------------
-- Q6: How do team serve, reception and attack figures relate to winning sets?
--     One row per team per match
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q6_team_match_metrics AS
SELECT x.match_id,
       se.season_label                                            AS season,
       DECODE(c.gender_code, 'M', 'Men', 'W', 'Women')            AS competition,
       ts.team_name,
       x.team_id,
       CASE WHEN x.team_id = m.home_team_id THEN m.home_sets_won ELSE m.away_sets_won END AS sets_won,
       CASE WHEN x.team_id = m.home_team_id THEN m.away_sets_won ELSE m.home_sets_won END AS sets_lost,
       CASE WHEN (x.team_id = m.home_team_id AND m.home_sets_won = 3)
              OR (x.team_id = m.away_team_id AND m.away_sets_won = 3) THEN 1 ELSE 0 END    AS won,
       x.aces, x.serve_errors, x.serves,
       ROUND(x.aces / NULLIF(x.serves, 0) * 100, 1)               AS ace_pct,
       ROUND(x.serve_errors / NULLIF(x.serves, 0) * 100, 1)       AS serve_error_pct,
       x.positive_reception_pct,
       x.attack_eff,
       x.blocks
FROM  (SELECT match_id, team_id,
              SUM(serv_pt)  AS aces,
              SUM(serv_err) AS serve_errors,
              SUM(serv_tot) AS serves,
              ROUND(SUM(rec_pos_pct * rec_tot) / NULLIF(SUM(rec_tot), 0), 1)                  AS positive_reception_pct,
              ROUND((SUM(att_pt) - SUM(att_err) - SUM(att_blo)) / NULLIF(SUM(att_tot), 0), 3) AS attack_eff,
              SUM(blo_pt)   AS blocks
       FROM   player_match_stats
       GROUP  BY match_id, team_id) x
JOIN   matches m       ON m.match_id  = x.match_id
JOIN   team_seasons ts ON ts.team_id  = x.team_id AND ts.season_id = m.season_id
JOIN   seasons se      ON se.season_id = m.season_id
JOIN   competitions c  ON c.competition_id = m.competition_id;

-- Q6 summary: correlation of each figure with sets won (Oracle CORR, -1 to +1)
CREATE OR REPLACE VIEW v_q6_correlations AS
SELECT competition,
       COUNT(*)                                          AS team_matches,
       ROUND(CORR(attack_eff, sets_won), 3)              AS attack_eff_vs_sets,
       ROUND(CORR(positive_reception_pct, sets_won), 3)  AS reception_vs_sets,
       ROUND(CORR(ace_pct, sets_won), 3)                 AS ace_pct_vs_sets,
       ROUND(CORR(serve_error_pct, sets_won), 3)         AS serve_error_vs_sets,
       ROUND(CORR(blocks, sets_won), 3)                  AS blocks_vs_sets
FROM   v_q6_team_match_metrics
GROUP  BY competition;

-- ---------------------------------------------------------------------
-- Q7: What is a player's projected attack efficiency for the next match?
--     (filled once the prediction notebook has saved its results)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q7_player_forecast AS
SELECT p.player_id,
       p.first_name || ' ' || p.last_name AS player_name,
       pr.method,
       pr.predicted_attack_eff,
       pr.last_training_date,
       CASE WHEN pr.target_match_id IS NULL THEN 'Next match'
            ELSE 'Match ' || pr.target_match_id END AS forecast_for,
       pr.created_at
FROM   predictions pr
JOIN   players p ON p.player_id = pr.player_id;

-- =====================================================================
-- Views for the AI assistant (plain column names the model can understand)
-- =====================================================================
CREATE OR REPLACE VIEW v_ai_player_season AS
SELECT player_name, competition, season, team_name, position,
       matches_played, total_points, points_per_match, total_attacks, total_kills,
       kill_pct, attack_eff, total_aces, serve_error_pct, total_blocks,
       receptions, positive_reception_pct
FROM   v_player_season_stats;

CREATE OR REPLACE VIEW v_ai_team_season AS
SELECT season, competition, team_name,
       COUNT(*)                                   AS matches,
       SUM(won)                                   AS wins,
       COUNT(*) - SUM(won)                        AS losses,
       SUM(sets_won)                              AS sets_won,
       SUM(sets_lost)                             AS sets_lost,
       ROUND(SUM(won) / COUNT(*) * 100, 1)        AS win_pct,
       ROUND(AVG(attack_eff), 3)                  AS avg_attack_eff,
       ROUND(AVG(positive_reception_pct), 1)      AS avg_positive_reception_pct,
       ROUND(AVG(ace_pct), 1)                     AS avg_ace_pct,
       ROUND(AVG(serve_error_pct), 1)             AS avg_serve_error_pct
FROM   v_q6_team_match_metrics
GROUP  BY season, competition, team_name;

CREATE OR REPLACE VIEW v_ai_matches AS
SELECT se.season_label                                  AS season,
       DECODE(c.gender_code, 'M', 'Men', 'W', 'Women')  AS competition,
       m.stage,
       m.match_date,
       th.team_name                                     AS home_team,
       ta.team_name                                     AS away_team,
       m.home_sets_won || '-' || m.away_sets_won        AS result,
       CASE WHEN m.home_sets_won = 3 THEN th.team_name ELSE ta.team_name END AS winner,
       m.spectators
FROM   matches m
JOIN   seasons se       ON se.season_id = m.season_id
JOIN   competitions c   ON c.competition_id = m.competition_id
JOIN   team_seasons th  ON th.team_id = m.home_team_id AND th.season_id = m.season_id
JOIN   team_seasons ta  ON ta.team_id = m.away_team_id AND ta.season_id = m.season_id;

CREATE OR REPLACE VIEW v_ai_alerts AS
SELECT a.created_at, p.first_name || ' ' || p.last_name AS player_name,
       a.alert_type, a.actual_value, a.expected_value, a.message
FROM   performance_alerts a
JOIN   players p ON p.player_id = a.player_id;

CREATE OR REPLACE VIEW v_ai_predictions AS
SELECT player_name, method, predicted_attack_eff, forecast_for, last_training_date
FROM   v_q7_player_forecast;

-- AI_READER may read the v_ai_* views and nothing else
GRANT SELECT ON v_ai_player_season TO ai_reader;
GRANT SELECT ON v_ai_team_season   TO ai_reader;
GRANT SELECT ON v_ai_matches       TO ai_reader;
GRANT SELECT ON v_ai_alerts        TO ai_reader;
GRANT SELECT ON v_ai_predictions   TO ai_reader;

-- ---------------------------------------------------------------------
-- Checks: every view and its row count
-- ---------------------------------------------------------------------
SELECT 'V_Q1_TOP_ATTACKERS' AS view_name, COUNT(*) AS row_count FROM v_q1_top_attackers
UNION ALL SELECT 'V_Q2_TEAM_SERVE_RECEPTION', COUNT(*) FROM v_q2_team_serve_reception
UNION ALL SELECT 'V_Q3_PLAYER_CONSISTENCY',   COUNT(*) FROM v_q3_player_consistency
UNION ALL SELECT 'V_Q4_POSITION_GENDER',      COUNT(*) FROM v_q4_position_gender
UNION ALL SELECT 'V_Q5_SEASON_CHANGE',        COUNT(*) FROM v_q5_season_change
UNION ALL SELECT 'V_Q6_TEAM_MATCH_METRICS',   COUNT(*) FROM v_q6_team_match_metrics
UNION ALL SELECT 'V_Q7_PLAYER_FORECAST',      COUNT(*) FROM v_q7_player_forecast
UNION ALL SELECT 'V_AI_PLAYER_SEASON',        COUNT(*) FROM v_ai_player_season
UNION ALL SELECT 'V_AI_TEAM_SEASON',          COUNT(*) FROM v_ai_team_season
UNION ALL SELECT 'V_AI_MATCHES',              COUNT(*) FROM v_ai_matches;

-- Q1 preview: top 5 attackers of the latest season
SELECT * FROM v_q1_top_attackers
WHERE  season = '2018/19' AND rank_in_season <= 5
ORDER  BY competition, rank_in_season;

-- Q6 preview: which figure goes together most with winning sets?
SELECT * FROM v_q6_correlations;
