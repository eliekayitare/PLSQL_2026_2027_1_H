/* Task 17: Test the invoice rules and the total trigger.
   I try an inactive user (R1), a customer creating an invoice (R2),
   an unknown customer (R7), then create a valid invoice, add lines
   with a bad quantity and a bad price (R6), add two valid lines and
   check the total, try cancelling as a sales officer (R2), cancel as
   the returns manager, add a line to the cancelled invoice (R4) and
   cancel it a second time (R4). */

SET SERVEROUTPUT ON
DECLARE
  v_inv   VARCHAR2(20);
  v_code  products.stock_code%TYPE;
  v_total invoices.total_amount%TYPE;
BEGIN
  SELECT MIN(stock_code) INTO v_code FROM products;

  DBMS_OUTPUT.PUT_LINE('--- 1. Inactive sales officer creates an invoice');
  BEGIN pkg_invoices.create_invoice(3, 12370, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 2. Customer creates an invoice');
  BEGIN pkg_invoices.create_invoice(5, 12370, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 3. Invoice for an unregistered customer');
  BEGIN pkg_invoices.create_invoice(2, 1, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 4. Valid invoice');
  pkg_invoices.create_invoice(2, 12370, v_inv);

  DBMS_OUTPUT.PUT_LINE('--- 5. Line with quantity 0');
  BEGIN pkg_invoices.add_line(2, v_inv, v_code, 0, 2.5);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 6. Line with price 0');
  BEGIN pkg_invoices.add_line(2, v_inv, v_code, 3, 0);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 7. Two valid lines');
  pkg_invoices.add_line(2, v_inv, v_code, 3, 2.5);
  pkg_invoices.add_line(2, v_inv, v_code, 2, 4);
  SELECT total_amount INTO v_total FROM invoices WHERE invoice_no = v_inv;
  DBMS_OUTPUT.PUT_LINE('Invoice total: ' || v_total || ' (expected 15.5)');

  DBMS_OUTPUT.PUT_LINE('--- 8. Sales officer tries to cancel');
  BEGIN pkg_invoices.cancel_invoice(2, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 9. Returns manager cancels');
  pkg_invoices.cancel_invoice(4, v_inv);

  DBMS_OUTPUT.PUT_LINE('--- 10. Add a line to the cancelled invoice');
  BEGIN pkg_invoices.add_line(2, v_inv, v_code, 1, 2);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 11. Cancel the same invoice again');
  BEGIN pkg_invoices.cancel_invoice(4, v_inv);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
END;
/