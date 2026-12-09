-- =====================================================================
-- CourtEdge - PKG_SECURITY specification
-- Run as COURTEDGE (F5).
-- Every protected procedure calls check_access on its first line, so the
-- rules apply whether the call comes from PKG_UI, Python or SQL Developer.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_security AS

  -- Checks, in this order:
  --   1. the user exists            -> ORA-20004
  --   2. the account is ACTIVE      -> ORA-20001  (rule R5)
  --   3. the role allows p_action   -> ORA-20002  (rule R6)
  -- On success it remembers the user, so triggers and the audit log know
  -- which CourtEdge user made the change.
  PROCEDURE check_access(p_user_id IN NUMBER, p_action IN VARCHAR2);

  -- Rule R6: a coach may only evaluate the teams assigned to them -> ORA-20003
  PROCEDURE check_coach_team(p_user_id IN NUMBER, p_team_id IN NUMBER);

  -- TRUE / FALSE without raising an error (used by PKG_UI to show menus)
  FUNCTION has_permission(p_user_id IN NUMBER, p_action IN VARCHAR2) RETURN BOOLEAN;

  -- The CourtEdge user of the current session (NULL if none checked yet)
  FUNCTION current_user_id   RETURN NUMBER;
  FUNCTION current_user_name RETURN VARCHAR2;

END pkg_security;
/
