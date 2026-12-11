/* Task 32: 32_interface_package.sql
   This is my interface, option B of the brief: one procedure for
   each user action, run in SQL Developer, printing clear results
   with DBMS_OUTPUT. Every procedure calls my existing packages, so
   the access check and every business rule still run first, and none
   of the rules are repeated here. If a rule is broken, the procedure
   prints a clear NOT DONE message instead of a long error stack.
   First I add the extra permissions the new view actions need. */

INSERT INTO role_permissions (role_id, action_name)
SELECT r.role_id, p.action_name
FROM roles r
JOIN (SELECT 'SALES_OFFICER' role_name, 'VIEW_INVOICE' action_name FROM dual UNION ALL
      SELECT 'RETURNS_MANAGER', 'VIEW_INVOICE' FROM dual UNION ALL
      SELECT 'ADMIN', 'VIEW_INVOICE' FROM dual UNION ALL
      SELECT 'RETURNS_MANAGER', 'VIEW_ALERTS' FROM dual UNION ALL
      SELECT 'ADMIN', 'VIEW_ALERTS' FROM dual UNION ALL
      SELECT 'ADMIN', 'VIEW_AUDIT' FROM dual) p
  ON p.role_name = r.role_name;
COMMIT;

CREATE OR REPLACE PACKAGE pkg_interface AS
  PROCEDURE new_invoice (p_user_id NUMBER, p_customer_id NUMBER);
  PROCEDURE add_item (p_user_id NUMBER, p_invoice_no VARCHAR2,
                      p_stock_code VARCHAR2, p_qty NUMBER, p_price NUMBER);
  PROCEDURE show_invoice (p_user_id NUMBER, p_invoice_no VARCHAR2);
  PROCEDURE cancel_invoice (p_user_id NUMBER, p_invoice_no VARCHAR2);
  PROCEDURE my_invoices (p_user_id NUMBER);
  PROCEDURE request_return (p_user_id NUMBER, p_line_id NUMBER, p_qty NUMBER,
                            p_reason VARCHAR2 DEFAULT NULL);
  PROCEDURE pending_returns (p_user_id NUMBER);
  PROCEDURE approve_refund (p_user_id NUMBER, p_return_id NUMBER);
  PROCEDURE show_alerts (p_user_id NUMBER, p_count NUMBER DEFAULT 10);
  PROCEDURE show_audit (p_user_id NUMBER, p_count NUMBER DEFAULT 10);
  PROCEDURE show_forecast (p_user_id NUMBER);
  PROCEDURE set_user_active (p_user_id NUMBER, p_target_id NUMBER, p_active VARCHAR2);
END pkg_interface;
/

