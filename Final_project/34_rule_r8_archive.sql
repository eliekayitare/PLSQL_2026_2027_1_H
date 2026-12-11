/* Task 35: 35_rule_r8_archive.sql
   Rule R8: records are archived, never deleted. A trigger on each
   business table stops any DELETE with a clear message, and the admin
   gets a procedure that archives a customer instead. An archived
   customer cannot get new invoices (rule R7 already checks this), and
   the status change is written to the audit log. I replace pkg_admin
   so it keeps set_user_active and gains archive_customer. */

CREATE OR REPLACE TRIGGER trg_no_delete_invoices BEFORE DELETE ON invoices
BEGIN RAISE_APPLICATION_ERROR(-20016, 'Records are archived, never deleted (rule R8)'); END;
/
CREATE OR REPLACE TRIGGER trg_no_delete_lines BEFORE DELETE ON invoice_lines
BEGIN RAISE_APPLICATION_ERROR(-20016, 'Records are archived, never deleted (rule R8)'); END;
/
CREATE OR REPLACE TRIGGER trg_no_delete_returns BEFORE DELETE ON returns
BEGIN RAISE_APPLICATION_ERROR(-20016, 'Records are archived, never deleted (rule R8)'); END;
/
CREATE OR REPLACE TRIGGER trg_no_delete_refunds BEFORE DELETE ON refunds
BEGIN RAISE_APPLICATION_ERROR(-20016, 'Records are archived, never deleted (rule R8)'); END;
/
CREATE OR REPLACE TRIGGER trg_no_delete_customers BEFORE DELETE ON customers
BEGIN RAISE_APPLICATION_ERROR(-20016, 'Records are archived, never deleted (rule R8)'); END;
/

CREATE OR REPLACE TRIGGER trg_audit_customers
AFTER UPDATE OF status ON customers
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (user_id, table_name, record_id, action, old_value, new_value)
  VALUES (pkg_context.get_user, 'CUSTOMERS', TO_CHAR(:NEW.customer_id), 'ARCHIVE',
          :OLD.status, :NEW.status);
END trg_audit_customers;
/

CREATE OR REPLACE PACKAGE pkg_admin AS
  PROCEDURE set_user_active (p_user_id IN NUMBER, p_target_id IN NUMBER,
                             p_active IN VARCHAR2);
  PROCEDURE archive_customer (p_user_id IN NUMBER, p_customer_id IN NUMBER);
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

  PROCEDURE archive_customer (p_user_id IN NUMBER, p_customer_id IN NUMBER) IS
  BEGIN
    pkg_access.check_access(p_user_id, 'ARCHIVE_RECORD');
    pkg_context.set_user(p_user_id);

    UPDATE customers SET status = 'ARCHIVED'
     WHERE customer_id = p_customer_id AND status = 'ACTIVE';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20020,
        'Customer ' || p_customer_id || ' does not exist or is already archived');
    END IF;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Customer ' || p_customer_id || ' archived by ' ||
                         pkg_access.get_username(p_user_id) || '.');
  END archive_customer;
END pkg_admin;
/


/* Task 36: 36_test_r8.sql
   I try to delete records directly in SQL (blocked by R8), create a
   test customer, try archiving as a sales officer (R2), archive as the
   admin, try to invoice the archived customer (R7), and archive twice. */

SET SERVEROUTPUT ON
DECLARE
  v_inv VARCHAR2(20);
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- 1. Delete a refund directly');
  BEGIN DELETE FROM refunds WHERE refund_id = 1;
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 2. Delete an invoice line directly');
  BEGIN DELETE FROM invoice_lines WHERE line_id = 1;
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  INSERT INTO customers (customer_id, country_id, status)
  SELECT 99999, MIN(country_id), 'ACTIVE' FROM countries
   WHERE NOT EXISTS (SELECT 1 FROM customers WHERE customer_id = 99999);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('--- 3. Sales officer archives a customer');
  BEGIN pkg_admin.archive_customer(2, 99999);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 4. Admin archives the test customer');
  BEGIN pkg_admin.archive_customer(1, 99999);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 5. Invoice for the archived customer');
  BEGIN pkg_invoices.create_invoice(2, 99999, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 6. Delete the test customer');
  BEGIN DELETE FROM customers WHERE customer_id = 99999;
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
END;
/