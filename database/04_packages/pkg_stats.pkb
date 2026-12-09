-- =====================================================================
-- CourtEdge - PKG_STATS body
-- Run as COURTEDGE (F5), after pkg_stats.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_stats AS

  g_last_stat_id player_match_stats.stat_id%TYPE;

  FUNCTION attack_efficiency(p_kills    IN NUMBER,
                             p_errors   IN NUMBER,
                             p_blocked  IN NUMBER,
                             p_attempts IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF NVL(p_attempts, 0) = 0 THEN
      RETURN NULL;
    END IF;
    RETURN ROUND((NVL(p_kills, 0) - NVL(p_errors, 0) - NVL(p_blocked, 0)) / p_attempts, 3);
  END attack_efficiency;

  FUNCTION last_stat_id RETURN NUMBER IS
  BEGIN
    RETURN g_last_stat_id;
  END last_stat_id;

  -- R3 helper: raises ORA-20012 with a clear message
  PROCEDURE invalid_stats(p_message IN VARCHAR2) IS
  BEGIN
    RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_stats, 'Invalid statistics: ' || p_message);
  END invalid_stats;

  PROCEDURE record_player_stats(
      p_user_id          IN NUMBER,
      p_match_id         IN NUMBER,
      p_player_season_id IN NUMBER,
      p_team_id          IN NUMBER,
      p_pt_tot           IN NUMBER DEFAULT 0,
      p_pt_bp            IN NUMBER DEFAULT 0,
      p_pt_profloss      IN NUMBER DEFAULT 0,
      p_serv_tot         IN NUMBER DEFAULT 0,
      p_serv_err         IN NUMBER DEFAULT 0,
      p_serv_pt          IN NUMBER DEFAULT 0,
      p_rec_tot          IN NUMBER DEFAULT 0,
      p_rec_err          IN NUMBER DEFAULT 0,
      p_rec_pos_pct      IN NUMBER DEFAULT 0,
      p_rec_perf_pct     IN NUMBER DEFAULT 0,
      p_att_tot          IN NUMBER DEFAULT 0,
      p_att_err          IN NUMBER DEFAULT 0,
      p_att_blo          IN NUMBER DEFAULT 0,
      p_att_pt           IN NUMBER DEFAULT 0,
      p_blo_pt           IN NUMBER DEFAULT 0,
      p_vote             IN NUMBER DEFAULT NULL) IS

    l_home_id     matches.home_team_id%TYPE;
    l_away_id     matches.away_team_id%TYPE;
    l_match_seas  matches.season_id%TYPE;
    l_ps_team     team_seasons.team_id%TYPE;
    l_ps_season   team_seasons.season_id%TYPE;
    l_person_id   players.player_id%TYPE;
    l_player_name VARCHAR2(130);
    l_other_team  NUMBER;
  BEGIN
    -- Access: active user whose role may RECORD_STATS (R5, R6)
    pkg_security.check_access(p_user_id, 'RECORD_STATS');

    -- R2: the match must exist
    BEGIN
      SELECT home_team_id, away_team_id, season_id
      INTO   l_home_id, l_away_id, l_match_seas
      FROM   matches WHERE match_id = p_match_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
          'Match ' || p_match_id || ' does not exist.');
    END;

    -- R2: the player-season must exist
    BEGIN
      SELECT ts.team_id, ts.season_id, p.player_id, p.first_name || ' ' || p.last_name
      INTO   l_ps_team, l_ps_season, l_person_id, l_player_name
      FROM   player_seasons ps
      JOIN   team_seasons ts ON ts.team_season_id = ps.team_season_id
      JOIN   players p       ON p.player_id       = ps.player_id
      WHERE  ps.player_season_id = p_player_season_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
          'Player season ' || p_player_season_id || ' does not exist.');
    END;

    -- R2: the team must have played in this match
    IF p_team_id IS NULL OR p_team_id NOT IN (l_home_id, l_away_id) THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        'Team ' || p_team_id || ' did not play in match ' || p_match_id || '.');
    END IF;

    -- R2: the player's squad must be from the same season as the match
    IF l_ps_season <> l_match_seas THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        l_player_name || ' is registered for a different season than match ' || p_match_id || '.');
    END IF;

    -- R4: the player belongs to one team only
    IF l_ps_team <> p_team_id THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_conflicting_team,
        l_player_name || ' plays for team ' || l_ps_team ||
        ', not team ' || p_team_id || '. A player cannot be recorded for the other team.');
    END IF;

    -- R4: the same person must not already be recorded in this match for another team
    SELECT COUNT(*) INTO l_other_team
    FROM   player_match_stats s
    JOIN   player_seasons ps ON ps.player_season_id = s.player_season_id
    WHERE  s.match_id  = p_match_id
    AND    ps.player_id = l_person_id
    AND    s.team_id  <> p_team_id;
    IF l_other_team > 0 THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_conflicting_team,
        l_player_name || ' is already recorded for the other team in match ' || p_match_id || '.');
    END IF;

    -- R3: counts cannot be negative (pt_profloss can: it is won minus lost)
    IF LEAST(p_pt_tot, p_pt_bp, p_serv_tot, p_serv_err, p_serv_pt, p_rec_tot, p_rec_err,
             p_att_tot, p_att_err, p_att_blo, p_att_pt, p_blo_pt) < 0 THEN
      invalid_stats('counts cannot be negative.');
    END IF;

    -- R3: outcomes cannot exceed attempts
    IF p_serv_err + p_serv_pt > p_serv_tot THEN
      invalid_stats('serve errors (' || p_serv_err || ') + aces (' || p_serv_pt ||
                    ') cannot exceed serves (' || p_serv_tot || ').');
    END IF;
    IF p_rec_err > p_rec_tot THEN
      invalid_stats('reception errors (' || p_rec_err ||
                    ') cannot exceed receptions (' || p_rec_tot || ').');
    END IF;
    IF p_att_err + p_att_blo + p_att_pt > p_att_tot THEN
      invalid_stats('attack errors (' || p_att_err || ') + blocked (' || p_att_blo ||
                    ') + kills (' || p_att_pt || ') cannot exceed attacks (' || p_att_tot || ').');
    END IF;
    IF p_rec_pos_pct NOT BETWEEN 0 AND 100 OR p_rec_perf_pct NOT BETWEEN 0 AND 100 THEN
      invalid_stats('reception percentages must be between 0 and 100.');
    END IF;

    -- R1: insert; the unique constraint uq_pms_match_player stops a second row
    BEGIN
      INSERT INTO player_match_stats
        (match_id, player_season_id, team_id, vote,
         pt_tot, pt_bp, pt_profloss, serv_tot, serv_err, serv_pt,
         rec_tot, rec_err, rec_pos_pct, rec_perf_pct,
         att_tot, att_err, att_blo, att_pt, att_pct, blo_pt, entered_by)
      VALUES
        (p_match_id, p_player_season_id, p_team_id, p_vote,
         p_pt_tot, p_pt_bp, p_pt_profloss, p_serv_tot, p_serv_err, p_serv_pt,
         p_rec_tot, p_rec_err, p_rec_pos_pct, p_rec_perf_pct,
         p_att_tot, p_att_err, p_att_blo, p_att_pt,
         CASE WHEN p_att_tot > 0 THEN ROUND(p_att_pt / p_att_tot * 100, 2) ELSE 0 END,
         p_blo_pt, p_user_id)
      RETURNING stat_id INTO g_last_stat_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_duplicate_stats,
          'Statistics for ' || l_player_name || ' in match ' || p_match_id ||
          ' already exist. Each player has one row per match.');
    END;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Recorded statistics ' || g_last_stat_id || ' for ' || l_player_name ||
                         ' in match ' || p_match_id || ' (attack efficiency ' ||
                         NVL(TO_CHAR(attack_efficiency(p_att_pt, p_att_err, p_att_blo, p_att_tot),
                                     'FM0.000'), 'n/a') || ').');
  END record_player_stats;

END pkg_stats;
/
