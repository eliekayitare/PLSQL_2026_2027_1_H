-- =====================================================================
--   1. TRG_SHIP_STATUS        sets status and delay days from the dates
--   2. TRG_SHIP_BLOCK_FUTURE  blocks a delivery date in the future
--   3. TRG_SHIP_PRICE_ALERT   alert when a new price is > 1.5x product average
--   4. TRG_SHIP_DELAY_ALERT   alert when a delivery is more than 30 days late
--   5. TRG_SHIP_AUDIT         history of shipment changes
--   6. TRG_USERS_AUDIT        history of user account changes
-- Note: shipments loaded by the cleaning package have created_by = NULL.
-- Their inserts are not audited or alerted (they are recorded in load_report).
-- =====================================================================

-- 1. Fill status and delay_days automatically
CREATE OR REPLACE TRIGGER trg_ship_status
BEFORE INSERT OR UPDATE OF scheduled_date, delivered_date ON shipments
FOR EACH ROW
BEGIN
  IF :NEW.delivered_date IS NULL THEN
    :NEW.status     := 'PENDING';
    :NEW.delay_days := NULL;
  ELSIF :NEW.delivered_date > :NEW.scheduled_date THEN
    :NEW.status     := 'DELAYED';
    :NEW.delay_days := :NEW.delivered_date - :NEW.scheduled_date;
  ELSE
    :NEW.status     := 'DELIVERED';
    :NEW.delay_days := 0;
  END IF;
END trg_ship_status;
/

-- 2. Block an impossible delivery date
CREATE OR REPLACE TRIGGER trg_ship_block_future
BEFORE INSERT OR UPDATE OF delivered_date ON shipments
FOR EACH ROW
BEGIN
  IF :NEW.delivered_date IS NOT NULL AND :NEW.delivered_date > SYSDATE THEN
    RAISE_APPLICATION_ERROR(-20020, 'Delivered date cannot be in the future.');
  END IF;
END trg_ship_block_future;
/

-- 3. Price spike alert (compound trigger avoids the "mutating table" error)
CREATE OR REPLACE TRIGGER trg_ship_price_alert
FOR INSERT ON shipments
COMPOUND TRIGGER

  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.created_by IS NOT NULL THEN
      g_ids(g_ids.COUNT + 1) := :NEW.shipment_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP
      INSERT INTO alerts (alert_type, shipment_id, product_id, message, severity)
      SELECT 'PRICE_SPIKE', s.shipment_id, s.product_id,
             'Unit price ' || s.unit_price ||
             ' is more than 1.5 times the product average ' || ROUND(a.avg_p, 4),
             'HIGH'
        FROM shipments s
        JOIN (SELECT product_id, AVG(unit_price) AS avg_p, COUNT(*) AS n
                FROM shipments
               GROUP BY product_id) a
          ON a.product_id = s.product_id
       WHERE s.shipment_id = g_ids(i)
         AND a.n >= 4
         AND s.unit_price > 1.5 * a.avg_p;
    END LOOP;
    g_ids.DELETE;
  END AFTER STATEMENT;

END trg_ship_price_alert;
/

-- 4. Delay alert when a delivery is recorded more than 30 days late
CREATE OR REPLACE TRIGGER trg_ship_delay_alert
AFTER UPDATE OF delivered_date ON shipments
FOR EACH ROW
WHEN (NEW.delay_days > 30)
BEGIN
  INSERT INTO alerts (alert_type, shipment_id, product_id, message, severity)
  VALUES ('DELAY', :NEW.shipment_id, :NEW.product_id,
          'Shipment ' || :NEW.shipment_id || ' was delivered ' ||
          :NEW.delay_days || ' days late.', 'MEDIUM');
END trg_ship_delay_alert;
/

-- 5. History of shipment changes: who, what, when
CREATE OR REPLACE TRIGGER trg_ship_audit
AFTER INSERT OR UPDATE OR DELETE ON shipments
FOR EACH ROW
DECLARE
  l_action VARCHAR2(10);
  l_id     VARCHAR2(50);
  l_old    VARCHAR2(4000);
  l_new    VARCHAR2(4000);
BEGIN
  IF INSERTING THEN
    IF :NEW.created_by IS NULL THEN
      RETURN;
    END IF;
    l_action := 'INSERT';
    l_id     := TO_CHAR(:NEW.shipment_id);
    l_new    := 'status=' || :NEW.status || '; unit_price=' || :NEW.unit_price ||
                '; quantity=' || :NEW.quantity;
  ELSIF UPDATING THEN
    l_action := 'UPDATE';
    l_id     := TO_CHAR(:NEW.shipment_id);
    l_old    := 'status=' || :OLD.status || '; delivered=' ||
                TO_CHAR(:OLD.delivered_date, 'YYYY-MM-DD') ||
                '; delay_days=' || :OLD.delay_days;
    l_new    := 'status=' || :NEW.status || '; delivered=' ||
                TO_CHAR(:NEW.delivered_date, 'YYYY-MM-DD') ||
                '; delay_days=' || :NEW.delay_days;
  ELSE
    IF :OLD.created_by IS NULL THEN
      RETURN;
    END IF;
    l_action := 'DELETE';
    l_id     := TO_CHAR(:OLD.shipment_id);
    l_old    := 'status=' || :OLD.status || '; unit_price=' || :OLD.unit_price;
  END IF;

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('SHIPMENTS', l_id, l_action, l_old, l_new, pkg_security.app_user);
END trg_ship_audit;
/

-- 6. History of user account changes
CREATE OR REPLACE TRIGGER trg_users_audit
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
DECLARE
  l_action VARCHAR2(10);
  l_id     VARCHAR2(50);
  l_old    VARCHAR2(4000);
  l_new    VARCHAR2(4000);
BEGIN
  IF INSERTING THEN
    l_action := 'INSERT';
    l_id     := :NEW.username;
    l_new    := 'role_id=' || :NEW.role_id || '; active=' || :NEW.is_active;
  ELSIF UPDATING THEN
    l_action := 'UPDATE';
    l_id     := :NEW.username;
    l_old    := 'role_id=' || :OLD.role_id || '; active=' || :OLD.is_active;
    l_new    := 'role_id=' || :NEW.role_id || '; active=' || :NEW.is_active;
  ELSE
    l_action := 'DELETE';
    l_id     := :OLD.username;
    l_old    := 'role_id=' || :OLD.role_id || '; active=' || :OLD.is_active;
  END IF;

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('APP_USERS', l_id, l_action, l_old, l_new, pkg_security.app_user);
END trg_users_audit;
/

SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;
SHOW ERRORS
