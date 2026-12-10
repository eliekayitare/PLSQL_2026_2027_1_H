-- And this is the package enforcing the business rules and exceptions
--Order workflow package (place, pay, ship, deliver, cancel)
-- Run with Run Script (F5).

-- 1. allow the Shipped status, add a sequence for new order ids, and a permission
ALTER TABLE orders DROP CONSTRAINT ck_orders_status;
ALTER TABLE orders ADD CONSTRAINT ck_orders_status CHECK
  (order_status IN ('Processing','Shipped','Delivered','Cancelled','Returned'));

CREATE SEQUENCE seq_order_id START WITH 100001 NOCACHE;

INSERT INTO role_permissions
SELECT role_id, 'DELIVER_ORDER' FROM roles WHERE role_name = 'SELLER';
COMMIT;

-- 2. package specification: the public list, with the named exceptions
CREATE OR REPLACE PACKAGE pkg_orders AS
  e_not_found         EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_found,        -20010);
  e_invalid_input     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_input,    -20011);
  e_not_enough_stock  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_enough_stock, -20012);
  e_not_fully_paid    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_fully_paid,   -20013);
  e_invalid_stage     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_stage,    -20014);
  e_overpayment       EXCEPTION;  PRAGMA EXCEPTION_INIT(e_overpayment,      -20015);
  e_not_owner         EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_owner,        -20016);

  PROCEDURE place_order (p_username     IN VARCHAR2,
                         p_product_name IN VARCHAR2,
                         p_quantity     IN NUMBER,
                         p_country      IN VARCHAR2,
                         p_method       IN VARCHAR2,
                         p_order_id     OUT VARCHAR2);
  PROCEDURE pay_order     (p_username IN VARCHAR2, p_order_id IN VARCHAR2,
                           p_amount IN NUMBER, p_payment_method IN VARCHAR2);
  PROCEDURE ship_order    (p_username IN VARCHAR2, p_order_id IN VARCHAR2);
  PROCEDURE deliver_order (p_username IN VARCHAR2, p_order_id IN VARCHAR2);
  PROCEDURE cancel_order  (p_username IN VARCHAR2, p_order_id IN VARCHAR2);
END pkg_orders;
/

