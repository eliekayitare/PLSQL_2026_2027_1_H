-- 0. STAGING (raw CSV text, all 26 columns)
CREATE TABLE stg_ecommerce_sales (
  order_id VARCHAR2(50),  order_date VARCHAR2(30),  order_year VARCHAR2(10),
  order_month VARCHAR2(10), order_quarter VARCHAR2(10), season VARCHAR2(30),
  customer_id VARCHAR2(50), customer_gender VARCHAR2(30), customer_segment VARCHAR2(30),
  region VARCHAR2(100), country VARCHAR2(100), category VARCHAR2(100),
  sub_category VARCHAR2(100), product_name VARCHAR2(200), unit_price VARCHAR2(30),
  quantity VARCHAR2(30), discount VARCHAR2(30), revenue VARCHAR2(30),
  cost VARCHAR2(30), profit VARCHAR2(30), profit_margin_pct VARCHAR2(30),
  shipping_cost VARCHAR2(30), shipping_method VARCHAR2(50), shipping_days VARCHAR2(30),
  payment_method VARCHAR2(50), order_status VARCHAR2(30)
);

--and the rejected rows 
CREATE TABLE rejected_rows (
  reject_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  source_table  VARCHAR2(50) NOT NULL,
  source_key    VARCHAR2(200),
  reason        VARCHAR2(300) NOT NULL,
  raw_data      VARCHAR2(4000),
  rejected_at   DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_rejected_rows PRIMARY KEY (reject_id)
);