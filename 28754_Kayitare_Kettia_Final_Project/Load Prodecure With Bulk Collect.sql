--Load Procedures withe Bulk Collect and Forall

  CREATE OR REPLACE PROCEDURE "RETAILGUARD"."LOAD_ORDERS" IS
  v_rejected NUMBER;
  v_loaded   NUMBER;
BEGIN
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'orders', v.order_id, v.reject_reason,
         v.order_id || ',' || v.customer_id || ',' || v.order_status
  FROM v_clean_orders_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'orders' AND r.source_key = v.order_i
d);
  v_rejected := SQL%ROWCOUNT;

  INSERT INTO orders (order_id, customer_id, country_id, order_date, order_year,

                      order_month, order_quarter, season, customer_segment,
                      shipping_method_id, shipping_cost, shipping_days, order_st
atus)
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


  CREATE OR REPLACE PROCEDURE "RETAILGUARD"."LOAD_ORDER_ITEMS" IS
  CURSOR c_good IS
    SELECT v.order_id, v.order_item_id, v.product_id, v.quantity, v.unit_price,
           v.discount, v.revenue, v.cost, v.profit, v.profit_margin_pct
    FROM v_clean_items_check v
    WHERE v.reject_reason IS NULL
      AND NOT EXISTS (SELECT 1 FROM order_items i
                      WHERE i.order_id = v.order_id AND i.order_item_id = v.orde
r_item_id);

  TYPE t_items IS TABLE OF c_good%ROWTYPE;
  l_items    t_items;
  v_loaded   NUMBER := 0;
  v_rejected NUMBER;
BEGIN
  -- 1. bad rows go to rejected_rows with the reason
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'order_items', v.order_id || '-' || v.order_item_id, v.reject_reason,
         v.order_id || ',' || v.product_id || ',' || v.quantity || ',' || v.unit
_price
  FROM v_clean_items_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'order_items'
                      AND r.source_key = v.order_id || '-' || v.order_item_id);
  v_rejected := SQL%ROWCOUNT;

  -- 2. good rows: BULK COLLECT in batches of 2000, FORALL insert
  OPEN c_good;
  LOOP
    FETCH c_good BULK COLLECT INTO l_items LIMIT 2000;
    EXIT WHEN l_items.COUNT = 0;

    FORALL i IN 1 .. l_items.COUNT
      INSERT INTO order_items (order_id, order_item_id, product_id, quantity, un
it_price,
                               discount, revenue, cost, profit, profit_margin_pc
t)
      VALUES (l_items(i).order_id, l_items(i).order_item_id, l_items(i).product_
id,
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


  CREATE OR REPLACE EDITIONABLE PROCEDURE "RETAILGUARD"."LOAD_PAYMENTS" IS
  v_rejected NUMBER;
  v_loaded   NUMBER;
BEGIN
  INSERT INTO rejected_rows (source_table, source_key, reason, raw_data)
  SELECT 'payments', v.order_id, v.reject_reason,
         v.order_id || ',' || v.payment_method || ',' || v.payment_value
  FROM v_clean_payments_check v
  WHERE v.reject_reason IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM rejected_rows r
                    WHERE r.source_table = 'payments' AND r.source_key = v.order
_id);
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


  CREATE OR REPLACE EDITIONABLE PROCEDURE "RETAILGUARD"."LOAD_REFERENCE_DATA" IS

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
  WHERE NOT EXISTS (SELECT 1 FROM categories c WHERE c.category_name = s.categor
y);
  DBMS_OUTPUT.PUT_LINE('Categories:     ' || SQL%ROWCOUNT);

  INSERT INTO sub_categories (sub_category_name, category_id)
  SELECT DISTINCT s.sub_category, c.category_id
  FROM clean_sales s JOIN categories c ON c.category_name = s.category
  WHERE NOT EXISTS (SELECT 1 FROM sub_categories x WHERE x.sub_category_name = s
.sub_category);
  DBMS_OUTPUT.PUT_LINE('Sub-categories: ' || SQL%ROWCOUNT);

  -- our own design: one seller store per sub-category
  INSERT INTO sellers (seller_name)
  SELECT sc.sub_category_name || ' Store' FROM sub_categories sc
  WHERE NOT EXISTS (SELECT 1 FROM sellers x WHERE x.seller_name = sc.sub_categor
y_name || ' Store');
  DBMS_OUTPUT.PUT_LINE('Sellers:        ' || SQL%ROWCOUNT);

  INSERT INTO products (product_name, sub_category_id, seller_id)
  SELECT DISTINCT s.product_name, sc.sub_category_id, sl.seller_id
  FROM clean_sales s
  JOIN sub_categories sc ON sc.sub_category_name = s.sub_category
  JOIN sellers sl ON sl.seller_name = sc.sub_category_name || ' Store'
  WHERE NOT EXISTS (SELECT 1 FROM products p WHERE p.product_name = s.product_na
me);
  DBMS_OUTPUT.PUT_LINE('Products:       ' || SQL%ROWCOUNT);

  -- our own design: starting stock for every product (table defaults)
  INSERT INTO stock (product_id)
  SELECT p.product_id FROM products p
  WHERE NOT EXISTS (SELECT 1 FROM stock t WHERE t.product_id = p.product_id);
  DBMS_OUTPUT.PUT_LINE('Stock rows:     ' || SQL%ROWCOUNT);

  -- customers: gender taken from each customer's first order
  INSERT INTO customers (customer_id, gender)
  SELECT x.customer_id, x.customer_gender
  FROM (SELECT s.customer_id, s.customer_gender,
               ROW_NUMBER() OVER (PARTITION BY s.customer_id ORDER BY s.order_id
) AS rn
        FROM clean_sales s) x
  WHERE x.rn = 1
    AND NOT EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = x.customer_i
d);
  DBMS_OUTPUT.PUT_LINE('Customers:      ' || SQL%ROWCOUNT);

  SELECT COUNT(*) INTO v_conflicts FROM (
    SELECT customer_id FROM clean_sales
    GROUP BY customer_id HAVING COUNT(DISTINCT customer_gender) > 1);
  DBMS_OUTPUT.PUT_LINE('Customers with two different genders (first kept): ' ||
v_conflicts);

  COMMIT;
END load_reference_data;
/

