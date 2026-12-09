
CREATE OR REPLACE TRIGGER trg_acc_alert
AFTER INSERT ON accidents
FOR EACH ROW
BEGIN
  IF pkg_load.g_loading THEN
    RETURN;
  END IF;

  IF :NEW.severity = 'FATAL' THEN
    INSERT INTO accident_alerts (accident_id, alert_type, message)
    VALUES (:NEW.accident_id, 'FATAL',
            'Fatal accident on segment ' || :NEW.segment_id || ' at ' || :NEW.accident_time
            || ' (' || :NEW.casualties || ' casualties). Send investigation team.');
  END IF;

  IF :NEW.predicted_risk > pkg_rules.c_high_risk_pct THEN
    INSERT INTO accident_alerts (accident_id, alert_type, message)
    VALUES (:NEW.accident_id, 'HIGH_RISK',
            'Predicted serious/fatal risk ' || ROUND(:NEW.predicted_risk * 100, 1)
            || '% is above the ' || (pkg_rules.c_high_risk_pct * 100) || '% limit.');
  END IF;
END;
/

-- =====================================================================
-- 2. Keep accident totals per road segment, flag blackspots
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_segment_totals
AFTER INSERT ON accidents
FOR EACH ROW
DECLARE
  l_count road_segments.accident_count%TYPE;
  l_flag  road_segments.is_blackspot%TYPE;
BEGIN
  IF pkg_load.g_loading THEN
    RETURN;
  END IF;

  UPDATE road_segments
  SET accident_count = accident_count + 1
  WHERE segment_id = :NEW.segment_id
  RETURNING accident_count, is_blackspot INTO l_count, l_flag;

  IF l_count >= pkg_rules.c_blackspot_count AND l_flag = 'N' THEN
    UPDATE road_segments SET is_blackspot = 'Y' WHERE segment_id = :NEW.segment_id;
    INSERT INTO accident_alerts (accident_id, alert_type, message)
    VALUES (:NEW.accident_id, 'BLACKSPOT',
            'Segment ' || :NEW.segment_id || ' reached ' || l_count || ' accidents and is now a blackspot.');
  END IF;
END;
/

-- =====================================================================
-- 3. R4: unlicensed or underage driver in a crash gets a ticket automatically
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_license_ticket
AFTER INSERT ON accident_vehicles
FOR EACH ROW
DECLARE
  l_driver    drivers.driver_id%TYPE;
  l_license   drivers.license_status%TYPE;
  l_violation violations.violation_id%TYPE;
  l_reporter  accidents.reported_by%TYPE;
BEGIN
  IF pkg_load.g_loading THEN
    RETURN;
  END IF;

  SELECT d.driver_id, d.license_status INTO l_driver, l_license
  FROM vehicles v JOIN drivers d ON d.driver_id = v.driver_id
  WHERE v.vehicle_id = :NEW.vehicle_id;

  IF l_license IN ('NO_LICENSE', 'UNDERAGE', 'EXPIRED', 'SUSPENDED') THEN
    SELECT violation_id INTO l_violation FROM violations WHERE violation_code = 'NO_LICENSE';
    SELECT reported_by INTO l_reporter FROM accidents WHERE accident_id = :NEW.accident_id;

    INSERT INTO tickets (accident_id, driver_id, vehicle_id, violation_id, issued_by)
    VALUES (:NEW.accident_id, l_driver, :NEW.vehicle_id, l_violation,
            NVL(pkg_security.g_app_user, l_reporter));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL;   -- vehicle has no driver on record: nothing to check
END;
/

-- =====================================================================
-- 4. Fill the fine from the violation's default when none is given
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_ticket_fine
BEFORE INSERT ON tickets
FOR EACH ROW
BEGIN
  IF :NEW.fine_amount IS NULL THEN
    SELECT default_fine INTO :NEW.fine_amount
    FROM violations WHERE violation_id = :NEW.violation_id;
  END IF;
END;
/

