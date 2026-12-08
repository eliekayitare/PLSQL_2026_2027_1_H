/* Task 19: 19_test_triggers.sql
   I test the triggers. First I list them. Then I try to edit a
   cancelled invoice and one of its lines directly in SQL, which must
   be blocked by R4. Next I create an invoice, add a line of 2 items
   at 300 each, return both items (100% of the line, above the return
   limit) and approve the refund of 600 (above the refund limit), so
   both alert triggers fire, and I print the latest alerts. Then a
   sales officer tries to manage users (R2), the admin reactivates
   and deactivates the inactive account, and I print the latest
   history rows. */

SET SERVEROUTPUT ON
DECLARE
  v_line     NUMBER;
  v_inv_c    invoices.invoice_no%TYPE;
  v_inv      VARCHAR2(20);
  v_code     products.stock_code%TYPE;
  v_new_line NUMBER;
  v_ret      NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- Triggers in my schema');
  FOR t IN (SELECT trigger_name, triggering_event, table_name
              FROM user_triggers ORDER BY trigger_name) LOOP
    DBMS_OUTPUT.PUT_LINE(t.trigger_name || ' | ' || t.triggering_event || ' | ' || t.table_name);
  END LOOP;

  SELECT MIN(stock_code) INTO v_code FROM products;
  SELECT MIN(l.line_id) INTO v_line
    FROM invoice_lines l JOIN invoices i ON i.invoice_no = l.invoice_no
   WHERE i.status = 'CANCELLED';
  SELECT invoice_no INTO v_inv_c FROM invoices
   WHERE status = 'CANCELLED' FETCH FIRST 1 ROWS ONLY;

  DBMS_OUTPUT.PUT_LINE('--- 1. Edit a line of a cancelled invoice directly in SQL');
  BEGIN
    UPDATE invoice_lines SET quantity = quantity + 1 WHERE line_id = v_line;
    DBMS_OUTPUT.PUT_LINE('NOT blocked (problem)');
    ROLLBACK;
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 2. Edit a cancelled invoice directly in SQL');
  BEGIN
    UPDATE invoices SET total_amount = 1 WHERE invoice_no = v_inv_c;
    DBMS_OUTPUT.PUT_LINE('NOT blocked (problem)');
    ROLLBACK;
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 3. Large return and large refund');
  pkg_invoices.create_invoice(2, 12370, v_inv);
  pkg_invoices.add_line(2, v_inv, v_code, 2, 300);
  SELECT MAX(line_id) INTO v_new_line FROM invoice_lines WHERE invoice_no = v_inv;
  pkg_returns.request_return(5, v_new_line, 2, 'trigger test');
  SELECT MAX(return_id) INTO v_ret FROM returns WHERE line_id = v_new_line;
  pkg_returns.approve_refund(4, v_ret);

  DBMS_OUTPUT.PUT_LINE('--- Latest alerts');
  FOR a IN (SELECT alert_type, message FROM alerts
             ORDER BY alert_id DESC FETCH FIRST 2 ROWS ONLY) LOOP
    DBMS_OUTPUT.PUT_LINE(a.alert_type || ': ' || a.message);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('--- 4. Sales officer tries to manage users');
  BEGIN pkg_admin.set_user_active(2, 3, 'Y');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 5. Admin reactivates and deactivates sales_old');
  pkg_admin.set_user_active(1, 3, 'Y');
  pkg_admin.set_user_active(1, 3, 'N');

  DBMS_OUTPUT.PUT_LINE('--- Latest history');
  FOR h IN (SELECT TO_CHAR(changed_at, 'DD-MON HH24:MI:SS') AS ts, changed_by,
                   action, table_name, record_id, new_value
              FROM v_audit_log ORDER BY log_id DESC FETCH FIRST 6 ROWS ONLY) LOOP
    DBMS_OUTPUT.PUT_LINE(h.ts || ' | ' || h.changed_by || ' | ' || h.action || ' | ' ||
                         h.table_name || ' | ' || h.record_id || ' | ' || h.new_value);
  END LOOP;
END;
/