-- =====================================================================
-- 05_demo_tests.sql  - run with F5 (Run Script) as PHARMA
-- Open View > DBMS Output first. Each block shows one rule or role check.
-- Blocks that print "ERROR:" are SUPPOSED to fail - that is the proof.
-- =====================================================================
SET SERVEROUTPUT ON

-- ---- 1. ROLE CHECKS ----------------------------------------------------
PROMPT === 1a. PHARMACIST tries to add a shipment (not allowed) ===
BEGIN
  pkg_supply.add_shipment('pharm1', 1, 1, 1, 'Air', SYSDATE, 100, 1.5);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 1b. Inactive account tries to view alerts ===
BEGIN
  pkg_supply.view_alerts('old_pharm');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 1c. Unknown user ===
BEGIN
  pkg_supply.view_alerts('nobody');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 1d. ADMIN adds a user, then deactivates it ===
BEGIN
  pkg_users.add_user('admin1', 'newuser1', 'New User', 'PHARMACIST');
  pkg_users.set_active('admin1', 'newuser1', 'N');
  pkg_users.list_users('admin1');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 1e. ANALYST tries to add a user (not allowed) ===
BEGIN
  pkg_users.add_user('analyst1', 'hacker', 'Hacker', 'ADMIN');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

-- ---- 2. BUSINESS RULES ---------------------------------------------------
PROMPT === 2. Business rules (each must fail with a clear message) ===
DECLARE
  l_c NUMBER; l_v NUMBER; l_p NUMBER; l_avg NUMBER;

  PROCEDURE try(p_label VARCHAR2, p_mode VARCHAR2, p_qty NUMBER, p_price NUMBER) IS
  BEGIN
    pkg_supply.add_shipment('analyst1', l_c, l_v, l_p, p_mode, TRUNC(SYSDATE), p_qty, p_price);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(p_label || ' -> ERROR: ' || SQLERRM);
  END try;
BEGIN
  SELECT MIN(country_id) INTO l_c FROM countries;
  SELECT MIN(vendor_id)  INTO l_v FROM vendors;
  SELECT product_id INTO l_p FROM
    (SELECT product_id FROM shipments GROUP BY product_id ORDER BY COUNT(*) DESC)
   WHERE ROWNUM = 1;
  SELECT AVG(unit_price) INTO l_avg FROM shipments WHERE product_id = l_p;

  try('Price = 0   ', 'Air', 100, 0);
  try('Quantity -5 ', 'Air', -5, 1.5);
  try('Mode Boat   ', 'Boat', 100, 1.5);
  try('Price x20   ', 'Air', 100, ROUND(l_avg * 20, 4));
END;
/

-- ---- 3. VALID ACTIONS AND TRIGGERS ----------------------------------------
PROMPT === 3a. ANALYST adds a valid shipment priced at 2x the product average ===
PROMPT     (allowed, but TRG_SHIP_PRICE_ALERT should create an alert)
DECLARE
  l_c NUMBER; l_v NUMBER; l_p NUMBER; l_avg NUMBER;
BEGIN
  SELECT MIN(country_id) INTO l_c FROM countries;
  SELECT MIN(vendor_id)  INTO l_v FROM vendors;
  SELECT product_id INTO l_p FROM
    (SELECT product_id FROM shipments GROUP BY product_id ORDER BY COUNT(*) DESC)
   WHERE ROWNUM = 1;
  SELECT AVG(unit_price) INTO l_avg FROM shipments WHERE product_id = l_p;

  pkg_supply.add_shipment('analyst1', l_c, l_v, l_p, 'Air',
                          TRUNC(SYSDATE) - 90, 500, ROUND(l_avg * 2, 4));
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 3b. Record the delivery 80 days late (status + delay alert triggers) ===
DECLARE
  l_id NUMBER;
BEGIN
  SELECT MAX(shipment_id) INTO l_id FROM shipments;
  pkg_supply.record_delivery('analyst1', l_id, TRUNC(SYSDATE) - 10);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 3c. Delivery date in the future (blocked) ===
DECLARE
  l_id NUMBER;
BEGIN
  SELECT MAX(shipment_id) INTO l_id FROM shipments;
  pkg_supply.record_delivery('analyst1', l_id, SYSDATE + 30);
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 3d. Invalid status (blocked) ===
DECLARE
  l_id NUMBER;
BEGIN
  SELECT MAX(shipment_id) INTO l_id FROM shipments;
  pkg_supply.set_status('analyst1', l_id, 'LOST');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

PROMPT === 3e. PHARMACIST can READ the alerts ===
BEGIN
  pkg_supply.view_alerts('pharm1');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

-- ---- 4. HISTORY ---------------------------------------------------------------
PROMPT === 4. History: the last 15 entries in audit_log ===
SELECT audit_id, table_name, record_id, action, changed_by,
       SUBSTR(new_value, 1, 60) AS new_value
FROM audit_log
ORDER BY audit_id DESC
FETCH FIRST 15 ROWS ONLY;