-- =====================================================================
-- 5. R5: 3+ unpaid critical tickets suspend the vehicle; clearing them reactivates it.
--    Compound trigger: collect vehicle ids per row, count after the statement
--    (reading TICKETS inside a row trigger on TICKETS would raise ORA-04091).
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_repeat_offender
FOR INSERT OR UPDATE OF status ON tickets
COMPOUND TRIGGER

  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_vehicles t_ids;

  AFTER EACH ROW IS
  BEGIN
    g_vehicles(g_vehicles.COUNT + 1) := :NEW.vehicle_id;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    l_unpaid NUMBER;
  BEGIN
    FOR i IN 1 .. g_vehicles.COUNT LOOP
      SELECT COUNT(*) INTO l_unpaid
      FROM tickets t JOIN violations v ON v.violation_id = t.violation_id
      WHERE t.vehicle_id = g_vehicles(i)
        AND t.status = 'UNPAID'
        AND v.is_critical = 'Y';

      IF l_unpaid >= pkg_rules.c_unpaid_critical_limit THEN
        UPDATE vehicles SET reg_status = 'SUSPENDED'
        WHERE vehicle_id = g_vehicles(i) AND reg_status <> 'SUSPENDED';
      ELSE
        UPDATE vehicles SET reg_status = 'ACTIVE'
        WHERE vehicle_id = g_vehicles(i) AND reg_status = 'SUSPENDED';
      END IF;
    END LOOP;
    g_vehicles.DELETE;
  END AFTER STATEMENT;

END trg_repeat_offender;
/

-- =====================================================================
-- 6. R6: audit history (application user, not the database user).
--    INSERTING / UPDATING are PL/SQL-only, so the action is worked out
--    in PL/SQL first and then inserted.
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_audit_accidents
AFTER INSERT OR UPDATE OF severity, status ON accidents
FOR EACH ROW
DECLARE
  l_action audit_log.action%TYPE;
  l_old    audit_log.old_value%TYPE;
BEGIN
  IF pkg_load.g_loading THEN
    RETURN;
  END IF;

  IF INSERTING THEN
    l_action := 'INSERT';
  ELSE
    l_action := 'UPDATE';
    l_old    := 'severity=' || :OLD.severity || ', status=' || :OLD.status;
  END IF;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.g_app_user, l_action, 'ACCIDENTS', :NEW.accident_id, l_old,
          'severity=' || :NEW.severity || ', casualties=' || :NEW.casualties || ', status=' || :NEW.status);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_tickets
AFTER INSERT OR UPDATE OF status ON tickets
FOR EACH ROW
DECLARE
  l_action audit_log.action%TYPE;
  l_old    audit_log.old_value%TYPE;
BEGIN
  IF INSERTING THEN
    l_action := 'INSERT';
  ELSE
    l_action := 'UPDATE';
    l_old    := :OLD.status;
  END IF;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.g_app_user, l_action, 'TICKETS', :NEW.ticket_id, l_old,
          :NEW.status || ', vehicle ' || :NEW.vehicle_id || ', fine ' || :NEW.fine_amount);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_vehicles
AFTER UPDATE OF reg_status ON vehicles
FOR EACH ROW
WHEN (OLD.reg_status <> NEW.reg_status)
BEGIN
  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.g_app_user, 'UPDATE', 'VEHICLES', :NEW.vehicle_id,
          :OLD.reg_status, :NEW.reg_status);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OF is_active, role_id ON app_users
FOR EACH ROW
DECLARE
  l_action audit_log.action%TYPE;
  l_old    audit_log.old_value%TYPE;
BEGIN
  IF INSERTING THEN
    l_action := 'INSERT';
  ELSE
    l_action := 'UPDATE';
    l_old    := 'active=' || :OLD.is_active || ', role=' || :OLD.role_id;
  END IF;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.g_app_user, l_action, 'APP_USERS', :NEW.user_id, l_old,
          'active=' || :NEW.is_active || ', role=' || :NEW.role_id);
END;
/

-- Check: every trigger, its event and table, and that it compiled (VALID)
SELECT t.trigger_name, t.triggering_event, t.table_name, o.status
FROM user_triggers t
JOIN user_objects o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
ORDER BY t.table_name, t.trigger_name;