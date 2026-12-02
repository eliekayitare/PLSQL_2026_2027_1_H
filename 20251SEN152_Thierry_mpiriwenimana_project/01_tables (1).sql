
CREATE TABLE stg_shipments (
  id VARCHAR2(50), project_code VARCHAR2(100), pq_no VARCHAR2(100),
  po_so_no VARCHAR2(100), asn_dn_no VARCHAR2(100), country VARCHAR2(255),
  managed_by VARCHAR2(255), fulfill_via VARCHAR2(255),
  vendor_inco_term VARCHAR2(100), shipment_mode VARCHAR2(100),
  pq_first_sent_to_client_date VARCHAR2(100),
  po_sent_to_vendor_date VARCHAR2(100),
  scheduled_delivery_date VARCHAR2(100),
  delivered_to_client_date VARCHAR2(100),
  delivery_recorded_date VARCHAR2(100), product_group VARCHAR2(100),
  sub_classification VARCHAR2(255), vendor VARCHAR2(255),
  item_description VARCHAR2(255), molecule_test_type VARCHAR2(255),
  brand VARCHAR2(255), dosage VARCHAR2(255), dosage_form VARCHAR2(255),
  unit_of_measure_per_pack VARCHAR2(50), line_item_quantity VARCHAR2(50),
  line_item_value VARCHAR2(50), pack_price VARCHAR2(50),
  unit_price VARCHAR2(50), manufacturing_site VARCHAR2(255),
  first_line_designation VARCHAR2(20), weight_kilograms VARCHAR2(255),
  freight_cost_usd VARCHAR2(255), line_item_insurance_usd VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET UTF8
    SKIP 1
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('shipments_raw.csv')
) REJECT LIMIT UNLIMITED;

CREATE TABLE stg_inflation (
  country_name VARCHAR2(255), country_code VARCHAR2(20),
  region VARCHAR2(255), income_group VARCHAR2(100),
  year VARCHAR2(10), indicator VARCHAR2(50), value VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET UTF8
    SKIP 1
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('inflation_raw.csv')
) REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- B) USERS AND ROLES  (tables 1-2)
-- ---------------------------------------------------------------------
CREATE TABLE roles (
  role_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name   VARCHAR2(30)  NOT NULL,
  description VARCHAR2(200),
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name),
  CONSTRAINT ck_roles_name CHECK (role_name IN ('ADMIN','ANALYST','PHARMACIST'))
);

CREATE TABLE app_users (
  user_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  username   VARCHAR2(50)  NOT NULL,
  full_name  VARCHAR2(100) NOT NULL,
  role_id    NUMBER        NOT NULL,
  is_active  CHAR(1) DEFAULT 'Y' NOT NULL,
  created_at DATE    DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_app_users PRIMARY KEY (user_id),
  CONSTRAINT uq_app_users_name UNIQUE (username),
  CONSTRAINT fk_users_role FOREIGN KEY (role_id) REFERENCES roles(role_id),
  CONSTRAINT ck_users_active CHECK (is_active IN ('Y','N'))
);

-- ---------------------------------------------------------------------
-- C) LOOKUP TABLES  (tables 3-7)
-- ---------------------------------------------------------------------
CREATE TABLE countries (
  country_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  country_name VARCHAR2(100) NOT NULL,
  country_code VARCHAR2(10),
  region       VARCHAR2(100),
  income_group VARCHAR2(50),
  CONSTRAINT pk_countries PRIMARY KEY (country_id),
  CONSTRAINT uq_countries_name UNIQUE (country_name)
);

CREATE TABLE vendors (
  vendor_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  vendor_name VARCHAR2(150) NOT NULL,
  CONSTRAINT pk_vendors PRIMARY KEY (vendor_id),
  CONSTRAINT uq_vendors_name UNIQUE (vendor_name)
);

CREATE TABLE manufacturing_sites (
  site_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  site_name VARCHAR2(200) NOT NULL,
  CONSTRAINT pk_sites PRIMARY KEY (site_id),
  CONSTRAINT uq_sites_name UNIQUE (site_name)
);

CREATE TABLE product_groups (
  group_code  VARCHAR2(10) NOT NULL,      -- ARV, HRDT, ANTM, ACT, MRDT
  description VARCHAR2(200),
  CONSTRAINT pk_product_groups PRIMARY KEY (group_code)
);

