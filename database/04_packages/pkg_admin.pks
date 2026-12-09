-- =====================================================================
-- CourtEdge - PKG_ADMIN specification
-- Run as COURTEDGE (F5).
-- User management. Every procedure needs the MANAGE_USERS permission
-- (Administrators only). p_admin_id is the administrator doing the work.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_admin AS

  -- p_role_code: ADMIN, COACH, SCOUT or MANAGER
  PROCEDURE create_user(p_admin_id  IN NUMBER,
                        p_username  IN VARCHAR2,
                        p_full_name IN VARCHAR2,
                        p_role_code IN VARCHAR2,
                        p_email     IN VARCHAR2 DEFAULT NULL);

  -- p_status: ACTIVE, INACTIVE or SUSPENDED. Administrators cannot block themselves.
  PROCEDURE set_user_status(p_admin_id IN NUMBER,
                            p_user_id  IN NUMBER,
                            p_status   IN VARCHAR2);

  PROCEDURE assign_role(p_admin_id  IN NUMBER,
                        p_user_id   IN NUMBER,
                        p_role_code IN VARCHAR2);

  -- Gives a coach the right to evaluate a team (rule R6)
  PROCEDURE assign_coach_team(p_admin_id IN NUMBER,
                              p_coach_id IN NUMBER,
                              p_team_id  IN NUMBER);

END pkg_admin;
/
