-- =====================================================================
--   PKG_SECURITY : checks who the user is, if active, and their role
--   PKG_USERS    : ADMIN actions (add user, activate / deactivate)
--   PKG_SUPPLY   : shipment actions with the business rules
-- Error codes:
--   -20001 user not found     -20002 account inactive   -20003 role not allowed
--   -20004 unknown role       -20005 username exists    -20006 bad active flag
--   -20007 user not found     -20008 admin self-deactivate  -20009 missing text
--   -20010 price <= 0         -20011 bad quantity       -20012 bad shipment mode
--   -20013 bad status         -20014 price ceiling      -20015 id not found
--   -20016 shipment not found -20017 future delivery    -20018 alert not found
--   -20019 date required
-- =====================================================================

-- ---------------------------------------------------------------------
-- Test users (one per role, plus one inactive account)
-- ---------------------------------------------------------------------
INSERT INTO app_users (username, full_name, role_id, is_active)
SELECT 'admin1', 'Admin One', r.role_id, 'Y' FROM roles r
 WHERE r.role_name = 'ADMIN'
   AND NOT EXISTS (SELECT 1 FROM app_users u WHERE u.username = 'admin1');

INSERT INTO app_users (username, full_name, role_id, is_active)
SELECT 'analyst1', 'Analyst One', r.role_id, 'Y' FROM roles r
 WHERE r.role_name = 'ANALYST'
   AND NOT EXISTS (SELECT 1 FROM app_users u WHERE u.username = 'analyst1');

INSERT INTO app_users (username, full_name, role_id, is_active)
SELECT 'pharm1', 'Pharmacist One', r.role_id, 'Y' FROM roles r
 WHERE r.role_name = 'PHARMACIST'
   AND NOT EXISTS (SELECT 1 FROM app_users u WHERE u.username = 'pharm1');

INSERT INTO app_users (username, full_name, role_id, is_active)
SELECT 'old_pharm', 'Former Pharmacist', r.role_id, 'N' FROM roles r
 WHERE r.role_name = 'PHARMACIST'
   AND NOT EXISTS (SELECT 1 FROM app_users u WHERE u.username = 'old_pharm');

COMMIT;