CREATE TABLE products (
  product_id         NUMBER GENERATED ALWAYS AS IDENTITY,
  group_code         VARCHAR2(10)  NOT NULL,
  item_description   VARCHAR2(255) NOT NULL,
  molecule_test_type VARCHAR2(255),
  brand              VARCHAR2(100),
  dosage             VARCHAR2(100),
  dosage_form        VARCHAR2(100),
  sub_classification VARCHAR2(100),
  CONSTRAINT pk_products PRIMARY KEY (product_id),
  CONSTRAINT fk_products_group FOREIGN KEY (group_code)
    REFERENCES product_groups(group_code),
  CONSTRAINT uq_products UNIQUE (item_description, dosage, dosage_form)
);

-- ---------------------------------------------------------------------
-- D) MAIN DATA  (tables 8-9)
--    One row = one shipment line from the source file (keeps source id).
-- ---------------------------------------------------------------------
CREATE TABLE shipments (
  shipment_id        NUMBER        NOT NULL,         -- = source "id"
  project_code       VARCHAR2(50),
  po_so_no           VARCHAR2(50),
  asn_dn_no          VARCHAR2(50),
  country_id         NUMBER        NOT NULL,
  vendor_id          NUMBER        NOT NULL,
  site_id            NUMBER,
  product_id         NUMBER        NOT NULL,
  shipment_mode      VARCHAR2(20),                   -- NULL allowed: 360 missing
  fulfill_via        VARCHAR2(20),
  vendor_inco_term   VARCHAR2(30),
  scheduled_date     DATE,
  delivered_date     DATE,
  delay_days         NUMBER,                         -- filled by trigger
  status             VARCHAR2(10)  NOT NULL,         -- set by trigger
  quantity           NUMBER(12)    NOT NULL,
  pack_price         NUMBER(12,2),
  unit_price         NUMBER(12,4)  NOT NULL,
  line_value         NUMBER(14,2),
  weight_kg          NUMBER(12,2),                   -- NULL if text in source
  freight_cost_usd   NUMBER(14,2),                   -- NULL if text in source
  freight_note       VARCHAR2(100),                  -- keeps the original text
  insurance_usd      NUMBER(12,2),
  created_by         NUMBER,
  created_at         DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_shipments PRIMARY KEY (shipment_id),
  CONSTRAINT fk_ship_country FOREIGN KEY (country_id) REFERENCES countries(country_id),
  CONSTRAINT fk_ship_vendor  FOREIGN KEY (vendor_id)  REFERENCES vendors(vendor_id),
  CONSTRAINT fk_ship_site    FOREIGN KEY (site_id)    REFERENCES manufacturing_sites(site_id),
  CONSTRAINT fk_ship_product FOREIGN KEY (product_id) REFERENCES products(product_id),
  CONSTRAINT fk_ship_user    FOREIGN KEY (created_by) REFERENCES app_users(user_id),
  CONSTRAINT ck_ship_mode    CHECK (shipment_mode IN ('Air','Air Charter','Ocean','Truck')),
  CONSTRAINT ck_ship_status  CHECK (status IN ('PENDING','DELIVERED','DELAYED')),
  CONSTRAINT ck_ship_qty     CHECK (quantity > 0),
  CONSTRAINT ck_ship_price   CHECK (unit_price > 0),
  CONSTRAINT ck_ship_freight CHECK (freight_cost_usd IS NULL OR freight_cost_usd >= 0)
);
CREATE INDEX ix_ship_country ON shipments(country_id);
CREATE INDEX ix_ship_vendor  ON shipments(vendor_id);
CREATE INDEX ix_ship_product ON shipments(product_id);

CREATE TABLE inflation_rates (
  inflation_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  country_id     NUMBER       NOT NULL,
  year           NUMBER(4)    NOT NULL,
  inflation_pct  NUMBER(10,4) NOT NULL,
  CONSTRAINT pk_inflation PRIMARY KEY (inflation_id),
  CONSTRAINT uq_inflation UNIQUE (country_id, year),
  CONSTRAINT fk_infl_country FOREIGN KEY (country_id) REFERENCES countries(country_id),
  CONSTRAINT ck_infl_year CHECK (year BETWEEN 1960 AND 2100)
);

