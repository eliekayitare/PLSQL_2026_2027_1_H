/* Task 16: Create the invoice procedures and the first trigger.
   New invoice numbers come from a sequence that starts above the
   numbers in the dataset. create_invoice stops the action if the
   customer is not registered or archived (R7). add_line stops it if
   the invoice is cancelled (R4), the quantity is below 1 or the
   price below 0.01 (R6), or the product does not exist. cancel_invoice
   is allowed only for users with the CANCEL_INVOICE permission, and
   an invoice that is already cancelled cannot be cancelled again.
   The trigger trg_invoice_total adds or subtracts the change on each
   invoice line, so the invoice total is always correct without
   anyone calculating it. */

CREATE SEQUENCE seq_invoice_no START WITH 700001 INCREMENT BY 1 NOCACHE;

CREATE OR REPLACE PACKAGE pkg_invoices AS
  PROCEDURE create_invoice (p_user_id IN NUMBER, p_customer_id IN NUMBER,
                            p_invoice_no OUT VARCHAR2);
  PROCEDURE add_line (p_user_id IN NUMBER, p_invoice_no IN VARCHAR2,
                      p_stock_code IN VARCHAR2, p_qty IN NUMBER, p_price IN NUMBER);
  PROCEDURE cancel_invoice (p_user_id IN NUMBER, p_invoice_no IN VARCHAR2);
END pkg_invoices;
/

CREATE OR REPLACE PACKAGE BODY pkg_invoices AS

  PROCEDURE create_invoice (p_user_id IN NUMBER, p_customer_id IN NUMBER,
                            p_invoice_no OUT VARCHAR2) IS
    v_status customers.status%TYPE;
  BEGIN
    pkg_access.check_access(p_user_id, 'CREATE_INVOICE');
    pkg_context.set_user(p_user_id);

    BEGIN
      SELECT status INTO v_status FROM customers WHERE customer_id = p_customer_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20015,
          'Customer ' || p_customer_id || ' is not registered. An invoice needs a registered customer (rule R7)');
    END;

    IF v_status <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(-20015,
        'Customer ' || p_customer_id || ' is archived. An invoice needs an active customer (rule R7)');
    END IF;

    p_invoice_no := TO_CHAR(seq_invoice_no.NEXTVAL);
    INSERT INTO invoices (invoice_no, customer_id, invoice_date, status, total_amount)
    VALUES (p_invoice_no, p_customer_id, SYSDATE, 'ACTIVE', 0);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Invoice ' || p_invoice_no || ' created for customer ' || p_customer_id || '.');
  END create_invoice;

  PROCEDURE add_line (p_user_id IN NUMBER, p_invoice_no IN VARCHAR2,
                      p_stock_code IN VARCHAR2, p_qty IN NUMBER, p_price IN NUMBER) IS
    v_status invoices.status%TYPE;
    v_found  NUMBER;
  BEGIN
    pkg_access.check_access(p_user_id, 'ADD_INVOICE_LINE');
    pkg_context.set_user(p_user_id);

    BEGIN
      SELECT status INTO v_status FROM invoices WHERE invoice_no = p_invoice_no;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invoice ' || p_invoice_no || ' does not exist');
    END;

    IF v_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(-20012,
        'A cancelled invoice cannot be edited (rule R4)');
    END IF;

    IF p_qty IS NULL OR p_qty < pkg_rules.c_min_quantity THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Quantity must be at least ' || pkg_rules.c_min_quantity || ' (rule R6)');
    END IF;

    IF p_price IS NULL OR p_price < pkg_rules.c_min_price THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Price must be at least ' || pkg_rules.c_min_price || ' (rule R6)');
    END IF;

    SELECT COUNT(*) INTO v_found FROM products WHERE stock_code = UPPER(p_stock_code);
    IF v_found = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Product ' || p_stock_code || ' does not exist');
    END IF;

    INSERT INTO invoice_lines (invoice_no, stock_code, quantity, unit_price)
    VALUES (p_invoice_no, UPPER(p_stock_code), p_qty, p_price);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Line added to invoice ' || p_invoice_no || ': ' ||
                         p_qty || ' x ' || p_price || '.');
  END add_line;

  PROCEDURE cancel_invoice (p_user_id IN NUMBER, p_invoice_no IN VARCHAR2) IS
    v_status invoices.status%TYPE;
  BEGIN
    pkg_access.check_access(p_user_id, 'CANCEL_INVOICE');
    pkg_context.set_user(p_user_id);

    BEGIN
      SELECT status INTO v_status FROM invoices WHERE invoice_no = p_invoice_no;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invoice ' || p_invoice_no || ' does not exist');
    END;

    IF v_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(-20012,
        'Invoice ' || p_invoice_no || ' is already cancelled and cannot be edited (rule R4)');
    END IF;

    UPDATE invoices SET status = 'CANCELLED' WHERE invoice_no = p_invoice_no;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Invoice ' || p_invoice_no || ' cancelled by ' ||
                         pkg_access.get_username(p_user_id) || '.');
  END cancel_invoice;

END pkg_invoices;
/

CREATE OR REPLACE TRIGGER trg_invoice_total
AFTER INSERT OR UPDATE OR DELETE ON invoice_lines
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    UPDATE invoices
       SET total_amount = total_amount + :NEW.quantity * :NEW.unit_price
     WHERE invoice_no = :NEW.invoice_no;
  ELSIF UPDATING THEN
    UPDATE invoices
       SET total_amount = total_amount - :OLD.quantity * :OLD.unit_price
                                       + :NEW.quantity * :NEW.unit_price
     WHERE invoice_no = :NEW.invoice_no;
  ELSE
    UPDATE invoices
       SET total_amount = total_amount - :OLD.quantity * :OLD.unit_price
     WHERE invoice_no = :OLD.invoice_no;
  END IF;
END trg_invoice_total;
/