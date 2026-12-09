-- =====================================================================
-- CourtEdge - PKG_SCOUTING specification
-- Run as COURTEDGE (F5).
-- Workflow: a Scout submits a report -> it waits as PENDING_REVIEW ->
-- a Manager approves or rejects it. Every decision goes to the history.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_scouting AS

  -- Only Scouts (SUBMIT_REPORT). Rating 1-10; recommendation SIGN, MONITOR or NOT_SUITABLE.
  PROCEDURE submit_report(p_user_id        IN NUMBER,
                          p_player_id      IN NUMBER,
                          p_rating         IN NUMBER,
                          p_recommendation IN VARCHAR2,
                          p_strengths      IN VARCHAR2 DEFAULT NULL,
                          p_weaknesses     IN VARCHAR2 DEFAULT NULL);

  -- Only Managers (REVIEW_REPORT). p_decision = 'APPROVED' or 'REJECTED'.
  -- A report can be reviewed once (ORA-20015 otherwise).
  PROCEDURE review_report(p_user_id   IN NUMBER,
                          p_report_id IN NUMBER,
                          p_decision  IN VARCHAR2,
                          p_comment   IN VARCHAR2 DEFAULT NULL);

  FUNCTION last_report_id RETURN NUMBER;

END pkg_scouting;
/
