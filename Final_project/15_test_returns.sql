-- A line from customer 12370's active invoices (the customer user is user 5)
SELECT l.line_id, l.invoice_no, l.quantity
FROM invoice_lines l JOIN invoices i ON i.invoice_no = l.invoice_no
WHERE i.customer_id = 12370 AND i.status = 'ACTIVE' AND l.quantity BETWEEN 3 AND 10
FETCH FIRST 3 ROWS ONLY;

-- A line that belongs to someone else
SELECT l.line_id FROM invoice_lines l JOIN invoices i ON i.invoice_no = l.invoice_no
WHERE i.customer_id <> 12370 FETCH FIRST 1 ROWS ONLY;

/* Task 15: Test the returns and refund rules.
   I use one invoice line of customer 12370. I try returning one more
   than was bought (R3), then a valid return of 1, then returning
   the full quantity on top of that (R3 again), then another
   customer's line (R2), then a customer approving a refund (R2),
   then the returns manager approving it, and last approving it
   twice (R5). Each case prints the result or my error message. */

SET SERVEROUTPUT ON
DECLARE
  c_line       CONSTANT NUMBER := 44236;   
  c_other_line CONSTANT NUMBER := 254;   -- put the other customer's line_id here
  v_bought     NUMBER;
  v_return_id  NUMBER;
BEGIN
  SELECT quantity INTO v_bought FROM invoice_lines WHERE line_id = c_line;
  DBMS_OUTPUT.PUT_LINE('Quantity bought on the line: ' || v_bought);

  DBMS_OUTPUT.PUT_LINE('--- 1. Return more than bought');
  BEGIN pkg_returns.request_return(5, c_line, v_bought + 1, 'test');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 2. Valid return of 1');
  BEGIN pkg_returns.request_return(5, c_line, 1, 'damaged item');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
  SELECT MAX(return_id) INTO v_return_id FROM returns WHERE line_id = c_line;

  DBMS_OUTPUT.PUT_LINE('--- 3. Return the full quantity on top of the first');
  BEGIN pkg_returns.request_return(5, c_line, v_bought, 'test');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 4. Return from another customer''s invoice');
  BEGIN pkg_returns.request_return(5, c_other_line, 1, 'test');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 5. Customer tries to approve a refund');
  BEGIN pkg_returns.approve_refund(5, v_return_id);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 6. Returns manager approves the refund');
  BEGIN pkg_returns.approve_refund(4, v_return_id);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE('--- 7. Approve the same return again');
  BEGIN pkg_returns.approve_refund(4, v_return_id);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
END;
/