-- 3. package body: the real code
CREATE OR REPLACE PACKAGE BODY pkg_orders AS

  c_shipping_cost CONSTANT NUMBER := 10;

  FUNCTION user_id_of (p_username IN VARCHAR2) RETURN NUMBER IS
    v_id users.user_id%TYPE;
  BEGIN
    SELECT user_id INTO v_id FROM users WHERE UPPER(username) = UPPER(p_username);
    RETURN v_id;
  END user_id_of;

  FUNCTION status_of (p_order_id IN VARCHAR2) RETURN VARCHAR2 IS
    v_status orders.order_status%TYPE;
  BEGIN
    SELECT order_status INTO v_status FROM orders WHERE order_id = p_order_id;
    RETURN v_status;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20010, 'Order not found: ' || p_order_id);
  END status_of;

  FUNCTION amount_due (p_order_id IN VARCHAR2) RETURN NUMBER IS
    v_total NUMBER;
  BEGIN
    SELECT NVL((SELECT SUM(revenue) FROM order_items WHERE order_id = o.order_id), 0)
           + o.shipping_cost
      INTO v_total FROM orders o WHERE o.order_id = p_order_id;
    RETURN v_total;
  END amount_due;

  FUNCTION amount_paid (p_order_id IN VARCHAR2) RETURN NUMBER IS
    v_total NUMBER;
  BEGIN
    SELECT NVL(SUM(payment_value), 0) INTO v_total FROM payments WHERE order_id = p_order_id;
    RETURN v_total;
  END amount_paid;

  PROCEDURE check_customer_owns (p_username IN VARCHAR2, p_order_id IN VARCHAR2) IS
    v_count NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_count
      FROM orders o JOIN customers c ON c.customer_id = o.customer_id
     WHERE o.order_id = p_order_id AND c.user_id = user_id_of(p_username);
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20016, 'This order belongs to another customer.');
    END IF;
  END check_customer_owns;

  PROCEDURE check_seller_owns (p_username IN VARCHAR2, p_order_id IN VARCHAR2) IS
    v_count NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_count
      FROM order_items oi
      JOIN products p ON p.product_id = oi.product_id
      JOIN sellers s  ON s.seller_id  = p.seller_id
     WHERE oi.order_id = p_order_id AND s.user_id = user_id_of(p_username);
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20016, 'This order is not for your store.');
    END IF;
  END check_seller_owns;

  -- PLACE ORDER
  PROCEDURE place_order (p_username     IN VARCHAR2,
                         p_product_name IN VARCHAR2,
                         p_quantity     IN NUMBER,
                         p_country      IN VARCHAR2,
                         p_method       IN VARCHAR2,
                         p_order_id     OUT VARCHAR2) IS
    v_role        VARCHAR2(30);
    v_customer    customers.customer_id%TYPE;
    v_product_id  products.product_id%TYPE;
    v_available   NUMBER;
    v_country_id  countries.country_id%TYPE;
    v_method_id   shipping_methods.method_id%TYPE;
    v_promised    shipping_methods.promised_days%TYPE;
    v_price       NUMBER;
    v_unit_cost   NUMBER;
    v_revenue     NUMBER;
    v_cost        NUMBER;
    v_month       NUMBER := EXTRACT(MONTH FROM SYSDATE);
    v_season      VARCHAR2(10);
  BEGIN
    v_role := fn_check_access(p_username, 'PLACE_ORDER');

    IF p_quantity IS NULL OR p_quantity < 1 THEN
      RAISE_APPLICATION_ERROR(-20011, 'Quantity must be at least 1.');
    END IF;

    BEGIN
      SELECT customer_id INTO v_customer FROM customers WHERE user_id = user_id_of(p_username);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'No customer record is linked to this user.');
    END;

    BEGIN
      SELECT product_id INTO v_product_id FROM products WHERE product_name = p_product_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'Product not found: ' || p_product_name);
    END;

    SELECT quantity_available INTO v_available FROM stock
     WHERE product_id = v_product_id FOR UPDATE;
    IF v_available < p_quantity THEN
      RAISE_APPLICATION_ERROR(-20012,
        'Not enough stock: ' || v_available || ' available, ' || p_quantity || ' requested.');
    END IF;

    BEGIN
      SELECT country_id INTO v_country_id FROM countries WHERE country_name = p_country;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'Country not found: ' || p_country);
    END;

    BEGIN
      SELECT method_id, promised_days INTO v_method_id, v_promised
        FROM shipping_methods WHERE method_name = p_method;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'Shipping method not found: ' || p_method);
    END;

    -- price and unit cost come from the product's own sales history
    SELECT ROUND(AVG(unit_price), 2), ROUND(AVG(cost / quantity), 2)
      INTO v_price, v_unit_cost
      FROM order_items WHERE product_id = v_product_id;
    IF v_price IS NULL THEN
      RAISE_APPLICATION_ERROR(-20010, 'No price history for this product.');
    END IF;

    v_revenue := ROUND(v_price * p_quantity, 2);
    v_cost    := ROUND(v_unit_cost * p_quantity, 2);
    v_season  := CASE WHEN v_month IN (3,4,5)  THEN 'Spring'
                      WHEN v_month IN (6,7,8)  THEN 'Summer'
                      WHEN v_month IN (9,10,11) THEN 'Fall'
                      ELSE 'Winter' END;
    p_order_id := 'NEW' || LPAD(seq_order_id.NEXTVAL, 6, '0');

    INSERT INTO orders (order_id, customer_id, country_id, order_date, order_year,
                        order_month, order_quarter, season, customer_segment,
                        shipping_method_id, shipping_cost, shipping_days, order_status)
    VALUES (p_order_id, v_customer, v_country_id, SYSDATE, EXTRACT(YEAR FROM SYSDATE),
            v_month, 'Q' || TO_CHAR(SYSDATE, 'Q'), v_season, 'Regular',
            v_method_id, c_shipping_cost, v_promised, 'Processing');

    INSERT INTO order_items (order_id, order_item_id, product_id, quantity, unit_price,
                             discount, revenue, cost, profit, profit_margin_pct)
    VALUES (p_order_id, 1, v_product_id, p_quantity, v_price, 0, v_revenue, v_cost,
            v_revenue - v_cost, ROUND((v_revenue - v_cost) / v_revenue * 100, 2));

    COMMIT;
  END place_order;

  -- PAY ORDER
  PROCEDURE pay_order (p_username IN VARCHAR2, p_order_id IN VARCHAR2,
                       p_amount IN NUMBER, p_payment_method IN VARCHAR2) IS
    v_role   VARCHAR2(30);
    v_status orders.order_status%TYPE;
    v_due    NUMBER;
    v_paid   NUMBER;
  BEGIN
    v_role   := fn_check_access(p_username, 'PAY_ORDER');
    v_status := status_of(p_order_id);
    check_customer_owns(p_username, p_order_id);

    IF v_status = 'Cancelled' THEN
      RAISE_APPLICATION_ERROR(-20014, 'Cannot pay a cancelled order.');
    END IF;
    IF p_amount IS NULL OR p_amount <= 0 THEN
      RAISE_APPLICATION_ERROR(-20011, 'Payment must be above 0.');
    END IF;
    IF p_payment_method IS NULL OR p_payment_method NOT IN
       ('Debit Card','PayPal','Credit Card','Bank Transfer','Google Pay','Cash on Delivery','Apple Pay') THEN
      RAISE_APPLICATION_ERROR(-20011, 'Payment method not accepted.');
    END IF;

    v_due  := amount_due(p_order_id);
    v_paid := amount_paid(p_order_id);
    IF v_paid + p_amount > v_due THEN
      RAISE_APPLICATION_ERROR(-20015,
        'Payment exceeds the amount due: ' || (v_due - v_paid) || ' still owed.');
    END IF;

    INSERT INTO payments (order_id, payment_method, payment_value)
    VALUES (p_order_id, p_payment_method, p_amount);
    COMMIT;
  END pay_order;

  -- SHIP ORDER
  PROCEDURE ship_order (p_username IN VARCHAR2, p_order_id IN VARCHAR2) IS
    v_role   VARCHAR2(30);
    v_status orders.order_status%TYPE;
    v_due    NUMBER;
    v_paid   NUMBER;
  BEGIN
    v_role   := fn_check_access(p_username, 'SHIP_ORDER');
    v_status := status_of(p_order_id);
    check_seller_owns(p_username, p_order_id);

    IF v_status <> 'Processing' THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Invalid order stage: the order is ' || v_status || ', only Processing orders can be shipped.');
    END IF;

    v_due  := amount_due(p_order_id);
    v_paid := amount_paid(p_order_id);
    IF v_paid < v_due THEN
      RAISE_APPLICATION_ERROR(-20013,
        'Order not fully paid: ' || v_paid || ' paid of ' || v_due || '.');
    END IF;

    UPDATE orders SET order_status = 'Shipped' WHERE order_id = p_order_id;
    COMMIT;
  END ship_order;

  -- DELIVER ORDER
  PROCEDURE deliver_order (p_username IN VARCHAR2, p_order_id IN VARCHAR2) IS
    v_role   VARCHAR2(30);
    v_status orders.order_status%TYPE;
  BEGIN
    v_role   := fn_check_access(p_username, 'DELIVER_ORDER');
    v_status := status_of(p_order_id);
    check_seller_owns(p_username, p_order_id);

    IF v_status <> 'Shipped' THEN
      RAISE_APPLICATION_ERROR(-20014,
        'Invalid order stage: the order is ' || v_status || ', only Shipped orders can be delivered.');
    END IF;

    UPDATE orders SET order_status = 'Delivered' WHERE order_id = p_order_id;
    COMMIT;
  END deliver_order;

  -- CANCEL ORDER
  PROCEDURE cancel_order (p_username IN VARCHAR2, p_order_id IN VARCHAR2) IS
    v_role   VARCHAR2(30);
    v_status orders.order_status%TYPE;
  BEGIN
    v_role   := fn_check_access(p_username, 'CANCEL_ORDER');
    v_status := status_of(p_order_id);
    check_customer_owns(p_username, p_order_id);

    IF v_status IN ('Shipped', 'Delivered') THEN
      RAISE_APPLICATION_ERROR(-20014, 'Order already shipped: it cannot be cancelled.');
    ELSIF v_status <> 'Processing' THEN
      RAISE_APPLICATION_ERROR(-20014, 'Invalid order stage: the order is ' || v_status || '.');
    END IF;

    UPDATE orders SET order_status = 'Cancelled' WHERE order_id = p_order_id;
    COMMIT;
  END cancel_order;

