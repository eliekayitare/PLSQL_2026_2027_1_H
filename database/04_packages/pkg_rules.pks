-- =====================================================================
-- CourtEdge - PKG_RULES (specification only, no body needed)
-- Run as COURTEDGE (F5).
--
-- The ONE place where every business-rule setting and error code lives.
-- To change a rule live in the demo: edit a value below, press F5 to
-- recompile, and run the action again. The other packages pick up the
-- new value automatically.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_rules AS

  -- -------------------------------------------------------------------
  -- Rule settings
  -- -------------------------------------------------------------------
  -- R7: create a performance alert when attack efficiency falls this many
  --     percent below the player's season average (or stored prediction)
  c_alert_drop_pct        CONSTANT NUMBER      := 30;

  -- R7: ignore matches with fewer attacks than this (too few to judge)
  c_min_attack_attempts   CONSTANT PLS_INTEGER := 10;

  -- Scouting report ratings
  c_rating_min            CONSTANT PLS_INTEGER := 1;
  c_rating_max            CONSTANT PLS_INTEGER := 10;

  -- Analytics: minimum attacks in a season to appear in rankings
  c_min_season_attacks    CONSTANT PLS_INTEGER := 100;

  -- -------------------------------------------------------------------
  -- Error codes (RAISE_APPLICATION_ERROR uses -20000 to -20999)
  -- -------------------------------------------------------------------
  c_err_inactive_user     CONSTANT PLS_INTEGER := -20001;  -- R5
  c_err_role_not_allowed  CONSTANT PLS_INTEGER := -20002;  -- R6
  c_err_not_assigned      CONSTANT PLS_INTEGER := -20003;  -- R6 coach not assigned to team
  c_err_unknown_user      CONSTANT PLS_INTEGER := -20004;
  c_err_duplicate_stats   CONSTANT PLS_INTEGER := -20010;  -- R1
  c_err_invalid_reference CONSTANT PLS_INTEGER := -20011;  -- R2
  c_err_invalid_stats     CONSTANT PLS_INTEGER := -20012;  -- R3
  c_err_conflicting_team  CONSTANT PLS_INTEGER := -20013;  -- R4
  c_err_prediction_leak   CONSTANT PLS_INTEGER := -20014;  -- R8
  c_err_invalid_status    CONSTANT PLS_INTEGER := -20015;  -- e.g. reviewing a report twice
  c_err_invalid_input     CONSTANT PLS_INTEGER := -20016;  -- missing or out-of-range value

  -- -------------------------------------------------------------------
  -- Named exceptions for the same codes, so other code can write
  --   EXCEPTION WHEN pkg_rules.e_inactive_user THEN ...
  -- (PRAGMA EXCEPTION_INIT needs the number itself, not the constant)
  -- -------------------------------------------------------------------
  e_inactive_user     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive_user,     -20001);
  e_role_not_allowed  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_role_not_allowed,  -20002);
  e_not_assigned      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_assigned,      -20003);
  e_unknown_user      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,      -20004);
  e_duplicate_stats   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_duplicate_stats,   -20010);
  e_invalid_reference EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_reference, -20011);
  e_invalid_stats     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_stats,     -20012);
  e_conflicting_team  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_conflicting_team,  -20013);
  e_prediction_leak   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_prediction_leak,   -20014);
  e_invalid_status    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_status,    -20015);
  e_invalid_input     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_input,     -20016);

END pkg_rules;
/
