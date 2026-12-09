-- =====================================================================
-- CourtEdge - PKG_COACH specification
-- Run as COURTEDGE (F5).
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_coach AS

  -- Only Coaches (RECORD_EVALUATION), and only for teams assigned to them (R6, ORA-20003).
  -- p_match_id is optional: give it to evaluate one match, leave it out for the season.
  PROCEDURE record_team_evaluation(p_user_id        IN NUMBER,
                                   p_team_id        IN NUMBER,
                                   p_season_id      IN NUMBER,
                                   p_strengths      IN VARCHAR2,
                                   p_weaknesses     IN VARCHAR2,
                                   p_tactical_notes IN VARCHAR2 DEFAULT NULL,
                                   p_match_id       IN NUMBER   DEFAULT NULL);

END pkg_coach;
/