END pkg_orders;
/


--Testing the Package of the exceptions
SET SERVEROUTPUT ON;
DECLARE
  v_order   VARCHAR2(20);
  v_prod    VARCHAR2(200);
  v_country VARCHAR2(100);
  v_due     NUMBER;
  PROCEDURE say (p_msg IN VARCHAR2) IS
  BEGIN DBMS_OUTPUT.PUT_LINE(p_msg); END;
BEGIN
  SELECT MIN(product_name) INTO v_prod FROM products
   WHERE seller_id = (SELECT MIN(seller_id) FROM sellers);
  SELECT MIN(country_name) INTO v_country FROM countries;

  BEGIN
    pkg_orders.place_order('alice_customer', v_prod, 100000, v_country, 'Express', v_order);
  EXCEPTION WHEN OTHERS THEN say('1 too many items  -> ' || SQLERRM);
  END;

  pkg_orders.place_order('alice_customer', v_prod, 2, v_country, 'Express', v_order);
  say('2 order placed     -> ' || v_order);

  BEGIN
    pkg_orders.ship_order('bob_seller', v_order);
  EXCEPTION WHEN OTHERS THEN say('3 ship unpaid      -> ' || SQLERRM);
  END;

  SELECT (SELECT SUM(revenue) FROM order_items WHERE order_id = o.order_id) + o.shipping_cost
    INTO v_due FROM orders o WHERE o.order_id = v_order;

  pkg_orders.pay_order('alice_customer', v_order, 50, 'Credit Card');
  BEGIN
    pkg_orders.ship_order('bob_seller', v_order);
  EXCEPTION WHEN OTHERS THEN say('4 ship part-paid   -> ' || SQLERRM);
  END;

  pkg_orders.pay_order('alice_customer', v_order, v_due - 50, 'Credit Card');
  BEGIN
    pkg_orders.pay_order('alice_customer', v_order, 1, 'Credit Card');
  EXCEPTION WHEN OTHERS THEN say('5 overpayment      -> ' || SQLERRM);
  END;

  pkg_orders.ship_order('bob_seller', v_order);
  say('6 shipped          -> OK');

  BEGIN
    pkg_orders.cancel_order('alice_customer', v_order);
  EXCEPTION WHEN OTHERS THEN say('7 cancel shipped   -> ' || SQLERRM);
  END;

  BEGIN
    pkg_orders.ship_order('alice_customer', v_order);
  EXCEPTION WHEN OTHERS THEN say('8 customer ships   -> ' || SQLERRM);
  END;

  pkg_orders.deliver_order('bob_seller', v_order);
  say('9 delivered        -> OK');
END;
/
