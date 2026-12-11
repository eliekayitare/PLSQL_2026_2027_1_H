-- ETL pipeline: staging -> transform -> clean tables, with rejected rows and a load report.

SET DEFINE OFF;
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. the transform table (created only if it does not exist yet)
BEGIN
  EXECUTE IMMEDIATE 'CREATE TABLE clean_sales (
    order_id VARCHAR2(20), order_date DATE, order_year NUMBER(4), order_month NUMBER(2),
    order_quarter VARCHAR2(2), season VARCHAR2(10), customer_id VARCHAR2(20),
    customer_gender VARCHAR2(10), customer_segment VARCHAR2(10), region VARCHAR2(50),
    country VARCHAR2(100), category VARCHAR2(100), sub_category VARCHAR2(100),
    product_name VARCHAR2(200), unit_price NUMBER(10,2), quantity NUMBER(4),
    discount NUMBER(3,2), revenue NUMBER(12,2), cost NUMBER(12,2), profit NUMBER(12,2),
    profit_margin_pct NUMBER(6,2), shipping_cost NUMBER(8,2), shipping_method VARCHAR2(30),
    shipping_days NUMBER(3), payment_method VARCHAR2(30), order_status VARCHAR2(20),
    delivered_date DATE, is_loss_making CHAR(1) DEFAULT ''N'', is_high_value CHAR(1) DEFAULT ''N'',
    dq_note VARCHAR2(300))';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/

-- 2. TRANSFORM: convert types, delete duplicates, calculate and flag, write quality notes
CREATE OR REPLACE PROCEDURE transform_sales IS
  v_n NUMBER;
