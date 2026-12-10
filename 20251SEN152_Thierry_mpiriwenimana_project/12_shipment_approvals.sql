-- =====================================================================
--
-- Stage 2 of the web dashboard: an ANALYST no longer writes a shipment
-- directly. They send a REQUEST. An ADMIN approves or rejects it.
--   PENDING  -> the admin still has to decide
--   APPROVED -> pkg_supply.add_shipment was called, a shipment exists
--   REJECTED -> the admin refused it (a reason is required)
--
-- Run this file AFTER 13_auth_and_web.sql.
-- It works if you are logged in as PHARMA, or as SYSTEM (the first
-- statement points unqualified names at the PHARMA schema).
--
-- New error codes:
--   -20060 request not found
--   -20061 request already approved or rejected
--   -20062 rejection reason is required
--   -20063 you already have an identical pending request
--
-- Style: same as the other files - idempotent (safe to run twice).
-- =====================================================================

ALTER SESSION SET CURRENT_SCHEMA = PHARMA;

-- ---------------------------------------------------------------------
-- 1. The table that holds the requests.
--    Column names follow SHIPMENTS so the two are easy to compare.
-- ---------------------------------------------------------------------
DECLARE
  l_exists NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_exists
    FROM all_tables
   WHERE owner = 'PHARMA' AND table_name = 'SHIPMENT_REQUESTS';

  IF l_exists = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE shipment_requests (
        request_id     NUMBER            NOT NULL,
        requested_by   NUMBER            NOT NULL,
        country_id     NUMBER            NOT NULL,
        vendor_id      NUMBER            NOT NULL,
        product_id     NUMBER            NOT NULL,
        shipment_mode  VARCHAR2(20),
        scheduled_date DATE              NOT NULL,
        quantity       NUMBER            NOT NULL,
        unit_price     NUMBER            NOT NULL,
        status         VARCHAR2(10)      DEFAULT 'PENDING' NOT NULL,
        reject_reason  VARCHAR2(400),
        shipment_id    NUMBER,
        requested_at   DATE              DEFAULT SYSDATE NOT NULL,
        reviewed_by    NUMBER,
        reviewed_at    DATE,
        CONSTRAINT pk_shipment_requests PRIMARY KEY (request_id),
        CONSTRAINT fk_req_user      FOREIGN KEY (requested_by) REFERENCES app_users (user_id),
        CONSTRAINT fk_req_country   FOREIGN KEY (country_id)   REFERENCES countries (country_id),
        CONSTRAINT fk_req_vendor    FOREIGN KEY (vendor_id)    REFERENCES vendors (vendor_id),
        CONSTRAINT fk_req_product   FOREIGN KEY (product_id)   REFERENCES products (product_id),
        CONSTRAINT fk_req_reviewer  FOREIGN KEY (reviewed_by)  REFERENCES app_users (user_id),
        CONSTRAINT fk_req_shipment  FOREIGN KEY (shipment_id)  REFERENCES shipments (shipment_id),
        CONSTRAINT ck_req_status    CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
        CONSTRAINT ck_req_mode      CHECK (shipment_mode IS NULL
                                           OR shipment_mode IN ('Air', 'Air Charter', 'Ocean', 'Truck')),
        CONSTRAINT ck_req_qty       CHECK (quantity > 0),
        CONSTRAINT ck_req_price     CHECK (unit_price > 0)
      )
    ]';
    DBMS_OUTPUT.PUT_LINE('Table SHIPMENT_REQUESTS created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table SHIPMENT_REQUESTS already exists.');
  END IF;
END;
/

COMMENT ON TABLE  shipment_requests IS 'Shipments an ANALYST asked to add; an ADMIN approves or rejects them.';
COMMENT ON COLUMN shipment_requests.status IS 'PENDING, APPROVED or REJECTED.';
COMMENT ON COLUMN shipment_requests.reject_reason IS 'Why the admin refused the request (required for REJECTED).';
COMMENT ON COLUMN shipment_requests.shipment_id IS 'The SHIPMENTS row created when the request was approved.';

-- ---------------------------------------------------------------------
-- 2. A sequence for the request number (no MAX+1 race between analysts).
-- ---------------------------------------------------------------------
DECLARE
  l_exists NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_exists
    FROM all_sequences
   WHERE sequence_owner = 'PHARMA' AND sequence_name = 'SEQ_SHIPMENT_REQUESTS';

  IF l_exists = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_shipment_requests START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Sequence SEQ_SHIPMENT_REQUESTS created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence SEQ_SHIPMENT_REQUESTS already exists.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 3. Audit trigger: every request and every decision is written to
