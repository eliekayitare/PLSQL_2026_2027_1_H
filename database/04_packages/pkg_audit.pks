-- =====================================================================
-- CourtEdge - PKG_AUDIT specification
-- Run as COURTEDGE (F5). Writes the history in AUDIT_LOG.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_audit AS

  -- Records a change or decision as part of the caller's transaction
  -- (it is saved together with the change, or undone together with it).
  PROCEDURE log_action(p_action    IN VARCHAR2,
                       p_table     IN VARCHAR2,
                       p_record_id IN NUMBER   DEFAULT NULL,
                       p_old_value IN VARCHAR2 DEFAULT NULL,
                       p_new_value IN VARCHAR2 DEFAULT NULL,
                       p_status    IN VARCHAR2 DEFAULT 'SUCCESS');

  -- Records a refused attempt. Saved in its own transaction, so it is kept
  -- even though the refused action itself is rolled back.
  PROCEDURE log_denied(p_user_id IN NUMBER,
                       p_action  IN VARCHAR2,
                       p_reason  IN VARCHAR2);

  -- Prints the latest history rows (needs the VIEW_AUDIT permission)
  PROCEDURE show_history(p_user_id IN NUMBER,
                         p_table   IN VARCHAR2 DEFAULT NULL,
                         p_rows    IN PLS_INTEGER DEFAULT 15);

END pkg_audit;
/
