--THE 7 TRIGGER THAT I USED, THE AUDIT LOG AND THE HISTORY PACKAGES
-- Trigger 1: stock goes down when an item is added to an order
CREATE OR REPLACE TRIGGER trg_items_reduce_stock
AFTER INSERT ON order_items
FOR EACH ROW
BEGIN
  UPDATE stock
     SET quantity_available = quantity_available - :NEW.quantity,
         updated_at = SYSDATE
   WHERE product_id = :NEW.product_id;
END;
/

-- Trigger 2: stock goes back up when an order is cancelled
CREATE OR REPLACE TRIGGER trg_order_cancel_restock
AFTER UPDATE OF order_status ON orders
FOR EACH ROW
WHEN (NEW.order_status = 'Cancelled' AND OLD.order_status <> 'Cancelled'
      AND NEW.order_id LIKE 'NEW%')
BEGIN
  UPDATE stock s
     SET s.quantity_available = s.quantity_available +
           (SELECT NVL(SUM(oi.quantity), 0) FROM order_items oi
             WHERE oi.order_id = :NEW.order_id AND oi.product_id = s.product_id),
         s.updated_at = SYSDATE
   WHERE s.product_id IN (SELECT product_id FROM order_items WHERE order_id = :NEW.order_id);
END;
/

-- Trigger 3: a low-stock alert when stock crosses the limit
CREATE OR REPLACE TRIGGER trg_stock_low_alert
AFTER UPDATE OF quantity_available ON stock
FOR EACH ROW
WHEN (NEW.quantity_available <= NEW.low_stock_limit
      AND OLD.quantity_available > OLD.low_stock_limit)
DECLARE
  v_name   products.product_name%TYPE;
  v_seller products.seller_id%TYPE;
BEGIN
  SELECT product_name, seller_id INTO v_name, v_seller
    FROM products WHERE product_id = :NEW.product_id;

  INSERT INTO alerts (alert_type, product_id, seller_id, message)
  VALUES ('LOW_STOCK', :NEW.product_id, v_seller,
          'Low stock: ' || v_name || ' has ' || :NEW.quantity_available ||
          ' left (limit ' || :NEW.low_stock_limit || ').');
END;
/

-- Trigger 4: enforce the order flow and "no shipping unless fully paid"
CREATE OR REPLACE TRIGGER trg_order_status_rules
BEFORE UPDATE OF order_status ON orders
FOR EACH ROW
WHEN (NEW.order_status <> OLD.order_status)
DECLARE
  v_ok   BOOLEAN;
  v_due  NUMBER;
  v_paid NUMBER;
BEGIN
  v_ok := (:OLD.order_status = 'Processing' AND :NEW.order_status IN ('Shipped','Cancelled'))
       OR (:OLD.order_status = 'Shipped'    AND :NEW.order_status = 'Delivered')
       OR (:OLD.order_status = 'Delivered'  AND :NEW.order_status = 'Returned');
  IF NOT v_ok THEN
    RAISE_APPLICATION_ERROR(-20014,
      'Invalid order step: ' || :OLD.order_status || ' cannot become ' || :NEW.order_status || '.');
  END IF;

  IF :NEW.order_status = 'Shipped' THEN
    SELECT NVL(SUM(revenue), 0) INTO v_due FROM order_items WHERE order_id = :NEW.order_id;
    v_due := v_due + :NEW.shipping_cost;
    SELECT NVL(SUM(payment_value), 0) INTO v_paid FROM payments WHERE order_id = :NEW.order_id;
    IF v_paid < v_due THEN
      RAISE_APPLICATION_ERROR(-20013,
        'Order not fully paid: ' || v_paid || ' paid of ' || v_due || '.');
    END IF;
  END IF;
END;
/

-- Trigger 5: when an order is delivered, record the real days and alert if it was late
CREATE OR REPLACE TRIGGER trg_order_late_delivery
BEFORE UPDATE OF order_status ON orders
FOR EACH ROW
WHEN (NEW.order_status = 'Delivered' AND OLD.order_status = 'Shipped')
DECLARE
  v_promised shipping_methods.promised_days%TYPE;
  v_days     NUMBER;
  v_seller   products.seller_id%TYPE;
