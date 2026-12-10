-- =====================================================================
-- The lecturer's sample demo says the history must also record DECISIONS
-- (for example APPROVE or CLOSE). In this project the decision is closing
-- an alert (pkg_supply.resolve_alert). This trigger writes it to audit_log
-- with the application user, the old status, the new status and the time.
-- =====================================================================

CREATE OR REPLACE TRIGGER trg_alerts_audit
AFTER UPDATE OF status ON alerts
FOR EACH ROW
WHEN (OLD.status <> NEW.status)
BEGIN
  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('ALERTS', TO_CHAR(:NEW.alert_id), 'UPDATE',
          'status=' || :OLD.status,
          'status=' || :NEW.status || '; resolved_by=' || :NEW.resolved_by,
          pkg_security.app_user);
END trg_alerts_audit;
/

SHOW ERRORS TRIGGER trg_alerts_audit


