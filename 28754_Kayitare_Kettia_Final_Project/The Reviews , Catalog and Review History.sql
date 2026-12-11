-- Step 16: product catalog, customer reviews, and the rules and alerts around them.


-- 1. reviews table (one review per order, rating 1 to 5)
CREATE TABLE reviews (
  review_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  order_id         VARCHAR2(20) NOT NULL,
  rating           NUMBER(1) NOT NULL,
  review_comment   VARCHAR2(500),
  created_at       DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_reviews PRIMARY KEY (review_id),
  CONSTRAINT uq_reviews_order UNIQUE (order_id),
  CONSTRAINT fk_reviews_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT ck_reviews_rating CHECK (rating BETWEEN 1 AND 5)
);

-- 2. a new alert type
ALTER TABLE alerts DROP CONSTRAINT ck_alerts_type;
ALTER TABLE alerts ADD CONSTRAINT ck_alerts_type CHECK (alert_type IN
  ('LATE_DELIVERY','LOW_STOCK','ORDER_RETURNED','HIGH_VALUE_ORDER',
   'PAYMENT_MISMATCH','DEMAND_WARNING','REVIEW_GIVEN'));

-- 3. two new customer permissions
INSERT INTO role_permissions SELECT role_id, 'BROWSE_PRODUCTS' FROM roles WHERE role_name = 'CUSTOMER';
INSERT INTO role_permissions SELECT role_id, 'REVIEW_ORDER'    FROM roles WHERE role_name = 'CUSTOMER';
COMMIT;

-- 4. the catalog a customer browses (price is the product's average selling price)
CREATE OR REPLACE VIEW v_product_catalog AS
SELECT p.product_name, c.category_name AS category, sc.sub_category_name AS sub_category,
       s.seller_name, ROUND(AVG(oi.unit_price), 2) AS avg_price, st.quantity_available
FROM products p
JOIN sub_categories sc ON sc.sub_category_id = p.sub_category_id
JOIN categories c ON c.category_id = sc.category_id
JOIN sellers s ON s.seller_id = p.seller_id
JOIN stock st ON st.product_id = p.product_id
LEFT JOIN order_items oi ON oi.product_id = p.product_id
GROUP BY p.product_name, c.category_name, sc.sub_category_name, s.seller_name, st.quantity_available;

-- 5. rule: only a delivered order can be reviewed (also stops direct SQL)
CREATE OR REPLACE TRIGGER trg_review_rules
BEFORE INSERT ON reviews
FOR EACH ROW
DECLARE
  v_status orders.order_status%TYPE;
BEGIN
  SELECT order_status INTO v_status FROM orders WHERE order_id = :NEW.order_id;
  IF v_status <> 'Delivered' THEN
    RAISE_APPLICATION_ERROR(-20014, '[' || pkg_rules.c_rule_workflow ||
      '] Only a delivered order can be reviewed: the order is ' || v_status || '.');
  END IF;
END;
/

-- 6. automatic alert for the seller when a review arrives
CREATE OR REPLACE TRIGGER trg_review_alert
AFTER INSERT ON reviews
FOR EACH ROW
DECLARE
  v_seller products.seller_id%TYPE;
BEGIN
  SELECT MIN(p.seller_id) INTO v_seller
    FROM order_items oi JOIN products p ON p.product_id = oi.product_id
   WHERE oi.order_id = :NEW.order_id;
  INSERT INTO alerts (alert_type, order_id, seller_id, message)
  VALUES ('REVIEW_GIVEN', :NEW.order_id, v_seller,
          'New review for order ' || :NEW.order_id || ': ' || :NEW.rating || ' out of 5' ||
          CASE WHEN :NEW.rating <= 2 THEN ' (low rating)' ELSE '' END || '.');
END;
/

-- 7. history of reviews
CREATE OR REPLACE TRIGGER trg_audit_reviews
AFTER INSERT ON reviews
FOR EACH ROW
BEGIN
  pkg_audit.log_change('INSERT', 'reviews', :NEW.order_id, NULL,
    'rating=' || :NEW.rating);
END;
/