BEGIN
  SELECT promised_days INTO v_promised FROM shipping_methods
   WHERE method_id = :NEW.shipping_method_id;
  v_days := GREATEST(1, TRUNC(SYSDATE) - TRUNC(:NEW.order_date));
  :NEW.shipping_days := v_days;

  IF v_days > v_promised THEN
    SELECT MIN(p.seller_id) INTO v_seller
      FROM order_items oi JOIN products p ON p.product_id = oi.product_id
     WHERE oi.order_id = :NEW.order_id;
    INSERT INTO alerts (alert_type, order_id, seller_id, message)
    VALUES ('LATE_DELIVERY', :NEW.order_id, v_seller,
            'Late delivery: order ' || :NEW.order_id || ' took ' || v_days ||
            ' days (promised ' || v_promised || ').');
  END IF;
END;
/

-- Trigger 6: alert when an order is returned
CREATE OR REPLACE TRIGGER trg_order_returned_alert
AFTER UPDATE OF order_status ON orders
FOR EACH ROW
WHEN (NEW.order_status = 'Returned' AND OLD.order_status <> 'Returned')
DECLARE
  v_seller products.seller_id%TYPE;
BEGIN
  SELECT MIN(p.seller_id) INTO v_seller
    FROM order_items oi JOIN products p ON p.product_id = oi.product_id
   WHERE oi.order_id = :NEW.order_id;
  INSERT INTO alerts (alert_type, order_id, seller_id, message)
  VALUES ('ORDER_RETURNED', :NEW.order_id, v_seller,
          'Order returned: ' || :NEW.order_id || '.');
END;
/

-- Trigger 7: alert for a high-value order (above 5000)
CREATE OR REPLACE TRIGGER trg_item_high_value
AFTER INSERT ON order_items
FOR EACH ROW
WHEN (NEW.revenue > 5000)
DECLARE
  v_seller products.seller_id%TYPE;
BEGIN
  SELECT seller_id INTO v_seller FROM products WHERE product_id = :NEW.product_id;
  INSERT INTO alerts (alert_type, order_id, product_id, seller_id, message)
  VALUES ('HIGH_VALUE_ORDER', :NEW.order_id, :NEW.product_id, v_seller,
          'High-value order: ' || :NEW.order_id || ' worth ' || :NEW.revenue || '.');
END;
/

-- 1. the audit package: remembers the user, writes the log
CREATE OR REPLACE PACKAGE pkg_audit AS
  PROCEDURE set_user (p_username IN VARCHAR2);
  FUNCTION  get_user RETURN VARCHAR2;
  PROCEDURE log_change (p_action IN VARCHAR2, p_table IN VARCHAR2, p_key IN VARCHAR2,
                        p_old IN VARCHAR2, p_new IN VARCHAR2);
END pkg_audit;
/
CREATE OR REPLACE PACKAGE BODY pkg_audit AS
  g_user VARCHAR2(100);

  PROCEDURE set_user (p_username IN VARCHAR2) IS
  BEGIN
    g_user := p_username;
  END set_user;

  FUNCTION get_user RETURN VARCHAR2 IS
  BEGIN
    RETURN g_user;
  END get_user;

  PROCEDURE log_change (p_action IN VARCHAR2, p_table IN VARCHAR2, p_key IN VARCHAR2,
                        p_old IN VARCHAR2, p_new IN VARCHAR2) IS
  BEGIN
    INSERT INTO audit_log (changed_by, action, table_name, record_key, old_value, new_value)
    VALUES (NVL(g_user, SYS_CONTEXT('USERENV', 'SESSION_USER')),
            p_action, p_table, p_key, SUBSTR(p_old, 1, 1000), SUBSTR(p_new, 1, 1000));
  END log_change;
END pkg_audit;
/

