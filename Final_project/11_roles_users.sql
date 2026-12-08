/* Task 11: Set up roles, permissions and test users.
   I add a customer link to app_users, so a customer account can see
   only its own invoices, and a role_permissions table that lists
   which actions each role may do. I then insert my four roles, their
   permissions, and a few test users, including one inactive account,
   so I can later show an inactive user and a wrong role being
   stopped. */

ALTER TABLE app_users ADD customer_id NUMBER(10);
ALTER TABLE app_users ADD CONSTRAINT fk_users_customer
  FOREIGN KEY (customer_id) REFERENCES customers (customer_id);

CREATE TABLE role_permissions (
  role_id      NUMBER NOT NULL,
  action_name  VARCHAR2(40) NOT NULL,
  CONSTRAINT pk_role_permissions PRIMARY KEY (role_id, action_name),
  CONSTRAINT fk_perm_role FOREIGN KEY (role_id) REFERENCES roles (role_id)
);

INSERT INTO roles (role_name) VALUES ('SALES_OFFICER');
INSERT INTO roles (role_name) VALUES ('RETURNS_MANAGER');
INSERT INTO roles (role_name) VALUES ('CUSTOMER');
INSERT INTO roles (role_name) VALUES ('ADMIN');

INSERT INTO role_permissions (role_id, action_name)
SELECT r.role_id, p.action_name
FROM roles r
JOIN (SELECT 'SALES_OFFICER' role_name, 'CREATE_INVOICE' action_name FROM dual UNION ALL
      SELECT 'SALES_OFFICER', 'ADD_INVOICE_LINE' FROM dual UNION ALL
      SELECT 'CUSTOMER', 'REQUEST_RETURN' FROM dual UNION ALL
      SELECT 'CUSTOMER', 'VIEW_OWN_INVOICES' FROM dual UNION ALL
      SELECT 'RETURNS_MANAGER', 'REVIEW_RETURN' FROM dual UNION ALL
      SELECT 'RETURNS_MANAGER', 'APPROVE_REFUND' FROM dual UNION ALL
      SELECT 'RETURNS_MANAGER', 'CANCEL_INVOICE' FROM dual UNION ALL
      SELECT 'ADMIN', 'MANAGE_USERS' FROM dual UNION ALL
      SELECT 'ADMIN', 'ARCHIVE_RECORD' FROM dual) p
  ON p.role_name = r.role_name;

INSERT INTO app_users (username, role_id, is_active, customer_id)
SELECT u.username, r.role_id, u.is_active, u.customer_id
FROM roles r
JOIN (SELECT 'admin1' username, 'ADMIN' role_name, 'Y' is_active, TO_NUMBER(NULL) customer_id FROM dual UNION ALL
      SELECT 'sales1', 'SALES_OFFICER', 'Y', TO_NUMBER(NULL) FROM dual UNION ALL
      SELECT 'sales_old', 'SALES_OFFICER', 'N', TO_NUMBER(NULL) FROM dual UNION ALL
      SELECT 'returns_mgr1', 'RETURNS_MANAGER', 'Y', TO_NUMBER(NULL) FROM dual UNION ALL
      SELECT 'customer_12370', 'CUSTOMER', 'Y', 12370 FROM dual) u
  ON u.role_name = r.role_name;

COMMIT;

SELECT u.user_id, u.username, r.role_name, u.is_active
FROM app_users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id;

SELECT COUNT(*) FROM role_permissions;