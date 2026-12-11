/* Task 33: 33_test_interface.sql
   I use the interface the way each user would. The customer looks at
   their invoices, the sales officer creates an invoice and adds an
   item, the customer tries to see an invoice they may not view, then
   returns one item. The returns manager sees the waiting return,
   approves the refund and reads the alerts. The admin reads the
   history, a sales officer is stopped from cancelling, the returns
   manager cancels the invoice, and a late edit and an inactive user
   are both stopped. Last I show the forecast. */

SET SERVEROUTPUT ON
DECLARE
  v_inv  VARCHAR2(20);
  v_code products.stock_code%TYPE;
  v_line NUMBER;
  v_ret  NUMBER;
BEGIN
  SELECT MIN(stock_code) INTO v_code FROM products;

  pkg_interface.my_invoices(5);

  pkg_interface.new_invoice(2, 12370);
  v_inv := TO_CHAR(seq_invoice_no.CURRVAL);
  pkg_interface.add_item(2, v_inv, v_code, 3, 2.5);
  pkg_interface.show_invoice(2, v_inv);
  pkg_interface.show_invoice(5, v_inv);

  SELECT MAX(line_id) INTO v_line FROM invoice_lines WHERE invoice_no = v_inv;
  pkg_interface.request_return(5, v_line, 5, 'too many');
  pkg_interface.request_return(5, v_line, 1, 'damaged item');

  pkg_interface.pending_returns(4);
  SELECT MAX(return_id) INTO v_ret FROM returns WHERE line_id = v_line;
  pkg_interface.approve_refund(5, v_ret);
  pkg_interface.approve_refund(4, v_ret);

  pkg_interface.show_alerts(4, 3);
  pkg_interface.show_audit(1, 6);

  pkg_interface.cancel_invoice(2, v_inv);
  pkg_interface.cancel_invoice(4, v_inv);
  pkg_interface.add_item(2, v_inv, v_code, 1, 2);

  pkg_interface.new_invoice(3, 12370);
  pkg_interface.show_forecast(4);
END;
/