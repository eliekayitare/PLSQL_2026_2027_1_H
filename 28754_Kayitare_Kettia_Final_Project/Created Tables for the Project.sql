
-- Dataset: Global E-Commerce Sales Dataset 2021-2024 (10,000 orders, 26 columns)


-- 1. ROLES and USERS
CREATE TABLE roles (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name)
);

CREATE TABLE users (
  user_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  username    VARCHAR2(50) NOT NULL,
  role_id     NUMBER NOT NULL,
  is_active   CHAR(1) DEFAULT 'Y' NOT NULL,
  created_at  DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_users PRIMARY KEY (user_id),
  CONSTRAINT uq_users_username UNIQUE (username),
  CONSTRAINT fk_users_role FOREIGN KEY (role_id) REFERENCES roles (role_id),
  CONSTRAINT ck_users_active CHECK (is_active IN ('Y','N'))
);

-- 2. PLACES: regions and countries
CREATE TABLE regions (
  region_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  region_name  VARCHAR2(50) NOT NULL,
  CONSTRAINT pk_regions PRIMARY KEY (region_id),
  CONSTRAINT uq_regions_name UNIQUE (region_name)
);

CREATE TABLE countries (
  country_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  country_name  VARCHAR2(100) NOT NULL,
  region_id     NUMBER NOT NULL,
  CONSTRAINT pk_countries PRIMARY KEY (country_id),
  CONSTRAINT uq_countries_name UNIQUE (country_name),
  CONSTRAINT fk_countries_region FOREIGN KEY (region_id) REFERENCES regions (region_id)
);

-- 3. CUSTOMERS
CREATE TABLE customers (
  customer_id  VARCHAR2(20) NOT NULL,
  gender       VARCHAR2(10),
  user_id      NUMBER,
  CONSTRAINT pk_customers PRIMARY KEY (customer_id),
  CONSTRAINT fk_customers_user FOREIGN KEY (user_id) REFERENCES users (user_id),
  CONSTRAINT ck_customers_gender CHECK (gender IN ('Male','Female'))
);

-- 4. CATALOGUE: categories, sub-categories, sellers, products, stock
CREATE TABLE categories (
  category_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  category_name  VARCHAR2(100) NOT NULL,
  CONSTRAINT pk_categories PRIMARY KEY (category_id),
  CONSTRAINT uq_categories_name UNIQUE (category_name)
);

CREATE TABLE sub_categories (
  sub_category_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  sub_category_name  VARCHAR2(100) NOT NULL,
  category_id        NUMBER NOT NULL,
  CONSTRAINT pk_sub_categories PRIMARY KEY (sub_category_id),
  CONSTRAINT uq_sub_categories_name UNIQUE (sub_category_name),
  CONSTRAINT fk_subcat_category FOREIGN KEY (category_id) REFERENCES categories (category_id)
);

-- Sellers are NOT in the dataset: our own design (one seller store per sub-category)
CREATE TABLE sellers (
  seller_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  seller_name  VARCHAR2(150) NOT NULL,
  user_id      NUMBER,
  CONSTRAINT pk_sellers PRIMARY KEY (seller_id),
  CONSTRAINT uq_sellers_name UNIQUE (seller_name),
  CONSTRAINT fk_sellers_user FOREIGN KEY (user_id) REFERENCES users (user_id)
);

CREATE TABLE products (
  product_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  product_name      VARCHAR2(200) NOT NULL,
  sub_category_id   NUMBER NOT NULL,
  seller_id         NUMBER NOT NULL,
  CONSTRAINT pk_products PRIMARY KEY (product_id),
  CONSTRAINT uq_products_name UNIQUE (product_name),
  CONSTRAINT fk_products_subcat FOREIGN KEY (sub_category_id) REFERENCES sub_categories (sub_category_id),
  CONSTRAINT fk_products_seller FOREIGN KEY (seller_id) REFERENCES sellers (seller_id)
);

-- Stock is NOT in the dataset: our own design
CREATE TABLE stock (
  product_id          NUMBER NOT NULL,
  quantity_available  NUMBER DEFAULT 500 NOT NULL,
  low_stock_limit     NUMBER DEFAULT 20 NOT NULL,
  updated_at          DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_stock PRIMARY KEY (product_id),
  CONSTRAINT fk_stock_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT ck_stock_qty CHECK (quantity_available >= 0),
  CONSTRAINT ck_stock_limit CHECK (low_stock_limit >= 0)
);

-- 5. DELIVERY: shipping methods with a promised time (our own design)
CREATE TABLE shipping_methods (
  method_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  method_name    VARCHAR2(30) NOT NULL,
  promised_days  NUMBER(3) DEFAULT 15 NOT NULL,
  CONSTRAINT pk_shipping_methods PRIMARY KEY (method_id),
  CONSTRAINT uq_shipping_method_name UNIQUE (method_name),
  CONSTRAINT ck_ship_promised CHECK (promised_days >= 1)
);