CREATE OR REPLACE PACKAGE BODY pkg_interface AS

  PROCEDURE heading (p_text VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== ' || UPPER(p_text) || ' ===');
  END heading;

  PROCEDURE show_error (p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('*** NOT DONE: ' || p_msg);
  END show_error;

  PROCEDURE new_invoice (p_user_id NUMBER, p_customer_id NUMBER) IS
    v_inv VARCHAR2(20);
  BEGIN
    heading('New invoice');
    pkg_invoices.create_invoice(p_user_id, p_customer_id, v_inv);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END new_invoice;

  PROCEDURE add_item (p_user_id NUMBER, p_invoice_no VARCHAR2,
                      p_stock_code VARCHAR2, p_qty NUMBER, p_price NUMBER) IS
  BEGIN
    heading('Add item to invoice ' || p_invoice_no);
    pkg_invoices.add_line(p_user_id, p_invoice_no, p_stock_code, p_qty, p_price);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END add_item;

  PROCEDURE show_invoice (p_user_id NUMBER, p_invoice_no VARCHAR2) IS
    v_cust   invoices.customer_id%TYPE;
    v_date   invoices.invoice_date%TYPE;
    v_status invoices.status%TYPE;
    v_total  invoices.total_amount%TYPE;
  BEGIN
    heading('Invoice ' || p_invoice_no);
    pkg_access.check_access(p_user_id, 'VIEW_INVOICE');

    BEGIN
      SELECT customer_id, invoice_date, status, total_amount
        INTO v_cust, v_date, v_status, v_total
        FROM invoices
       WHERE invoice_no = p_invoice_no;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invoice ' || p_invoice_no || ' does not exist');
    END;

    DBMS_OUTPUT.PUT_LINE('Customer: ' || v_cust || '   Date: ' ||
                         TO_CHAR(v_date, 'DD-MON-YYYY HH24:MI') || '   Status: ' || v_status);
    DBMS_OUTPUT.PUT_LINE('(showing up to 25 lines)');
    DBMS_OUTPUT.PUT_LINE(RPAD('LINE', 8) || RPAD('PRODUCT', 40) || LPAD('QTY', 6) ||
                         LPAD('PRICE', 10) || LPAD('AMOUNT', 12));
    FOR r IN (SELECT l.line_id,
                     SUBSTR(NVL(p.description, l.stock_code), 1, 38) AS item,
                     l.quantity, l.unit_price
                FROM invoice_lines l
                JOIN products p ON p.stock_code = l.stock_code
               WHERE l.invoice_no = p_invoice_no
               ORDER BY l.line_id
               FETCH FIRST 25 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.line_id, 8) || RPAD(r.item, 40) || LPAD(r.quantity, 6) ||
                           LPAD(TO_CHAR(r.unit_price, 'FM99990.00'), 10) ||
                           LPAD(TO_CHAR(r.quantity * r.unit_price, 'FM999990.00'), 12));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 64) || LPAD(TO_CHAR(v_total, 'FM9999990.00'), 12));
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END show_invoice;

  PROCEDURE cancel_invoice (p_user_id NUMBER, p_invoice_no VARCHAR2) IS
  BEGIN
    heading('Cancel invoice ' || p_invoice_no);
    pkg_invoices.cancel_invoice(p_user_id, p_invoice_no);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END cancel_invoice;

  PROCEDURE my_invoices (p_user_id NUMBER) IS
    v_cust app_users.customer_id%TYPE;
  BEGIN
    heading('My invoices');
    pkg_access.check_access(p_user_id, 'VIEW_OWN_INVOICES');
    SELECT customer_id INTO v_cust FROM app_users WHERE user_id = p_user_id;
    IF v_cust IS NULL THEN
      RAISE_APPLICATION_ERROR(-20018,
        'This account is not linked to a customer (rule R2)');
    END IF;

    DBMS_OUTPUT.PUT_LINE('Customer ' || v_cust || ' - latest 10 invoices');
    DBMS_OUTPUT.PUT_LINE(RPAD('INVOICE', 12) || RPAD('DATE', 14) ||
                         RPAD('STATUS', 12) || LPAD('TOTAL', 12));
    FOR r IN (SELECT invoice_no, invoice_date, status, total_amount
                FROM invoices
               WHERE customer_id = v_cust
               ORDER BY invoice_date DESC
               FETCH FIRST 10 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.invoice_no, 12) ||
                           RPAD(TO_CHAR(r.invoice_date, 'DD-MON-YYYY'), 14) ||
                           RPAD(r.status, 12) ||
                           LPAD(TO_CHAR(r.total_amount, 'FM9999990.00'), 12));
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END my_invoices;

  PROCEDURE request_return (p_user_id NUMBER, p_line_id NUMBER, p_qty NUMBER,
                            p_reason VARCHAR2 DEFAULT NULL) IS
  BEGIN
    heading('Request a return');
    pkg_returns.request_return(p_user_id, p_line_id, p_qty, p_reason);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END request_return;

  PROCEDURE pending_returns (p_user_id NUMBER) IS
    v_n NUMBER := 0;
  BEGIN
    heading('Returns waiting for review');
    pkg_access.check_access(p_user_id, 'REVIEW_RETURN');
    DBMS_OUTPUT.PUT_LINE(RPAD('RETURN', 8) || RPAD('INVOICE', 12) || RPAD('PRODUCT', 32) ||
                         LPAD('QTY', 6) || LPAD('REQUESTED', 14));
    FOR r IN (SELECT rt.return_id, l.invoice_no,
                     SUBSTR(NVL(p.description, l.stock_code), 1, 30) AS item,
                     rt.return_qty, rt.requested_at
                FROM returns rt
                JOIN invoice_lines l ON l.line_id = rt.line_id
                JOIN products p ON p.stock_code = l.stock_code
               WHERE rt.status = 'REQUESTED'
               ORDER BY rt.return_id) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.return_id, 8) || RPAD(r.invoice_no, 12) ||
                           RPAD(r.item, 32) || LPAD(r.return_qty, 6) ||
                           LPAD(TO_CHAR(r.requested_at, 'DD-MON-YYYY'), 14));
    END LOOP;
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No returns are waiting.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END pending_returns;

  PROCEDURE approve_refund (p_user_id NUMBER, p_return_id NUMBER) IS
  BEGIN
    heading('Approve refund for return ' || p_return_id);
    pkg_returns.approve_refund(p_user_id, p_return_id);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END approve_refund;

  PROCEDURE show_alerts (p_user_id NUMBER, p_count NUMBER DEFAULT 10) IS
    v_n NUMBER := 0;
  BEGIN
    heading('Latest alerts');
    pkg_access.check_access(p_user_id, 'VIEW_ALERTS');
    FOR r IN (SELECT alert_type, message, created_at
                FROM alerts
               ORDER BY alert_id DESC
               FETCH FIRST p_count ROWS ONLY) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(TO_CHAR(r.created_at, 'DD-MON HH24:MI') || '  ' ||
                           RPAD(r.alert_type, 22) || r.message);
    END LOOP;
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No alerts.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END show_alerts;

  PROCEDURE show_audit (p_user_id NUMBER, p_count NUMBER DEFAULT 10) IS
    v_n NUMBER := 0;
  BEGIN
    heading('Latest history');
    pkg_access.check_access(p_user_id, 'VIEW_AUDIT');
    DBMS_OUTPUT.PUT_LINE(RPAD('WHEN', 14) || RPAD('WHO', 16) || RPAD('ACTION', 10) ||
                         RPAD('TABLE', 12) || RPAD('RECORD', 10) || 'DETAIL');
    FOR r IN (SELECT changed_at, changed_by, action, table_name, record_id, new_value
                FROM v_audit_log
               ORDER BY log_id DESC
               FETCH FIRST p_count ROWS ONLY) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(TO_CHAR(r.changed_at, 'DD-MON HH24:MI'), 14) ||
                           RPAD(r.changed_by, 16) || RPAD(r.action, 10) ||
                           RPAD(r.table_name, 12) || RPAD(NVL(r.record_id, '-'), 10) ||
                           SUBSTR(r.new_value, 1, 40));
    END LOOP;
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No history yet.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END show_audit;

  PROCEDURE show_forecast (p_user_id NUMBER) IS
    v_n NUMBER := 0;
  BEGIN
    heading('Sales forecast');
    pkg_access.check_access(p_user_id, 'RUN_FORECAST');
    DBMS_OUTPUT.PUT_LINE('Average error on the same 6 test months (lower is better):');
    FOR r IN (SELECT method, mae FROM prediction_eval ORDER BY mae) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.method, 20) || LPAD(TO_CHAR(r.mae, 'FM9999999.00'), 12));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Predicted net revenue:');
    FOR r IN (SELECT pred_month, method, predicted_net_revenue
                FROM sales_predictions
               ORDER BY pred_month, method) LOOP
      v_n := v_n + 1;
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(TO_CHAR(r.pred_month, 'MON-YYYY'), 10) ||
                           RPAD(r.method, 20) ||
                           LPAD(TO_CHAR(r.predicted_net_revenue, 'FM9999999.00'), 12));
    END LOOP;
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No forecast stored yet. Run pkg_forecast.run_forecast first.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END show_forecast;

  PROCEDURE set_user_active (p_user_id NUMBER, p_target_id NUMBER, p_active VARCHAR2) IS
  BEGIN
    heading('Change account status');
    pkg_admin.set_user_active(p_user_id, p_target_id, p_active);
  EXCEPTION
    WHEN OTHERS THEN show_error(SQLERRM);
  END set_user_active;

END pkg_interface;
/