BEGIN
  DELETE FROM clean_sales;

  INSERT INTO clean_sales (order_id, order_date, order_year, order_month, order_quarter, season,
    customer_id, customer_gender, customer_segment, region, country, category, sub_category,
    product_name, unit_price, quantity, discount, revenue, cost, profit, profit_margin_pct,
    shipping_cost, shipping_method, shipping_days, payment_method, order_status)
  SELECT TRIM(order_id), TO_DATE(TRIM(order_date),'YYYY-MM-DD'), TO_NUMBER(order_year),
    TO_NUMBER(order_month), TRIM(order_quarter), TRIM(season), TRIM(customer_id),
    TRIM(customer_gender), TRIM(customer_segment), TRIM(region), TRIM(country), TRIM(category),
    TRIM(sub_category), TRIM(product_name),
    TO_NUMBER(unit_price,'999999990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(quantity),
    TO_NUMBER(discount,'990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(revenue,'999999990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(cost,'999999990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(profit,'999999990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(profit_margin_pct,'9990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TO_NUMBER(shipping_cost,'999999990.99','NLS_NUMERIC_CHARACTERS=''.,'''),
    TRIM(shipping_method), TO_NUMBER(shipping_days), TRIM(payment_method), TRIM(order_status)
  FROM stg_ecommerce_sales;
  DBMS_OUTPUT.PUT_LINE('Rows transformed:          ' || SQL%ROWCOUNT);

  DELETE FROM clean_sales a
  WHERE a.ROWID > (SELECT MIN(b.ROWID) FROM clean_sales b WHERE b.order_id = a.order_id);
  DBMS_OUTPUT.PUT_LINE('Duplicate orders removed:  ' || SQL%ROWCOUNT);

  UPDATE clean_sales SET delivered_date = order_date + shipping_days
  WHERE order_status = 'Delivered';
  DBMS_OUTPUT.PUT_LINE('Delivery dates calculated: ' || SQL%ROWCOUNT);

  UPDATE clean_sales SET is_loss_making = 'Y' WHERE profit < 0;
  DBMS_OUTPUT.PUT_LINE('Loss-making flagged:       ' || SQL%ROWCOUNT);

  UPDATE clean_sales SET is_high_value = 'Y' WHERE revenue > pkg_rules.c_high_value_revenue;
  DBMS_OUTPUT.PUT_LINE('High-value flagged:        ' || SQL%ROWCOUNT);

  UPDATE clean_sales
  SET dq_note =
        CASE WHEN ABS(revenue - ROUND(unit_price * quantity * (1 - discount), 2)) > 0.05
             THEN 'Revenue differs from price x quantity x (1 - discount). ' END
     || CASE WHEN ABS(profit - (revenue - cost)) > 0.05
             THEN 'Profit differs from revenue - cost. ' END
     || CASE WHEN order_year <> EXTRACT(YEAR FROM order_date)
               OR order_month <> EXTRACT(MONTH FROM order_date)
             THEN 'Year or month does not match the order date. ' END
  WHERE ABS(revenue - ROUND(unit_price * quantity * (1 - discount), 2)) > 0.05
     OR ABS(profit - (revenue - cost)) > 0.05
     OR order_year <> EXTRACT(YEAR FROM order_date)
     OR order_month <> EXTRACT(MONTH FROM order_date);
  DBMS_OUTPUT.PUT_LINE('Rows with a quality note:  ' || SQL%ROWCOUNT);

  SELECT COUNT(*) INTO v_n FROM clean_sales;
  DBMS_OUTPUT.PUT_LINE('Rows in clean_sales:       ' || v_n);
  COMMIT;
END transform_sales;
/

-- 3. LOAD the reference tables (sellers and stock are our own design)
CREATE OR REPLACE PROCEDURE load_reference_data IS
  v_conflicts NUMBER;
BEGIN
  INSERT INTO regions (region_name)
  SELECT DISTINCT s.region FROM clean_sales s
  WHERE NOT EXISTS (SELECT 1 FROM regions r WHERE r.region_name = s.region);
  DBMS_OUTPUT.PUT_LINE('Regions:        ' || SQL%ROWCOUNT);

  INSERT INTO countries (country_name, region_id)
  SELECT DISTINCT s.country, r.region_id
  FROM clean_sales s JOIN regions r ON r.region_name = s.region
  WHERE NOT EXISTS (SELECT 1 FROM countries c WHERE c.country_name = s.country);
  DBMS_OUTPUT.PUT_LINE('Countries:      ' || SQL%ROWCOUNT);

  INSERT INTO categories (category_name)
  SELECT DISTINCT s.category FROM clean_sales s
  WHERE NOT EXISTS (SELECT 1 FROM categories c WHERE c.category_name = s.category);
  DBMS_OUTPUT.PUT_LINE('Categories:     ' || SQL%ROWCOUNT);

  INSERT INTO sub_categories (sub_category_name, category_id)
  SELECT DISTINCT s.sub_category, c.category_id
  FROM clean_sales s JOIN categories c ON c.category_name = s.category
  WHERE NOT EXISTS (SELECT 1 FROM sub_categories x WHERE x.sub_category_name = s.sub_category);
  DBMS_OUTPUT.PUT_LINE('Sub-categories: ' || SQL%ROWCOUNT);

  INSERT INTO sellers (seller_name)
  SELECT sc.sub_category_name || ' Store' FROM sub_categories sc
  WHERE NOT EXISTS (SELECT 1 FROM sellers x WHERE x.seller_name = sc.sub_category_name || ' Store');
  DBMS_OUTPUT.PUT_LINE('Sellers:        ' || SQL%ROWCOUNT);

  INSERT INTO products (product_name, sub_category_id, seller_id)
  SELECT DISTINCT s.product_name, sc.sub_category_id, sl.seller_id
  FROM clean_sales s
  JOIN sub_categories sc ON sc.sub_category_name = s.sub_category
  JOIN sellers sl ON sl.seller_name = sc.sub_category_name || ' Store'
  WHERE NOT EXISTS (SELECT 1 FROM products p WHERE p.product_name = s.product_name);
  DBMS_OUTPUT.PUT_LINE('Products:       ' || SQL%ROWCOUNT);

  INSERT INTO stock (product_id, quantity_available, low_stock_limit)
  SELECT p.product_id, pkg_rules.c_default_stock_qty, pkg_rules.c_low_stock_limit FROM products p
  WHERE NOT EXISTS (SELECT 1 FROM stock t WHERE t.product_id = p.product_id);
  DBMS_OUTPUT.PUT_LINE('Stock rows:     ' || SQL%ROWCOUNT);

  INSERT INTO customers (customer_id, gender)
  SELECT x.customer_id, x.customer_gender
  FROM (SELECT s.customer_id, s.customer_gender,
               ROW_NUMBER() OVER (PARTITION BY s.customer_id ORDER BY s.order_id) AS rn
        FROM clean_sales s) x
  WHERE x.rn = 1
    AND NOT EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = x.customer_id);
  DBMS_OUTPUT.PUT_LINE('Customers:      ' || SQL%ROWCOUNT);

  SELECT COUNT(*) INTO v_conflicts FROM (
    SELECT customer_id FROM clean_sales
    GROUP BY customer_id HAVING COUNT(DISTINCT customer_gender) > 1);
  DBMS_OUTPUT.PUT_LINE('Customers with two different genders (first kept): ' || v_conflicts);
  COMMIT;
END load_reference_data;
/

-- 4. ORDERS: check every row, reject the bad ones with a reason, load the rest
CREATE OR REPLACE VIEW v_clean_orders_check AS
SELECT c.order_id, c.customer_id, co.country_id, sm.method_id,
       c.order_date, c.order_year, c.order_month, c.order_quarter, c.season,
       c.customer_segment, c.shipping_cost, c.shipping_days, c.order_status,
       CASE
         WHEN c.order_id IS NULL THEN 'Missing order id'
         WHEN c.order_date IS NULL THEN 'Missing order date'
         WHEN c.order_status IS NULL
              OR c.order_status NOT IN ('Delivered','Processing','Cancelled','Returned')
           THEN 'Unknown order status'
         WHEN c.shipping_days IS NULL OR c.shipping_days < 1 THEN 'Shipping days below 1'
         WHEN c.shipping_cost IS NULL OR c.shipping_cost < 0 THEN 'Invalid shipping cost'
         WHEN c.order_month NOT BETWEEN 1 AND 12 THEN 'Invalid month'
         WHEN c.order_quarter NOT IN ('Q1','Q2','Q3','Q4') THEN 'Invalid quarter'
         WHEN c.season NOT IN ('Spring','Summer','Fall','Winter') THEN 'Invalid season'
         WHEN c.customer_segment NOT IN ('New','Regular','Premium','VIP')
           THEN 'Invalid customer segment'
         WHEN cu.customer_id IS NULL THEN 'Customer not found'
         WHEN co.country_id IS NULL THEN 'Country not found'
         WHEN sm.method_id IS NULL THEN 'Shipping method not found'
       END AS reject_reason
FROM clean_sales c
LEFT JOIN customers cu ON cu.customer_id = c.customer_id
LEFT JOIN countries co ON co.country_name = c.country
LEFT JOIN shipping_methods sm ON sm.method_name = c.shipping_method;

CREATE OR REPLACE PROCEDURE load_orders IS
  v_rejected NUMBER;
  v_loaded   NUMBER;
BEGIN
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'orders', v.order_id, v.reject_reason,
         v.order_id || ',' || v.customer_id || ',' || v.order_status
  FROM v_clean_orders_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'orders' AND r.source_key = v.order_id);
  v_rejected := SQL%ROWCOUNT;

  INSERT INTO orders (order_id, customer_id, country_id, order_date, order_year,
                      order_month, order_quarter, season, customer_segment,
                      shipping_method_id, shipping_cost, shipping_days, order_status)
  SELECT v.order_id, v.customer_id, v.country_id, v.order_date, v.order_year,
         v.order_month, v.order_quarter, v.season, v.customer_segment,
         v.method_id, v.shipping_cost, v.shipping_days, v.order_status
  FROM v_clean_orders_check v
  WHERE v.reject_reason IS NULL
    AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.order_id = v.order_id);
  v_loaded := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Orders rejected: ' || v_rejected);
  DBMS_OUTPUT.PUT_LINE('Orders loaded:   ' || v_loaded);
END load_orders;
/

-- 5. ORDER ITEMS: BULK COLLECT in batches, FORALL insert
CREATE OR REPLACE VIEW v_clean_items_check AS
SELECT c.order_id, 1 AS order_item_id, p.product_id, c.quantity, c.unit_price,
       c.discount, c.revenue, c.cost, c.profit, c.profit_margin_pct,
       CASE
         WHEN o.order_id IS NULL THEN 'Parent order missing or rejected'
         WHEN p.product_id IS NULL THEN 'Product not found'
         WHEN c.quantity IS NULL OR c.quantity < 1 THEN 'Quantity below 1'
         WHEN c.unit_price IS NULL OR c.unit_price <= 0 THEN 'Invalid unit price'
         WHEN c.discount IS NULL OR c.discount NOT BETWEEN 0 AND 1 THEN 'Invalid discount'
         WHEN c.revenue IS NULL OR c.revenue <= 0 THEN 'Invalid revenue'
         WHEN c.cost IS NULL OR c.cost < 0 THEN 'Invalid cost'
         WHEN c.profit IS NULL THEN 'Missing profit'
       END AS reject_reason
FROM clean_sales c
LEFT JOIN orders o ON o.order_id = c.order_id
LEFT JOIN products p ON p.product_name = c.product_name;

CREATE OR REPLACE PROCEDURE load_order_items IS
  CURSOR c_good IS
    SELECT v.order_id, v.order_item_id, v.product_id, v.quantity, v.unit_price,
           v.discount, v.revenue, v.cost, v.profit, v.profit_margin_pct
    FROM v_clean_items_check v
    WHERE v.reject_reason IS NULL
      AND NOT EXISTS (SELECT 1 FROM order_items i
                      WHERE i.order_id = v.order_id AND i.order_item_id = v.order_item_id);
  TYPE t_items IS TABLE OF c_good%ROWTYPE;
  l_items    t_items;
  v_loaded   NUMBER := 0;
  v_rejected NUMBER;
BEGIN
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'order_items', v.order_id || '-' || v.order_item_id, v.reject_reason,
         v.order_id || ',' || v.product_id || ',' || v.quantity || ',' || v.unit_price
  FROM v_clean_items_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'order_items'
                      AND r.source_key = v.order_id || '-' || v.order_item_id);
  v_rejected := SQL%ROWCOUNT;

  OPEN c_good;
  LOOP
    FETCH c_good BULK COLLECT INTO l_items LIMIT 2000;
    EXIT WHEN l_items.COUNT = 0;
    FORALL i IN 1 .. l_items.COUNT
      INSERT INTO order_items (order_id, order_item_id, product_id, quantity, unit_price,
                               discount, revenue, cost, profit, profit_margin_pct)
      VALUES (l_items(i).order_id, l_items(i).order_item_id, l_items(i).product_id,
              l_items(i).quantity, l_items(i).unit_price, l_items(i).discount,
              l_items(i).revenue, l_items(i).cost, l_items(i).profit,
              l_items(i).profit_margin_pct);
    v_loaded := v_loaded + SQL%ROWCOUNT;
  END LOOP;
  CLOSE c_good;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Order items rejected: ' || v_rejected);
  DBMS_OUTPUT.PUT_LINE('Order items loaded:   ' || v_loaded);
END load_order_items;
/

-- 6. PAYMENTS (the payment amount is revenue plus shipping cost: our own decision)
CREATE OR REPLACE VIEW v_clean_payments_check AS
SELECT c.order_id, c.payment_method,
       (c.revenue + c.shipping_cost) AS payment_value,
       c.order_date AS paid_at,
       CASE
         WHEN o.order_id IS NULL THEN 'Parent order missing or rejected'
         WHEN c.payment_method IS NULL OR c.payment_method NOT IN
              ('Debit Card','PayPal','Credit Card','Bank Transfer',
               'Google Pay','Cash on Delivery','Apple Pay')
           THEN 'Payment method not defined'
         WHEN (c.revenue + c.shipping_cost) <= 0 THEN 'Payment value is 0 or less'
       END AS reject_reason
FROM clean_sales c
LEFT JOIN orders o ON o.order_id = c.order_id;

CREATE OR REPLACE PROCEDURE load_payments IS
  v_rejected NUMBER;
  v_loaded   NUMBER;
BEGIN
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'payments', v.order_id, v.reject_reason,
         v.order_id || ',' || v.payment_method || ',' || v.payment_value
  FROM v_clean_payments_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'payments' AND r.source_key = v.order_id);
  v_rejected := SQL%ROWCOUNT;

  INSERT INTO payments (order_id, payment_method, payment_value, paid_at)
  SELECT v.order_id, v.payment_method, v.payment_value, v.paid_at
  FROM v_clean_payments_check v
  WHERE v.reject_reason IS NULL
    AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = v.order_id);
  v_loaded := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Payments rejected: ' || v_rejected);
  DBMS_OUTPUT.PUT_LINE('Payments loaded:   ' || v_loaded);
END load_payments;
/

-- 7. the loaded and rejected report
CREATE OR REPLACE PROCEDURE print_etl_report IS
  v_stg   NUMBER;
  v_clean NUMBER;
  v_ord   NUMBER;
  v_items NUMBER;
  v_pay   NUMBER;
  v_rej   NUMBER;
  v_live  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_stg   FROM stg_ecommerce_sales;
  SELECT COUNT(*) INTO v_clean FROM clean_sales;
  SELECT COUNT(*) INTO v_ord   FROM orders      WHERE order_id NOT LIKE 'NEW%';
  SELECT COUNT(*) INTO v_items FROM order_items WHERE order_id NOT LIKE 'NEW%';
  SELECT COUNT(*) INTO v_pay   FROM payments    WHERE order_id NOT LIKE 'NEW%';
  SELECT COUNT(*) INTO v_rej   FROM rejected_rows;
  SELECT COUNT(*) INTO v_live  FROM orders      WHERE order_id LIKE 'NEW%';

  DBMS_OUTPUT.PUT_LINE('=== RETAILGUARD ETL SUMMARY REPORT ===');
  DBMS_OUTPUT.PUT_LINE('Staging rows (stg_ecommerce_sales) : ' || v_stg);
  DBMS_OUTPUT.PUT_LINE('Transformed rows (clean_sales)     : ' || v_clean);
  DBMS_OUTPUT.PUT_LINE('Orders loaded                      : ' || v_ord);
  DBMS_OUTPUT.PUT_LINE('Order items loaded (BULK/FORALL)   : ' || v_items);
  DBMS_OUTPUT.PUT_LINE('Payments loaded                    : ' || v_pay);
  DBMS_OUTPUT.PUT_LINE('Total rows in rejected_rows        : ' || v_rej);
  DBMS_OUTPUT.PUT_LINE('Live orders placed through system  : ' || v_live);
  DBMS_OUTPUT.PUT_LINE('Report generated at                : ' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS'));
  DBMS_OUTPUT.PUT_LINE('--- Rejections by table and reason ---');
  FOR r IN (SELECT source_table, reason, COUNT(*) AS cnt
              FROM rejected_rows
             GROUP BY source_table, reason
             ORDER BY source_table, cnt DESC) LOOP
    DBMS_OUTPUT.PUT_LINE('  [' || r.source_table || '] ' || r.reason || ' -> ' || r.cnt);
  END LOOP;
END print_etl_report;
/

-- 8. RUN_ETL: one command for the whole load, with the total time
CREATE OR REPLACE PROCEDURE run_etl IS
  v_start TIMESTAMP := SYSTIMESTAMP;
  v_el    INTERVAL DAY TO SECOND;
BEGIN
  transform_sales;
  load_reference_data;
  load_orders;
  load_order_items;
  load_payments;
  print_etl_report;
  v_el := SYSTIMESTAMP - v_start;
  DBMS_OUTPUT.PUT_LINE('Whole load took ' ||
    ROUND(EXTRACT(MINUTE FROM v_el) * 60 + EXTRACT(SECOND FROM v_el), 1) || ' s');
END run_etl;
/

EXEC run_etl;

--This is the Output of the LOAD PROCESS I HAD TO ADJUST IT


Procedure RUN_ETL compiled

Rows transformed:          10000
Duplicate orders removed:  0
Delivery dates calculated: 6273
Loss-making flagged:       1338
High-value flagged:        130
Rows with a quality note:  0
Rows in clean_sales:       10000
Regions:        0
Countries:      0
Categories:     0
Sub-categories: 0
Sellers:        0
Products:       0
Stock rows:     0
Customers:      0
Customers with two different genders (first kept): 1856
Orders rejected: 0
Orders loaded:   0
Order items rejected: 0
Order items loaded:   0
Payments rejected: 0
Payments loaded:   0
=== RETAILGUARD ETL SUMMARY REPORT ===
Staging rows (stg_ecommerce_sales) : 10000
Transformed rows (clean_sales)     : 10000
Orders loaded                      : 10000
Order items loaded (BULK/FORALL)   : 10000
Payments loaded                    : 10000
Total rows in rejected_rows        : 0
Live orders placed through system  : 1
Report generated at                : 2026-12-11 14:55:03
--- Rejections by table and reason ---
Whole load took .6 s


PL/SQL procedure successfully completed.