-- 6. ORDERS, ORDER ITEMS, PAYMENTS
CREATE TABLE orders (
  order_id           VARCHAR2(20) NOT NULL,
  customer_id        VARCHAR2(20) NOT NULL,
  country_id         NUMBER NOT NULL,
  order_date         DATE NOT NULL,
  order_year         NUMBER(4) NOT NULL,
  order_month        NUMBER(2) NOT NULL,
  order_quarter      CHAR(2) NOT NULL,
  season             VARCHAR2(10) NOT NULL,
  customer_segment   VARCHAR2(10) NOT NULL,
  shipping_method_id NUMBER NOT NULL,
  shipping_cost      NUMBER(8,2) NOT NULL,
  shipping_days      NUMBER(3) NOT NULL,
  order_status       VARCHAR2(20) NOT NULL,
  CONSTRAINT pk_orders PRIMARY KEY (order_id),
  CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES customers (customer_id),
  CONSTRAINT fk_orders_country FOREIGN KEY (country_id) REFERENCES countries (country_id),
  CONSTRAINT fk_orders_shipping FOREIGN KEY (shipping_method_id) REFERENCES shipping_methods (method_id),
  CONSTRAINT ck_orders_month CHECK (order_month BETWEEN 1 AND 12),
  CONSTRAINT ck_orders_quarter CHECK (order_quarter IN ('Q1','Q2','Q3','Q4')),
  CONSTRAINT ck_orders_season CHECK (season IN ('Spring','Summer','Fall','Winter')),
  CONSTRAINT ck_orders_segment CHECK (customer_segment IN ('New','Regular','Premium','VIP')),
  CONSTRAINT ck_orders_ship_cost CHECK (shipping_cost >= 0),
  CONSTRAINT ck_orders_ship_days CHECK (shipping_days >= 1),
  CONSTRAINT ck_orders_status CHECK (order_status IN ('Delivered','Processing','Cancelled','Returned'))
);

CREATE TABLE order_items (
  order_id           VARCHAR2(20) NOT NULL,
  order_item_id      NUMBER DEFAULT 1 NOT NULL,
  product_id         NUMBER NOT NULL,
  quantity           NUMBER(4) NOT NULL,
  unit_price         NUMBER(10,2) NOT NULL,
  discount           NUMBER(3,2) DEFAULT 0 NOT NULL,
  revenue            NUMBER(12,2) NOT NULL,
  cost               NUMBER(12,2) NOT NULL,
  profit             NUMBER(12,2) NOT NULL,
  profit_margin_pct  NUMBER(6,2),
  CONSTRAINT pk_order_items PRIMARY KEY (order_id, order_item_id),
  CONSTRAINT fk_items_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT fk_items_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT ck_items_qty CHECK (quantity >= 1),
  CONSTRAINT ck_items_price CHECK (unit_price > 0),
  CONSTRAINT ck_items_discount CHECK (discount BETWEEN 0 AND 1),
  CONSTRAINT ck_items_revenue CHECK (revenue > 0),
  CONSTRAINT ck_items_cost CHECK (cost >= 0)
);

-- No UNIQUE on order_id
CREATE TABLE payments (
  payment_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  order_id        VARCHAR2(20) NOT NULL,
  payment_method  VARCHAR2(30) NOT NULL,
  payment_value   NUMBER(12,2) NOT NULL,
  paid_at         DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_payments PRIMARY KEY (payment_id),
  CONSTRAINT fk_payments_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT ck_payments_method CHECK (payment_method IN
    ('Debit Card','PayPal','Credit Card','Bank Transfer','Google Pay','Cash on Delivery','Apple Pay')),
  CONSTRAINT ck_payments_value CHECK (payment_value > 0)
);

-- 7. CONTROL TABLES: alerts, history, rejected rows
CREATE TABLE alerts (
  alert_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  alert_type   VARCHAR2(30) NOT NULL,
  order_id     VARCHAR2(20),
  product_id   NUMBER,
  seller_id    NUMBER,
  message      VARCHAR2(500) NOT NULL,
  is_read      CHAR(1) DEFAULT 'N' NOT NULL,
  created_at   DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT fk_alerts_order FOREIGN KEY (order_id) REFERENCES orders (order_id),
  CONSTRAINT fk_alerts_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_alerts_seller FOREIGN KEY (seller_id) REFERENCES sellers (seller_id),
  CONSTRAINT ck_alerts_type CHECK (alert_type IN
    ('LATE_DELIVERY','LOW_STOCK','ORDER_RETURNED','HIGH_VALUE_ORDER','PAYMENT_MISMATCH')),
  CONSTRAINT ck_alerts_read CHECK (is_read IN ('Y','N'))
);

CREATE TABLE audit_log (
  log_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  changed_by   VARCHAR2(100) NOT NULL,
  action       VARCHAR2(30) NOT NULL,
  table_name   VARCHAR2(50) NOT NULL,
  record_key   VARCHAR2(200),
  old_value    VARCHAR2(1000),
  new_value    VARCHAR2(1000),
  changed_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit_log PRIMARY KEY (log_id)
);


-- 8. STARTING DATA
INSERT INTO roles (role_name) VALUES ('CUSTOMER');
INSERT INTO roles (role_name) VALUES ('SELLER');
INSERT INTO roles (role_name) VALUES ('AUDITOR');

-- Promised delivery time per method: our design, the admin can change it (15 days to start)
INSERT INTO shipping_methods (method_name, promised_days) VALUES ('Overnight', 15);
INSERT INTO shipping_methods (method_name, promised_days) VALUES ('Express',   15);
INSERT INTO shipping_methods (method_name, promised_days) VALUES ('Standard',  15);
INSERT INTO shipping_methods (method_name, promised_days) VALUES ('Economy',   15);
COMMIT;
