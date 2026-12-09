-- =====================================================================
-- CourtEdge - PKG_COACH body
-- Run as COURTEDGE (F5), after pkg_coach.pks.
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_coach AS

  PROCEDURE record_team_evaluation(p_user_id        IN NUMBER,
                                   p_team_id        IN NUMBER,
                                   p_season_id      IN NUMBER,
                                   p_strengths      IN VARCHAR2,
                                   p_weaknesses     IN VARCHAR2,
                                   p_tactical_notes IN VARCHAR2 DEFAULT NULL,
                                   p_match_id       IN NUMBER   DEFAULT NULL) IS
    l_count PLS_INTEGER;
    l_id    team_evaluations.evaluation_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'RECORD_EVALUATION');
    pkg_security.check_coach_team(p_user_id, p_team_id);     -- R6: own teams only

    -- The team must have played in that season
    SELECT COUNT(*) INTO l_count
    FROM   team_seasons WHERE team_id = p_team_id AND season_id = p_season_id;
    IF l_count = 0 THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
        'Team ' || p_team_id || ' did not play in season ' || p_season_id || '.');
    END IF;

    -- If a match is given, the team must have played in it, in that season
    IF p_match_id IS NOT NULL THEN
      SELECT COUNT(*) INTO l_count
      FROM   matches
      WHERE  match_id = p_match_id
      AND    season_id = p_season_id
      AND    p_team_id IN (home_team_id, away_team_id);
      IF l_count = 0 THEN
        RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_reference,
          'Team ' || p_team_id || ' did not play match ' || p_match_id ||
          ' in season ' || p_season_id || '.');
      END IF;
    END IF;

    IF TRIM(p_strengths) IS NULL AND TRIM(p_weaknesses) IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_rules.c_err_invalid_input,
        'An evaluation needs at least strengths or weaknesses.');
    END IF;

    INSERT INTO team_evaluations (team_id, coach_id, season_id, match_id,
                                  strengths, weaknesses, tactical_notes)
    VALUES (p_team_id, p_user_id, p_season_id, p_match_id,
            p_strengths, p_weaknesses, p_tactical_notes)
    RETURNING evaluation_id INTO l_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Team evaluation ' || l_id || ' recorded for team ' || p_team_id || '.');
  END record_team_evaluation;

END pkg_coach;
/