-- 2. the access check now also remembers who is acting
CREATE OR REPLACE FUNCTION fn_check_access (p_username IN VARCHAR2, p_action IN VARCHAR2)
RETURN VARCHAR2 IS
  v_role_id  users.role_id%TYPE;
  v_active   users.is_active%TYPE;
  v_role     roles.role_name%TYPE;
  v_count    NUMBER;
BEGIN
  BEGIN
    SELECT u.role_id, u.is_active, r.role_name
      INTO v_role_id, v_active, v_role
      FROM users u JOIN roles r ON r.role_id = u.role_id
     WHERE UPPER(u.username) = UPPER(p_username);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'User not found.');
  END;

  pkg_audit.set_user(p_username);

  IF v_active <> 'Y' THEN
    RAISE_APPLICATION_ERROR(-20002, 'Account inactive.');
  END IF;

  SELECT COUNT(*) INTO v_count FROM role_permissions
   WHERE role_id = v_role_id AND action_name = UPPER(p_action);

  IF v_count = 0 THEN
    RAISE_APPLICATION_ERROR(-20003, 'Not allowed for your role: ' || v_role || ' cannot ' || p_action || '.');
  END IF;

  RETURN v_role;
END fn_check_access;
/

-- 3. the audit triggers
CREATE OR REPLACE TRIGGER trg_audit_orders
AFTER INSERT OR DELETE OR UPDATE OF order_status ON orders
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('INSERT', 'orders', :NEW.order_id, NULL,
      'status=' || :NEW.order_status || ', customer=' || :NEW.customer_id);
  ELSIF DELETING THEN
    pkg_audit.log_change('DELETE', 'orders', :OLD.order_id,
      'status=' || :OLD.order_status, NULL);
  ELSIF :OLD.order_status <> :NEW.order_status THEN
    pkg_audit.log_change('STATUS CHANGE', 'orders', :NEW.order_id,
      :OLD.order_status, :NEW.order_status);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_payments
AFTER INSERT OR DELETE ON payments
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('INSERT', 'payments', :NEW.order_id, NULL,
      'value=' || :NEW.payment_value || ' via ' || :NEW.payment_method);
  ELSE
    pkg_audit.log_change('DELETE', 'payments', :OLD.order_id,
      'value=' || :OLD.payment_value || ' via ' || :OLD.payment_method, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_stock
AFTER UPDATE OF quantity_available ON stock
FOR EACH ROW
WHEN (OLD.quantity_available <> NEW.quantity_available)
BEGIN
  pkg_audit.log_change('STOCK CHANGE', 'stock', :NEW.product_id,
    TO_CHAR(:OLD.quantity_available), TO_CHAR(:NEW.quantity_available));
END;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR DELETE OR UPDATE OF is_active, role_id ON users
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('INSERT', 'users', :NEW.username, NULL,
      'role_id=' || :NEW.role_id || ', active=' || :NEW.is_active);
  ELSIF DELETING THEN
    pkg_audit.log_change('DELETE', 'users', :OLD.username,
      'role_id=' || :OLD.role_id || ', active=' || :OLD.is_active, NULL);
  ELSIF :OLD.is_active <> :NEW.is_active OR :OLD.role_id <> :NEW.role_id THEN
    pkg_audit.log_change('UPDATE', 'users', :NEW.username,
      'role_id=' || :OLD.role_id || ', active=' || :OLD.is_active,
      'role_id=' || :NEW.role_id || ', active=' || :NEW.is_active);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_permissions
AFTER INSERT OR DELETE ON role_permissions
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change('PERMISSION ADDED', 'role_permissions',
      :NEW.role_id || ':' || :NEW.action_name, NULL, 'allowed');
  ELSE
    pkg_audit.log_change('PERMISSION REMOVED', 'role_permissions',
      :OLD.role_id || ':' || :OLD.action_name, 'allowed', NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_shipping
AFTER UPDATE OF promised_days ON shipping_methods
FOR EACH ROW
WHEN (OLD.promised_days <> NEW.promised_days)
BEGIN
  pkg_audit.log_change('RULE CHANGE', 'shipping_methods', :NEW.method_name,
    TO_CHAR(:OLD.promised_days), TO_CHAR(:NEW.promised_days));
END;
/