-- ---------------------------------------------------------------------
-- PKG_SECURITY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_security AS
  e_user_not_found EXCEPTION;
  e_user_inactive  EXCEPTION;
  e_not_allowed    EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_user_not_found, -20001);
  PRAGMA EXCEPTION_INIT(e_user_inactive,  -20002);
  PRAGMA EXCEPTION_INIT(e_not_allowed,    -20003);

  -- p_allowed_roles example: 'ADMIN,ANALYST'
  PROCEDURE check_access(p_username IN VARCHAR2, p_allowed_roles IN VARCHAR2);
  FUNCTION app_user RETURN VARCHAR2;
  FUNCTION get_user_id(p_username IN VARCHAR2) RETURN NUMBER;
  PROCEDURE clear_user;
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_user VARCHAR2(50);

  -- writes the refused attempt to audit_log even if the caller rolls back
  PROCEDURE log_denied(p_user IN VARCHAR2, p_reason IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (table_name, record_id, action, new_value, changed_by)
    VALUES ('ACCESS', NULL, 'DENIED', SUBSTR(p_reason, 1, 4000), SUBSTR(p_user, 1, 50));
    COMMIT;
  END log_denied;

  PROCEDURE check_access(p_username IN VARCHAR2, p_allowed_roles IN VARCHAR2) IS
    l_role   VARCHAR2(30);
    l_active VARCHAR2(1);
    l_msg    VARCHAR2(400);
  BEGIN
    g_user := NULL;

    BEGIN
      SELECT r.role_name, u.is_active
        INTO l_role, l_active
        FROM app_users u
        JOIN roles r ON r.role_id = u.role_id
       WHERE UPPER(u.username) = UPPER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        l_msg := 'Access denied: user ''' || p_username || ''' does not exist.';
        log_denied(p_username, l_msg);
        RAISE_APPLICATION_ERROR(-20001, l_msg);
    END;

    IF l_active <> 'Y' THEN
      l_msg := 'Access denied: account ''' || p_username || ''' is inactive.';
      log_denied(p_username, l_msg);
      RAISE_APPLICATION_ERROR(-20002, l_msg);
    END IF;

    IF INSTR(',' || UPPER(p_allowed_roles) || ',', ',' || l_role || ',') = 0 THEN
      l_msg := 'Access denied: role ' || l_role || ' cannot do this action. Allowed roles: '
               || p_allowed_roles || '.';
      log_denied(p_username, l_msg);
      RAISE_APPLICATION_ERROR(-20003, l_msg);
    END IF;

    g_user := UPPER(TRIM(p_username));
  END check_access;

  FUNCTION app_user RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(g_user, SYS_CONTEXT('USERENV', 'SESSION_USER'));
  END app_user;

  FUNCTION get_user_id(p_username IN VARCHAR2) RETURN NUMBER IS
    l_id NUMBER;
  BEGIN
    SELECT user_id INTO l_id FROM app_users
     WHERE UPPER(username) = UPPER(TRIM(p_username));
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END get_user_id;

  PROCEDURE clear_user IS
  BEGIN
    g_user := NULL;
  END clear_user;

END pkg_security;
/

-- ---------------------------------------------------------------------
-- PKG_USERS  (ADMIN only)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_users AS
  PROCEDURE add_user(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                     p_full_name IN VARCHAR2, p_role IN VARCHAR2);
  PROCEDURE set_active(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                       p_active IN VARCHAR2);
  PROCEDURE list_users(p_admin IN VARCHAR2);
END pkg_users;
/

CREATE OR REPLACE PACKAGE BODY pkg_users AS

  PROCEDURE add_user(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                     p_full_name IN VARCHAR2, p_role IN VARCHAR2) IS
    l_role_id NUMBER;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    IF TRIM(p_username) IS NULL OR TRIM(p_full_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20009, 'Username and full name are required.');
    END IF;

    BEGIN
      SELECT role_id INTO l_role_id FROM roles
       WHERE role_name = UPPER(TRIM(p_role));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004,
          'Unknown role ''' || p_role || '''. Use ADMIN, ANALYST or PHARMACIST.');
    END;

    BEGIN
      INSERT INTO app_users (username, full_name, role_id, is_active)
      VALUES (LOWER(TRIM(p_username)), TRIM(p_full_name), l_role_id, 'Y');
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20005,
          'Username ''' || p_username || ''' already exists.');
    END;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(TRIM(p_username)) || ' created with role '
                         || UPPER(TRIM(p_role)) || '.');
  END add_user;

  PROCEDURE set_active(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                       p_active IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    IF p_active IS NULL OR UPPER(p_active) NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20006, 'Active flag must be Y or N.');
    END IF;

    IF UPPER(TRIM(p_admin)) = UPPER(TRIM(p_username)) AND UPPER(p_active) = 'N' THEN
      RAISE_APPLICATION_ERROR(-20008, 'An admin cannot deactivate their own account.');
    END IF;

    UPDATE app_users
       SET is_active = UPPER(p_active)
     WHERE UPPER(username) = UPPER(TRIM(p_username));

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20007, 'User not found: ' || p_username);
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_username || ' active flag set to '
                         || UPPER(p_active) || '.');
  END set_active;

  PROCEDURE list_users(p_admin IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');
    DBMS_OUTPUT.PUT_LINE(RPAD('USERNAME', 14) || RPAD('ROLE', 14) || 'ACTIVE');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 34, '-'));
    FOR x IN (SELECT u.username, r.role_name, u.is_active
                FROM app_users u JOIN roles r ON r.role_id = u.role_id
               ORDER BY u.user_id) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(x.username, 14) || RPAD(x.role_name, 14) || x.is_active);
    END LOOP;
  END list_users;

END pkg_users;
/

-- ---------------------------------------------------------------------
-- PKG_SUPPLY  (shipment actions and business rules)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_supply AS
  e_bad_price     EXCEPTION;
  e_bad_quantity  EXCEPTION;
  e_bad_mode      EXCEPTION;
  e_bad_status    EXCEPTION;
  e_price_ceiling EXCEPTION;
  e_not_found     EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bad_price,     -20010);
  PRAGMA EXCEPTION_INIT(e_bad_quantity,  -20011);
  PRAGMA EXCEPTION_INIT(e_bad_mode,      -20012);
  PRAGMA EXCEPTION_INIT(e_bad_status,    -20013);
  PRAGMA EXCEPTION_INIT(e_price_ceiling, -20014);
  PRAGMA EXCEPTION_INIT(e_not_found,     -20015);

  PROCEDURE add_shipment(p_username IN VARCHAR2, p_country_id IN NUMBER,
                         p_vendor_id IN NUMBER, p_product_id IN NUMBER,
                         p_mode IN VARCHAR2, p_scheduled IN DATE,
                         p_quantity IN NUMBER, p_unit_price IN NUMBER);
  PROCEDURE record_delivery(p_username IN VARCHAR2, p_shipment_id IN NUMBER,
                            p_delivered IN DATE);
  PROCEDURE set_status(p_username IN VARCHAR2, p_shipment_id IN NUMBER,
                       p_status IN VARCHAR2);
  PROCEDURE view_alerts(p_username IN VARCHAR2);
  PROCEDURE resolve_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER);
END pkg_supply;
/

CREATE OR REPLACE PACKAGE BODY pkg_supply AS

  PROCEDURE add_shipment(p_username IN VARCHAR2, p_country_id IN NUMBER,
                         p_vendor_id IN NUMBER, p_product_id IN NUMBER,
                         p_mode IN VARCHAR2, p_scheduled IN DATE,
                         p_quantity IN NUMBER, p_unit_price IN NUMBER) IS
    l_n     NUMBER;
    l_avg   NUMBER;
    l_id    NUMBER;
    l_uid   NUMBER;
  BEGIN
    -- who may do this: ADMIN and ANALYST only
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    -- rule: unit price must be greater than zero
    IF p_unit_price IS NULL OR p_unit_price <= 0 THEN
      RAISE_APPLICATION_ERROR(-20010, 'Unit price must be greater than 0.');
    END IF;

    -- rule: quantity must be a positive whole number
    IF p_quantity IS NULL OR p_quantity <= 0 OR p_quantity <> TRUNC(p_quantity) THEN
      RAISE_APPLICATION_ERROR(-20011, 'Quantity must be a positive whole number.');
    END IF;

    -- rule: shipment mode must be one of the four allowed values
    IF p_mode IS NOT NULL AND p_mode NOT IN ('Air', 'Air Charter', 'Ocean', 'Truck') THEN
      RAISE_APPLICATION_ERROR(-20012,
        'Shipment mode must be Air, Air Charter, Ocean or Truck.');
    END IF;

    IF p_scheduled IS NULL THEN
      RAISE_APPLICATION_ERROR(-20019, 'Scheduled delivery date is required.');
    END IF;

    -- the country, vendor and product must exist
    SELECT COUNT(*) INTO l_n FROM countries WHERE country_id = p_country_id;
    IF l_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20015, 'Country id ' || p_country_id || ' not found.');
    END IF;
    SELECT COUNT(*) INTO l_n FROM vendors WHERE vendor_id = p_vendor_id;
    IF l_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20015, 'Vendor id ' || p_vendor_id || ' not found.');
    END IF;
    SELECT COUNT(*) INTO l_n FROM products WHERE product_id = p_product_id;
    IF l_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20015, 'Product id ' || p_product_id || ' not found.');
    END IF;

    -- rule: price ceiling - not more than 10 times the product average
    SELECT AVG(unit_price), COUNT(*) INTO l_avg, l_n
      FROM shipments WHERE product_id = p_product_id;
    IF l_n >= 4 AND p_unit_price > 10 * l_avg THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Price ceiling: unit price ' || p_unit_price ||
        ' is more than 10 times the product average (' || ROUND(l_avg, 4) || ').');
    END IF;

    SELECT NVL(MAX(shipment_id), 0) + 1 INTO l_id FROM shipments;
    l_uid := pkg_security.get_user_id(p_username);

    -- status and delay are filled in by the trigger TRG_SHIP_STATUS
    INSERT INTO shipments (shipment_id, country_id, vendor_id, product_id,
                           shipment_mode, scheduled_date, quantity, unit_price,
                           created_by, created_at)
    VALUES (l_id, p_country_id, p_vendor_id, p_product_id,
            p_mode, p_scheduled, p_quantity, p_unit_price,
            l_uid, SYSDATE);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Shipment ' || l_id || ' added by ' ||
                         UPPER(TRIM(p_username)) || '.');
  END add_shipment;

  PROCEDURE record_delivery(p_username IN VARCHAR2, p_shipment_id IN NUMBER,
                            p_delivered IN DATE) IS
    l_status VARCHAR2(10);
    l_delay  NUMBER;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    IF p_delivered IS NULL OR p_delivered > SYSDATE THEN
      RAISE_APPLICATION_ERROR(-20017,
        'Delivered date is required and cannot be in the future.');
    END IF;

    UPDATE shipments SET delivered_date = p_delivered
     WHERE shipment_id = p_shipment_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20016, 'Shipment ' || p_shipment_id || ' not found.');
    END IF;

    SELECT status, delay_days INTO l_status, l_delay
      FROM shipments WHERE shipment_id = p_shipment_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Shipment ' || p_shipment_id || ' is now ' || l_status ||
                         ' (delay days: ' || NVL(TO_CHAR(l_delay), '0') || ').');
  END record_delivery;

  PROCEDURE set_status(p_username IN VARCHAR2, p_shipment_id IN NUMBER,
                       p_status IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    -- rule: status must be one of three values
    IF p_status IS NULL OR UPPER(p_status) NOT IN ('PENDING', 'DELIVERED', 'DELAYED') THEN
      RAISE_APPLICATION_ERROR(-20013,
        'Status must be PENDING, DELIVERED or DELAYED.');
    END IF;

    UPDATE shipments SET status = UPPER(p_status)
     WHERE shipment_id = p_shipment_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20016, 'Shipment ' || p_shipment_id || ' not found.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Shipment ' || p_shipment_id || ' status set to ' ||
                         UPPER(p_status) || '.');
  END set_status;

  PROCEDURE view_alerts(p_username IN VARCHAR2) IS
    l_count NUMBER := 0;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');
    DBMS_OUTPUT.PUT_LINE('===== OPEN ALERTS (latest 20) =====');
    FOR a IN (SELECT alert_id, alert_type, severity, message
                FROM alerts
               WHERE status = 'OPEN'
               ORDER BY alert_id DESC
               FETCH FIRST 20 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('#' || a.alert_id || ' [' || a.severity || '] ' ||
                           a.alert_type || ': ' || a.message);
      l_count := l_count + 1;
    END LOOP;
    IF l_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No open alerts.');
    END IF;
  END view_alerts;

  PROCEDURE resolve_alert(p_username IN VARCHAR2, p_alert_id IN NUMBER) IS
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    UPDATE alerts
       SET status = 'RESOLVED',
           resolved_by = pkg_security.get_user_id(p_username)
     WHERE alert_id = p_alert_id AND status = 'OPEN';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20018,
        'Open alert ' || p_alert_id || ' not found.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' resolved.');
  END resolve_alert;

END pkg_supply;
/

