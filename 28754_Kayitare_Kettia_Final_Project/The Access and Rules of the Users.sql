-- 1. who can do what
CREATE TABLE role_permissions (
  role_id      NUMBER NOT NULL,
  action_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_role_permissions PRIMARY KEY (role_id, action_name),
  CONSTRAINT fk_rp_role FOREIGN KEY (role_id) REFERENCES roles (role_id)
);

INSERT INTO role_permissions SELECT role_id, 'PLACE_ORDER'        FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO role_permissions SELECT role_id, 'PAY_ORDER'          FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO role_permissions SELECT role_id, 'CANCEL_ORDER'       FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO role_permissions SELECT role_id, 'VIEW_MY_ORDERS'     FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO role_permissions SELECT role_id, 'MANAGE_STOCK'       FROM roles WHERE role_name = 'SELLER';
INSERT INTO role_permissions SELECT role_id, 'SHIP_ORDER'         FROM roles WHERE role_name = 'SELLER';
INSERT INTO role_permissions SELECT role_id, 'VIEW_SELLER_ORDERS' FROM roles WHERE role_name = 'SELLER';
INSERT INTO role_permissions SELECT role_id, 'VIEW_ALL_ORDERS'    FROM roles WHERE role_name = 'AUDITOR';
INSERT INTO role_permissions SELECT role_id, 'VIEW_ALERTS'        FROM roles WHERE role_name = 'AUDITOR';
INSERT INTO role_permissions SELECT role_id, 'VIEW_AUDIT_LOG'     FROM roles WHERE role_name = 'AUDITOR';
INSERT INTO role_permissions SELECT role_id, 'MANAGE_USERS'       FROM roles WHERE role_name = 'AUDITOR';

-- 2. sample users (one inactive, to prove the block)
INSERT INTO users (username, role_id, is_active) SELECT 'alice_customer', role_id, 'Y' FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO users (username, role_id, is_active) SELECT 'bob_seller',     role_id, 'Y' FROM roles WHERE role_name = 'SELLER';
INSERT INTO users (username, role_id, is_active) SELECT 'carol_auditor',  role_id, 'Y' FROM roles WHERE role_name = 'AUDITOR';
INSERT INTO users (username, role_id, is_active) SELECT 'dan_inactive',   role_id, 'N' FROM roles WHERE role_name = 'CUSTOMER';

-- 3. link two users to real data
UPDATE customers SET user_id = (SELECT user_id FROM users WHERE username = 'alice_customer')
WHERE customer_id = (SELECT MIN(customer_id) FROM customers);
UPDATE sellers SET user_id = (SELECT user_id FROM users WHERE username = 'bob_seller')
WHERE seller_id = (SELECT MIN(seller_id) FROM sellers);

-- 4. the access check function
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

COMMIT;