-- =====================================================================
-- CourtEdge - PKG_STATS specification
-- Run as COURTEDGE (F5).
-- Recording player match statistics, with business rules R1-R4.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_stats AS

  -- Records one player's statistics for one match.
  -- Only the first four values are required; the counts default to 0.
  -- Rules checked (each with its own ORA-20xxx message):
  --   access : user active and allowed to RECORD_STATS     (R5, R6)
  --   R2     : match, player and team exist and belong together -> ORA-20011
  --   R4     : the player is not recorded for another team       -> ORA-20013
  --   R3     : no negative counts, errors/outcomes <= attempts   -> ORA-20012
  --   R1     : no second row for the same player and match       -> ORA-20010
  PROCEDURE record_player_stats(
      p_user_id          IN NUMBER,
      p_match_id         IN NUMBER,
      p_player_season_id IN NUMBER,
      p_team_id          IN NUMBER,
      p_pt_tot           IN NUMBER DEFAULT 0,   -- total points
      p_pt_bp            IN NUMBER DEFAULT 0,   -- break points
      p_pt_profloss      IN NUMBER DEFAULT 0,   -- points won minus lost (may be negative)
      p_serv_tot         IN NUMBER DEFAULT 0,   -- serves
      p_serv_err         IN NUMBER DEFAULT 0,   -- serve errors
      p_serv_pt          IN NUMBER DEFAULT 0,   -- aces
      p_rec_tot          IN NUMBER DEFAULT 0,   -- receptions
      p_rec_err          IN NUMBER DEFAULT 0,   -- reception errors
      p_rec_pos_pct      IN NUMBER DEFAULT 0,   -- positive reception %
      p_rec_perf_pct     IN NUMBER DEFAULT 0,   -- perfect reception %
      p_att_tot          IN NUMBER DEFAULT 0,   -- attacks
      p_att_err          IN NUMBER DEFAULT 0,   -- attack errors
      p_att_blo          IN NUMBER DEFAULT 0,   -- attacks blocked
      p_att_pt           IN NUMBER DEFAULT 0,   -- kills
      p_blo_pt           IN NUMBER DEFAULT 0,   -- block points
      p_vote             IN NUMBER DEFAULT NULL);

  -- (kills - errors - blocked) / attempts, rounded to 3 decimals; NULL if no attempts
  FUNCTION attack_efficiency(p_kills    IN NUMBER,
                             p_errors   IN NUMBER,
                             p_blocked  IN NUMBER,
                             p_attempts IN NUMBER) RETURN NUMBER;

  -- The id of the last row recorded in this session (useful in tests)
  FUNCTION last_stat_id RETURN NUMBER;

END pkg_stats;
/