--    AUDIT_LOG with the application user. Actions are INSERT / UPDATE
--    because CK_AUDIT_ACTION only allows INSERT, UPDATE, DELETE, DENIED.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_requests_audit
AFTER INSERT OR UPDATE OF status ON shipment_requests
FOR EACH ROW
DECLARE
  l_action VARCHAR2(10);
  l_old    VARCHAR2(4000);
  l_new    VARCHAR2(4000);
BEGIN
  IF INSERTING THEN
    l_action := 'INSERT';
    l_new    := 'status=PENDING; requested_by=' || :NEW.requested_by ||
                '; quantity=' || :NEW.quantity || '; unit_price=' || :NEW.unit_price;
  ELSE
    l_action := 'UPDATE';
    l_old    := 'status=' || :OLD.status;
    l_new    := 'status=' || :NEW.status;
    IF :NEW.reviewed_by IS NOT NULL THEN
      l_new := l_new || '; reviewed_by=' || :NEW.reviewed_by;
    END IF;
    IF :NEW.reject_reason IS NOT NULL THEN
      l_new := l_new || '; reason=' || :NEW.reject_reason;
    END IF;
    IF :NEW.shipment_id IS NOT NULL THEN
      l_new := l_new || '; shipment_id=' || :NEW.shipment_id;
    END IF;
  END IF;

  INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by)
  VALUES ('SHIPMENT_REQUESTS', TO_CHAR(:NEW.request_id), l_action,
          l_old, l_new, pkg_security.app_user);
END trg_requests_audit;
/

SHOW ERRORS TRIGGER trg_requests_audit

