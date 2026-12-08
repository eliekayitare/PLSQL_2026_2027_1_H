/* Task 18: 18_triggers_audit.sql
   I add the other automatic actions and the history. Two triggers
   block any edit of a cancelled invoice or its lines, even when
   someone uses plain SQL instead of my procedures (R4). One trigger
   creates an alert when a refund is at or above the large-refund
   limit, and another creates an alert when a return is at or above
   the high-return percentage of what was bought. Four audit triggers
   write who did what and when into audit_log, using the user that
   pkg_context remembers. A view called v_audit_log shows the
   application user name, and pkg_admin lets an admin activate or
   deactivate a user so that change is also recorded. */

CREATE OR REPLACE TRIGGER trg_block_cancelled_lines
BEFORE INSERT OR UPDATE OR DELETE ON invoice_lines
FOR EACH ROW
DECLARE
  v_status invoices.status%TYPE;
BEGIN
  SELECT status INTO v_status FROM invoices
   WHERE invoice_no = NVL(:NEW.invoice_no, :OLD.invoice_no);
  IF v_status = 'CANCELLED' THEN
    RAISE_APPLICATION_ERROR(-20012, 'A cancelled invoice cannot be edited (rule R4)');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN NULL;
END trg_block_cancelled_lines;
/

CREATE OR REPLACE TRIGGER trg_block_cancelled_invoices
BEFORE UPDATE ON invoices
FOR EACH ROW
BEGIN
  IF :OLD.status = 'CANCELLED' THEN
    RAISE_APPLICATION_ERROR(-20012,
      'Invoice ' || :OLD.invoice_no || ' is cancelled and cannot be edited (rule R4)');
  END IF;
END trg_block_cancelled_invoices;
/

CREATE OR REPLACE TRIGGER trg_large_refund_alert
AFTER INSERT ON refunds
FOR EACH ROW
BEGIN
  IF :NEW.amount >= pkg_rules.c_large_refund_amount THEN
    INSERT INTO alerts (alert_type, message)
    VALUES ('LARGE_REFUND',
            'Refund ' || :NEW.refund_id || ' of ' || :NEW.amount ||
            ' is at or above the limit of ' || pkg_rules.c_large_refund_amount);
  END IF;
END trg_large_refund_alert;
/

CREATE OR REPLACE TRIGGER trg_high_return_alert
AFTER INSERT ON returns
FOR EACH ROW
DECLARE
  v_bought invoice_lines.quantity%TYPE;
  v_pct    NUMBER;
BEGIN
  SELECT quantity INTO v_bought FROM invoice_lines WHERE line_id = :NEW.line_id;
  v_pct := ROUND(:NEW.return_qty / v_bought * 100);
  IF v_pct >= pkg_rules.c_high_return_rate_pct THEN
    INSERT INTO alerts (alert_type, message)
    VALUES ('HIGH_RETURN_RATE',
            'Return ' || :NEW.return_id || ' is ' || v_pct || '% of the quantity bought (limit ' ||
            pkg_rules.c_high_return_rate_pct || '%)');
  END IF;
END trg_high_return_alert;
/

CREATE OR REPLACE TRIGGER trg_audit_returns
AFTER INSERT OR UPDATE ON returns
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, new_value)
    VALUES (pkg_context.get_user, 'RETURNS', TO_CHAR(:NEW.return_id), 'INSERT',
            'qty ' || :NEW.return_qty || ', status ' || :NEW.status);
  ELSIF :OLD.status <> :NEW.status THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, old_value, new_value)
    VALUES (pkg_context.get_user, 'RETURNS', TO_CHAR(:NEW.return_id),
            CASE :NEW.status WHEN 'APPROVED' THEN 'APPROVE'
                             WHEN 'REJECTED' THEN 'REJECT' ELSE 'UPDATE' END,
            :OLD.status, :NEW.status);
  END IF;
END trg_audit_returns;
/

CREATE OR REPLACE TRIGGER trg_audit_refunds
AFTER INSERT ON refunds
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (user_id, table_name, record_id, action, new_value)
  VALUES (pkg_context.get_user, 'REFUNDS', TO_CHAR(:NEW.refund_id), 'APPROVE',
          'refund ' || :NEW.amount || ' for return ' || :NEW.return_id);
END trg_audit_refunds;
/

CREATE OR REPLACE TRIGGER trg_audit_invoices
AFTER INSERT OR UPDATE ON invoices
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, new_value)
    VALUES (pkg_context.get_user, 'INVOICES', :NEW.invoice_no, 'INSERT',
            'customer ' || :NEW.customer_id || ', status ' || :NEW.status);
  ELSIF :OLD.status <> :NEW.status THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, old_value, new_value)
    VALUES (pkg_context.get_user, 'INVOICES', :NEW.invoice_no,
            CASE :NEW.status WHEN 'CANCELLED' THEN 'CANCEL' ELSE 'UPDATE' END,
            :OLD.status, :NEW.status);
  END IF;
END trg_audit_invoices;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER UPDATE OF is_active, role_id ON app_users
FOR EACH ROW
BEGIN
  IF :OLD.is_active <> :NEW.is_active THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, old_value, new_value)
    VALUES (pkg_context.get_user, 'APP_USERS', TO_CHAR(:NEW.user_id), 'UPDATE',
            CASE :OLD.is_active WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END,
            CASE :NEW.is_active WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END);
  END IF;
  IF :OLD.role_id <> :NEW.role_id THEN
    INSERT INTO audit_log (user_id, table_name, record_id, action, old_value, new_value)
    VALUES (pkg_context.get_user, 'APP_USERS', TO_CHAR(:NEW.user_id), 'UPDATE',
            'role ' || :OLD.role_id, 'role ' || :NEW.role_id);
  END IF;
END trg_audit_users;
/

CREATE OR REPLACE VIEW v_audit_log AS
SELECT a.log_id, a.changed_at, NVL(u.username, '(system)') AS changed_by,
       a.action, a.table_name, a.record_id, a.old_value, a.new_value
FROM audit_log a
LEFT JOIN app_users u ON u.user_id = a.user_id;

CREATE OR REPLACE PACKAGE pkg_admin AS
  PROCEDURE set_user_active (p_user_id IN NUMBER, p_target_id IN NUMBER,
                             p_active IN VARCHAR2);
END pkg_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS
  PROCEDURE set_user_active (p_user_id IN NUMBER, p_target_id IN NUMBER,
                             p_active IN VARCHAR2) IS
  BEGIN
    pkg_access.check_access(p_user_id, 'MANAGE_USERS');
    pkg_context.set_user(p_user_id);

    IF p_active NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20021, 'The active flag must be Y or N');
    END IF;

    UPDATE app_users SET is_active = p_active WHERE user_id = p_target_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'User ' || p_target_id || ' does not exist');
    END IF;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('User ' || pkg_access.get_username(p_target_id) ||
                         ' set to ' || CASE p_active WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END ||
                         ' by ' || pkg_access.get_username(p_user_id) || '.');
  END set_user_active;
END pkg_admin;
/