-- ---------------------------------------------------------------------
-- E) PREDICTION, ALERTS, HISTORY, LOAD REPORT  (tables 10-14)
-- ---------------------------------------------------------------------
CREATE TABLE price_forecasts (
  forecast_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  group_code      VARCHAR2(10) NOT NULL,
  forecast_year   NUMBER(4)    NOT NULL,
  method          VARCHAR2(20) NOT NULL,     -- two methods to compare
  predicted_price NUMBER(12,4) NOT NULL,
  mae             NUMBER(12,4),              -- error measured on past years
  created_by      NUMBER,
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_forecasts PRIMARY KEY (forecast_id),
  CONSTRAINT fk_fc_group FOREIGN KEY (group_code) REFERENCES product_groups(group_code),
  CONSTRAINT fk_fc_user  FOREIGN KEY (created_by) REFERENCES app_users(user_id),
  CONSTRAINT ck_fc_method CHECK (method IN ('MOVING_AVG','LINEAR_REG')),
  CONSTRAINT ck_fc_price  CHECK (predicted_price > 0)
);

CREATE TABLE alerts (
  alert_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  alert_type   VARCHAR2(30)  NOT NULL,       -- PRICE_SPIKE, DELAY, FORECAST_RISE
  shipment_id  NUMBER,
  product_id   NUMBER,
  message      VARCHAR2(400) NOT NULL,
  severity     VARCHAR2(10)  DEFAULT 'MEDIUM' NOT NULL,
  status       VARCHAR2(10)  DEFAULT 'OPEN'   NOT NULL,
  created_at   DATE DEFAULT SYSDATE NOT NULL,
  resolved_by  NUMBER,
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT fk_alert_ship FOREIGN KEY (shipment_id) REFERENCES shipments(shipment_id),
  CONSTRAINT fk_alert_prod FOREIGN KEY (product_id)  REFERENCES products(product_id),
  CONSTRAINT fk_alert_user FOREIGN KEY (resolved_by) REFERENCES app_users(user_id),
  CONSTRAINT ck_alert_sev  CHECK (severity IN ('LOW','MEDIUM','HIGH')),
  CONSTRAINT ck_alert_stat CHECK (status IN ('OPEN','RESOLVED'))
);

CREATE TABLE audit_log (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  table_name  VARCHAR2(30) NOT NULL,
  record_id   VARCHAR2(50),
  action      VARCHAR2(10) NOT NULL,
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_by  VARCHAR2(50),
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit PRIMARY KEY (audit_id),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE','DENIED'))
);

CREATE TABLE load_report (
  load_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  source_name    VARCHAR2(50) NOT NULL,      -- SHIPMENTS or INFLATION
  rows_read      NUMBER,
  rows_loaded    NUMBER,
  rows_rejected  NUMBER,
  started_at     TIMESTAMP DEFAULT SYSTIMESTAMP,
  finished_at    TIMESTAMP,
  run_by         VARCHAR2(50),
  CONSTRAINT pk_load_report PRIMARY KEY (load_id)
);

CREATE TABLE rejected_rows (
  reject_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  load_id       NUMBER NOT NULL,
  source_name   VARCHAR2(50) NOT NULL,
  source_row_id VARCHAR2(50),
  reason        VARCHAR2(400) NOT NULL,
  raw_data      VARCHAR2(4000),              -- the full original row as text
  rejected_at   TIMESTAMP DEFAULT SYSTIMESTAMP,
  CONSTRAINT pk_rejected PRIMARY KEY (reject_id),
  CONSTRAINT fk_rej_load FOREIGN KEY (load_id) REFERENCES load_report(load_id)
);

-- ---------------------------------------------------------------------
-- F) STARTER DATA
-- ---------------------------------------------------------------------
INSERT INTO roles (role_name, description) VALUES ('ADMIN','Manages users and reads audit log');
INSERT INTO roles (role_name, description) VALUES ('ANALYST','Loads and cleans data, runs forecasts');
INSERT INTO roles (role_name, description) VALUES ('PHARMACIST','Views shipments, forecasts and alerts');
INSERT INTO product_groups VALUES ('ARV',  'Antiretroviral medicines');
INSERT INTO product_groups VALUES ('HRDT', 'HIV rapid diagnostic tests');
INSERT INTO product_groups VALUES ('ANTM', 'Anti-malarial medicines');
INSERT INTO product_groups VALUES ('ACT',  'Artemisinin combination therapy');
INSERT INTO product_groups VALUES ('MRDT', 'Malaria rapid diagnostic tests');
COMMIT;