-- ---------------------------------------------------------------------
-- 4. PKG_APPROVALS
--    request_shipment : ANALYST sends a request (basic checks first)
--    approve_request  : ADMIN, re-checks every rule through the existing
--                       pkg_supply.add_shipment, then marks APPROVED
--    reject_request   : ADMIN, needs a reason, marks REJECTED
--    my_requests      : the ANALYST sees only their own rows
--    pending_requests : ADMIN, the work list
--    all_requests     : ADMIN, full history with an optional status filter
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_approvals AS

  PROCEDURE request_shipment(p_username   IN VARCHAR2,
                             p_country_id IN NUMBER,
                             p_vendor_id  IN NUMBER,
                             p_product_id IN NUMBER,
                             p_mode       IN VARCHAR2,
                             p_scheduled  IN DATE,
                             p_quantity   IN NUMBER,
                             p_unit_price IN NUMBER);

  PROCEDURE approve_request(p_admin      IN VARCHAR2,
                            p_request_id IN NUMBER);

  PROCEDURE reject_request(p_admin      IN VARCHAR2,
                           p_request_id IN NUMBER,
                           p_reason     IN VARCHAR2);

  FUNCTION my_requests(p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION pending_requests(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR;

  FUNCTION all_requests(p_admin  IN VARCHAR2,
                        p_status IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR;

END pkg_approvals;
/

CREATE OR REPLACE PACKAGE BODY pkg_approvals AS

  -- -------------------------------------------------------------------
  -- ANALYST: send a request. The same simple rules as add_shipment are
  -- checked here so the analyst gets an answer immediately. The full
  -- rule set runs again when the admin approves.
  -- -------------------------------------------------------------------
  PROCEDURE request_shipment(p_username   IN VARCHAR2,
                             p_country_id IN NUMBER,
                             p_vendor_id  IN NUMBER,
                             p_product_id IN NUMBER,
                             p_mode       IN VARCHAR2,
                             p_scheduled  IN DATE,
                             p_quantity   IN NUMBER,
                             p_unit_price IN NUMBER) IS
    l_n        NUMBER;
    l_uid      NUMBER;
    l_dupes    NUMBER;
  BEGIN
    -- only an ANALYST may ask; an ADMIN adds directly
    pkg_security.check_access(p_username, 'ANALYST');

    IF p_unit_price IS NULL OR p_unit_price <= 0 THEN
      RAISE_APPLICATION_ERROR(-20010, 'Unit price must be greater than 0.');
    END IF;

    IF p_quantity IS NULL OR p_quantity <= 0 OR p_quantity <> TRUNC(p_quantity) THEN
      RAISE_APPLICATION_ERROR(-20011, 'Quantity must be a positive whole number.');
    END IF;

    IF p_mode IS NOT NULL AND p_mode NOT IN ('Air', 'Air Charter', 'Ocean', 'Truck') THEN
      RAISE_APPLICATION_ERROR(-20012,
        'Shipment mode must be Air, Air Charter, Ocean or Truck.');
    END IF;

    IF p_scheduled IS NULL THEN
      RAISE_APPLICATION_ERROR(-20019, 'Scheduled delivery date is required.');
    END IF;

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

    l_uid := pkg_security.get_user_id(p_username);

    -- do not send the exact same request twice by accident
    SELECT COUNT(*) INTO l_dupes
      FROM shipment_requests
     WHERE requested_by   = l_uid
       AND country_id     = p_country_id
       AND vendor_id      = p_vendor_id
       AND product_id     = p_product_id
       AND quantity       = p_quantity
       AND unit_price     = p_unit_price
       AND NVL(shipment_mode, '~') = NVL(p_mode, '~')
       AND scheduled_date = p_scheduled
       AND status         = 'PENDING';

    IF l_dupes > 0 THEN
      RAISE_APPLICATION_ERROR(-20063,
        'You already have an identical request waiting for approval.');
    END IF;

    INSERT INTO shipment_requests (request_id, requested_by, country_id, vendor_id,
                                   product_id, shipment_mode, scheduled_date,
                                   quantity, unit_price, status, requested_at)
    VALUES (seq_shipment_requests.NEXTVAL, l_uid, p_country_id, p_vendor_id,
            p_product_id, p_mode, p_scheduled, p_quantity, p_unit_price,
            'PENDING', SYSDATE);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Request sent to the admin by ' || UPPER(TRIM(p_username)) || '.');
  END request_shipment;

  -- -------------------------------------------------------------------
  -- ADMIN: approve. The request row is updated first, then the existing
  -- pkg_supply.add_shipment validates and inserts. That procedure ends
  -- with COMMIT, so the request update and the new shipment are saved
  -- together. If add_shipment raises an error, we roll back and the
  -- request stays PENDING.
  --
  -- The shipment link is written AFTER the insert, because the foreign
  -- key FK_REQ_SHIPMENT must point at a row that already exists.
  -- -------------------------------------------------------------------
  PROCEDURE approve_request(p_admin      IN VARCHAR2,
                            p_request_id IN NUMBER) IS
    l_req         shipment_requests%ROWTYPE;
    l_shipment_id NUMBER;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    BEGIN
      SELECT * INTO l_req
        FROM shipment_requests
       WHERE request_id = p_request_id
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20060,
          'Request ' || p_request_id || ' not found.');
    END;

    IF l_req.status <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20061,
        'Request ' || p_request_id || ' is already ' || l_req.status || '.');
    END IF;

    -- the next shipment number (add_shipment picks MAX + 1 as well)
    SELECT NVL(MAX(shipment_id), 0) + 1 INTO l_shipment_id FROM shipments;

    UPDATE shipment_requests
       SET status      = 'APPROVED',
           reviewed_by = pkg_security.get_user_id(p_admin),
           reviewed_at = SYSDATE
     WHERE request_id = p_request_id;

    -- real business rules (price ceiling, ids, mode, date...) live here;
    -- this call inserts the shipment and COMMITs both changes together
    pkg_supply.add_shipment(p_admin, l_req.country_id, l_req.vendor_id,
                            l_req.product_id, l_req.shipment_mode,
                            l_req.scheduled_date, l_req.quantity,
                            l_req.unit_price);

    -- now the shipment exists, so the foreign key accepts the link
    UPDATE shipment_requests
       SET shipment_id = l_shipment_id
     WHERE request_id = p_request_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Request ' || p_request_id || ' approved: shipment ' ||
                         l_shipment_id || ' created.');
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END approve_request;

  -- -------------------------------------------------------------------
  -- ADMIN: reject. A reason is required, so the analyst knows why.
  -- -------------------------------------------------------------------
  PROCEDURE reject_request(p_admin      IN VARCHAR2,
                           p_request_id IN NUMBER,
                           p_reason     IN VARCHAR2) IS
    l_n NUMBER;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20062, 'A reason is required to reject a request.');
    END IF;

    UPDATE shipment_requests
       SET status        = 'REJECTED',
           reject_reason = SUBSTR(TRIM(p_reason), 1, 400),
           reviewed_by   = pkg_security.get_user_id(p_admin),
           reviewed_at   = SYSDATE
     WHERE request_id = p_request_id
       AND status      = 'PENDING';

    IF SQL%ROWCOUNT = 0 THEN
      SELECT COUNT(*) INTO l_n FROM shipment_requests WHERE request_id = p_request_id;
      IF l_n = 0 THEN
        RAISE_APPLICATION_ERROR(-20060, 'Request ' || p_request_id || ' not found.');
      ELSE
        RAISE_APPLICATION_ERROR(-20061,
          'Request ' || p_request_id || ' is already approved or rejected.');
      END IF;
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Request ' || p_request_id || ' rejected.');
  END reject_request;

  -- -------------------------------------------------------------------
  -- ANALYST: own requests (all statuses) so they can follow the decision
  -- -------------------------------------------------------------------
  FUNCTION my_requests(p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');

    OPEN l_ref FOR
      SELECT r.request_id,
             c.country_name,
             v.vendor_name,
             p.item_description,
             p.group_code,
             r.shipment_mode,
             r.scheduled_date,
             r.quantity,
             r.unit_price,
             r.status,
             r.reject_reason,
             u.username    AS requested_by,
             r.requested_at,
             a.username    AS reviewed_by,
             r.reviewed_at,
             r.shipment_id
        FROM shipment_requests r
        JOIN countries c  ON c.country_id = r.country_id
        JOIN vendors   v  ON v.vendor_id  = r.vendor_id
        JOIN products  p  ON p.product_id = r.product_id
        JOIN app_users u  ON u.user_id    = r.requested_by
   LEFT JOIN app_users a  ON a.user_id    = r.reviewed_by
       WHERE UPPER(u.username) = UPPER(TRIM(p_username))
       ORDER BY r.request_id DESC;

    RETURN l_ref;
  END my_requests;

  -- -------------------------------------------------------------------
  -- ADMIN: only PENDING requests, oldest first
  -- -------------------------------------------------------------------
  FUNCTION pending_requests(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    OPEN l_ref FOR
      SELECT r.request_id,
             c.country_name,
             v.vendor_name,
             p.item_description,
             p.group_code,
             r.shipment_mode,
             r.scheduled_date,
             r.quantity,
             r.unit_price,
             u.username AS requested_by,
             r.requested_at
        FROM shipment_requests r
        JOIN countries c ON c.country_id = r.country_id
        JOIN vendors   v ON v.vendor_id  = r.vendor_id
        JOIN products  p ON p.product_id = r.product_id
        JOIN app_users u ON u.user_id    = r.requested_by
       WHERE r.status = 'PENDING'
       ORDER BY r.request_id;

    RETURN l_ref;
  END pending_requests;

  -- -------------------------------------------------------------------
  -- ADMIN: full history, newest first, optional status filter
  -- -------------------------------------------------------------------
  FUNCTION all_requests(p_admin  IN VARCHAR2,
                        p_status IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR IS
    l_ref SYS_REFCURSOR;
  BEGIN
    pkg_security.check_access(p_admin, 'ADMIN');

    OPEN l_ref FOR
      SELECT r.request_id,
             c.country_name,
             v.vendor_name,
             p.item_description,
             r.shipment_mode,
             r.scheduled_date,
             r.quantity,
             r.unit_price,
             r.status,
             r.reject_reason,
             u.username AS requested_by,
             r.requested_at,
             a.username AS reviewed_by,
             r.reviewed_at,
             r.shipment_id
        FROM shipment_requests r
        JOIN countries c ON c.country_id = r.country_id
        JOIN vendors   v ON v.vendor_id  = r.vendor_id
        JOIN products  p ON p.product_id = r.product_id
        JOIN app_users u ON u.user_id    = r.requested_by
   LEFT JOIN app_users a ON a.user_id    = r.reviewed_by
       WHERE p_status IS NULL OR r.status = UPPER(p_status)
       ORDER BY r.request_id DESC
       FETCH FIRST 200 ROWS ONLY;

    RETURN l_ref;
  END all_requests;

END pkg_approvals;
/

SHOW ERRORS PACKAGE BODY pkg_approvals

-- ---------------------------------------------------------------------
-- 5. Grant EXECUTE to the website user (same pattern as file 13).
-- ---------------------------------------------------------------------
DECLARE
  l_exists NUMBER;
BEGIN
  SELECT COUNT(*) INTO l_exists FROM all_users WHERE username = 'PHARMA_WEB';

  IF l_exists = 0 THEN
    DBMS_OUTPUT.PUT_LINE('WARNING: user PHARMA_WEB does not exist - run PART 0 as SYSTEM first.');
  ELSE
    EXECUTE IMMEDIATE 'GRANT EXECUTE ON pharma.pkg_approvals TO pharma_web';
    DBMS_OUTPUT.PUT_LINE('EXECUTE granted on pkg_approvals to PHARMA_WEB.');
  END IF;
END;
/
---------------------------------------------------------------
