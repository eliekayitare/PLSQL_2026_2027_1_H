/* Task 14: Create the returns and refunds procedures.
   request_return lets a customer ask to return part of an invoice
   line. It first runs the access check, then stops the action if the
   quantity is below 1 (R6), the line does not belong to this
   customer (R2), the invoice is cancelled (R4), or the quantity
   already returned or requested plus the new quantity is more than
   was bought (R3). approve_refund lets only a user with the
   APPROVE_REFUND permission approve a return that is still waiting,
   works out the refund as quantity times unit price, and records who
   approved it. pkg_context remembers the acting user so the audit
   trigger can record the application user later. */

CREATE OR REPLACE PACKAGE pkg_context AS
  PROCEDURE set_user (p_user_id IN NUMBER);
  FUNCTION  get_user RETURN NUMBER;
END pkg_context;
/

CREATE OR REPLACE PACKAGE BODY pkg_context AS
  g_user_id NUMBER;
  PROCEDURE set_user (p_user_id IN NUMBER) IS
  BEGIN
    g_user_id := p_user_id;
  END set_user;
  FUNCTION get_user RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END get_user;
END pkg_context;
/

CREATE OR REPLACE PACKAGE pkg_returns AS
  PROCEDURE request_return (p_user_id IN NUMBER, p_line_id IN NUMBER,
                            p_qty IN NUMBER, p_reason IN VARCHAR2 DEFAULT NULL);
  PROCEDURE approve_refund (p_user_id IN NUMBER, p_return_id IN NUMBER);
END pkg_returns;
/

CREATE OR REPLACE PACKAGE BODY pkg_returns AS

  PROCEDURE request_return (p_user_id IN NUMBER, p_line_id IN NUMBER,
                            p_qty IN NUMBER, p_reason IN VARCHAR2 DEFAULT NULL) IS
    v_customer  app_users.customer_id%TYPE;
    v_owner     invoices.customer_id%TYPE;
    v_status    invoices.status%TYPE;
    v_bought    invoice_lines.quantity%TYPE;
    v_already   NUMBER;
    v_return_id returns.return_id%TYPE;
  BEGIN
    pkg_access.check_access(p_user_id, 'REQUEST_RETURN');
    pkg_context.set_user(p_user_id);

    IF p_qty IS NULL OR p_qty < pkg_rules.c_min_quantity THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Return quantity must be at least ' || pkg_rules.c_min_quantity || ' (rule R6)');
    END IF;

    SELECT customer_id INTO v_customer FROM app_users WHERE user_id = p_user_id;

    BEGIN
      SELECT i.customer_id, i.status, l.quantity
        INTO v_owner, v_status, v_bought
        FROM invoice_lines l
        JOIN invoices i ON i.invoice_no = l.invoice_no
       WHERE l.line_id = p_line_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invoice line ' || p_line_id || ' does not exist');
    END;

    IF v_customer IS NULL OR v_customer <> v_owner THEN
      RAISE_APPLICATION_ERROR(-20018,
        'You can only return items from your own invoices (rule R2)');
    END IF;

    IF v_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(-20012,
        'A cancelled invoice cannot be edited or returned (rule R4)');
    END IF;

    SELECT NVL(SUM(return_qty), 0) INTO v_already
      FROM returns
     WHERE line_id = p_line_id AND status IN ('REQUESTED', 'APPROVED');

    IF v_already + p_qty > v_bought THEN
      RAISE_APPLICATION_ERROR(-20011,
        'Return of ' || p_qty || ' exceeds the quantity bought (' || v_bought ||
        ', already returned or requested ' || v_already || ') (rule R3)');
    END IF;

    INSERT INTO returns (line_id, return_qty, reason)
    VALUES (p_line_id, p_qty, p_reason)
    RETURNING return_id INTO v_return_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Return request ' || v_return_id || ' saved. Status: REQUESTED.');
  END request_return;

  PROCEDURE approve_refund (p_user_id IN NUMBER, p_return_id IN NUMBER) IS
    v_status returns.status%TYPE;
    v_qty    returns.return_qty%TYPE;
    v_price  invoice_lines.unit_price%TYPE;
    v_amount NUMBER;
  BEGIN
    pkg_access.check_access(p_user_id, 'APPROVE_REFUND');
    pkg_context.set_user(p_user_id);

    BEGIN
      SELECT r.status, r.return_qty, l.unit_price
        INTO v_status, v_qty, v_price
        FROM returns r
        JOIN invoice_lines l ON l.line_id = r.line_id
       WHERE r.return_id = p_return_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20020, 'Return ' || p_return_id || ' does not exist');
    END;

    IF v_status <> 'REQUESTED' THEN
      RAISE_APPLICATION_ERROR(-20019,
        'Return ' || p_return_id || ' was already ' || v_status || ' (rule R5)');
    END IF;

    v_amount := ROUND(v_qty * v_price, 2);

    UPDATE returns SET status = 'APPROVED' WHERE return_id = p_return_id;
    INSERT INTO refunds (return_id, amount, approved_by)
    VALUES (p_return_id, v_amount, p_user_id);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Refund of ' || v_amount || ' for return ' || p_return_id ||
                         ' approved by ' || pkg_access.get_username(p_user_id) || '.');
  END approve_refund;

END pkg_returns;
/