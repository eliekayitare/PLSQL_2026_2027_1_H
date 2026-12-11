-- =====================================================================
-- 01_create_tables.sql
-- Food Product Safety and Nutrition Monitoring System
-- Student: KIBIBI CONSOLEE (20251SEN208)   Course: INSY 8311
-- Run as: FOOD_ADMIN on XEPDB1
-- Creates all tables (parents before children).
-- =====================================================================

-- ---------- HEALTH PROFILES (innovation: personal advice) ------------
CREATE TABLE health_profiles (
  profile_code   VARCHAR2(20) NOT NULL,
  description    VARCHAR2(200),
  sugar_limit_g  NUMBER(6,2) NOT NULL,
  salt_limit_g   NUMBER(6,2) NOT NULL,
  CONSTRAINT pk_health_profiles PRIMARY KEY (profile_code),
  CONSTRAINT ck_hp_sugar CHECK (sugar_limit_g BETWEEN 0 AND 100),
  CONSTRAINT ck_hp_salt  CHECK (salt_limit_g  BETWEEN 0 AND 100)
);

-- ---------- USERS AND ROLES -----------------------------------------
CREATE TABLE roles (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name),
  CONSTRAINT ck_roles_name CHECK (role_name IN ('INSPECTOR','NUTRITIONIST','CONSUMER','ADMIN'))
);

CREATE TABLE users (
  user_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  username       VARCHAR2(50)  NOT NULL,
  full_name      VARCHAR2(100) NOT NULL,
  role_id        NUMBER NOT NULL,
  is_active      CHAR(1) DEFAULT 'Y' NOT NULL,
  created_on     DATE DEFAULT SYSDATE,
  health_profile VARCHAR2(20) DEFAULT 'HEALTHY' NOT NULL,
  CONSTRAINT pk_users PRIMARY KEY (user_id),
  CONSTRAINT uq_users_username UNIQUE (username),
  CONSTRAINT fk_users_role FOREIGN KEY (role_id) REFERENCES roles (role_id),
  CONSTRAINT fk_users_profile FOREIGN KEY (health_profile) REFERENCES health_profiles (profile_code),
  CONSTRAINT ck_users_active CHECK (is_active IN ('Y','N'))
);

-- ---------- REFERENCE TABLES ----------------------------------------
CREATE TABLE brands (
  brand_id NUMBER GENERATED ALWAYS AS IDENTITY,
  brand_name VARCHAR2(200 CHAR) NOT NULL,
  CONSTRAINT pk_brands PRIMARY KEY (brand_id),
  CONSTRAINT uq_brands_name UNIQUE (brand_name)
);

CREATE TABLE categories (
  category_id NUMBER GENERATED ALWAYS AS IDENTITY,
  category_name VARCHAR2(200 CHAR) NOT NULL,
  CONSTRAINT pk_categories PRIMARY KEY (category_id),
  CONSTRAINT uq_categories_name UNIQUE (category_name)
);

CREATE TABLE countries (
  country_id NUMBER GENERATED ALWAYS AS IDENTITY,
  country_name VARCHAR2(100 CHAR) NOT NULL,
  CONSTRAINT pk_countries PRIMARY KEY (country_id),
  CONSTRAINT uq_countries_name UNIQUE (country_name)
);

CREATE TABLE labels (
  label_id NUMBER GENERATED ALWAYS AS IDENTITY,
  label_name VARCHAR2(200 CHAR) NOT NULL,
  CONSTRAINT pk_labels PRIMARY KEY (label_id),
  CONSTRAINT uq_labels_name UNIQUE (label_name)
);

CREATE TABLE additives (
  additive_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  e_code        VARCHAR2(30)  NOT NULL,
  additive_name VARCHAR2(200 CHAR),
  is_flagged    CHAR(1) DEFAULT 'N' NOT NULL,
  flag_reason   VARCHAR2(300),
  CONSTRAINT pk_additives PRIMARY KEY (additive_id),
  CONSTRAINT uq_additives_code UNIQUE (e_code),
  CONSTRAINT ck_additives_flag CHECK (is_flagged IN ('Y','N'))
);

CREATE TABLE nutriscore_grades (
  grade       CHAR(1) NOT NULL,
  description VARCHAR2(100),
  CONSTRAINT pk_nutriscore PRIMARY KEY (grade),
  CONSTRAINT ck_nutriscore CHECK (grade IN ('A','B','C','D','E'))
);

-- ---------- PRODUCTS AND NUTRITION ----------------------------------
CREATE TABLE products (
  product_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  barcode         VARCHAR2(30)  NOT NULL,
  product_name    VARCHAR2(500 CHAR) NOT NULL,
  brand_id        NUMBER,
  is_local        CHAR(1) DEFAULT 'N' NOT NULL,   -- made in Rwanda (manufacturing_places)
  sold_in_rwanda  CHAR(1) DEFAULT 'N' NOT NULL,   -- sold in Rwanda (countries)
  added_date      DATE,
  CONSTRAINT pk_products PRIMARY KEY (product_id),
  CONSTRAINT uq_products_barcode UNIQUE (barcode),
  CONSTRAINT fk_products_brand FOREIGN KEY (brand_id) REFERENCES brands (brand_id),
  CONSTRAINT ck_products_local CHECK (is_local IN ('Y','N')),
  CONSTRAINT ck_products_sold  CHECK (sold_in_rwanda IN ('Y','N'))
);

CREATE TABLE nutrition_values (
  product_id  NUMBER NOT NULL,
  energy_kcal NUMBER(7,2) NOT NULL,
  fat_g       NUMBER(6,2) NOT NULL,
  sugar_g     NUMBER(6,2) NOT NULL,
  salt_g      NUMBER(6,2) NOT NULL,
  grade       CHAR(1),
  CONSTRAINT pk_nutrition PRIMARY KEY (product_id),
  CONSTRAINT fk_nutrition_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_nutrition_grade FOREIGN KEY (grade) REFERENCES nutriscore_grades (grade),
  CONSTRAINT ck_nut_fat    CHECK (fat_g   BETWEEN 0 AND 100),
  CONSTRAINT ck_nut_sugar  CHECK (sugar_g BETWEEN 0 AND 100),
  CONSTRAINT ck_nut_salt   CHECK (salt_g  BETWEEN 0 AND 100),
  CONSTRAINT ck_nut_energy CHECK (energy_kcal BETWEEN 0 AND 1000)
);

-- ---------- LINK TABLES (many-to-many) ------------------------------
CREATE TABLE product_categories (
  product_id NUMBER NOT NULL, category_id NUMBER NOT NULL,
  CONSTRAINT pk_prod_cat PRIMARY KEY (product_id, category_id),
  CONSTRAINT fk_pc_product  FOREIGN KEY (product_id)  REFERENCES products (product_id),
  CONSTRAINT fk_pc_category FOREIGN KEY (category_id) REFERENCES categories (category_id)
);

CREATE TABLE product_countries (
  product_id NUMBER NOT NULL, country_id NUMBER NOT NULL,
  CONSTRAINT pk_prod_ctry PRIMARY KEY (product_id, country_id),
  CONSTRAINT fk_pcy_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_pcy_country FOREIGN KEY (country_id) REFERENCES countries (country_id)
);

CREATE TABLE product_labels (
  product_id NUMBER NOT NULL, label_id NUMBER NOT NULL,
  CONSTRAINT pk_prod_label PRIMARY KEY (product_id, label_id),
  CONSTRAINT fk_pl_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_pl_label   FOREIGN KEY (label_id)   REFERENCES labels (label_id)
);

CREATE TABLE product_additives (
  product_id NUMBER NOT NULL, additive_id NUMBER NOT NULL,
  CONSTRAINT pk_prod_add PRIMARY KEY (product_id, additive_id),
  CONSTRAINT fk_pa_product  FOREIGN KEY (product_id)  REFERENCES products (product_id),
  CONSTRAINT fk_pa_additive FOREIGN KEY (additive_id) REFERENCES additives (additive_id)
);

-- ---------- LIMITS, ALERTS, NOTES -----------------------------------
CREATE TABLE nutrient_limits (
  nutrient_code  VARCHAR2(10) NOT NULL,
  max_g_per_100g NUMBER(6,2) NOT NULL,
  updated_by     NUMBER,
  updated_on     DATE DEFAULT SYSDATE,
  CONSTRAINT pk_limits PRIMARY KEY (nutrient_code),
  CONSTRAINT fk_limits_user FOREIGN KEY (updated_by) REFERENCES users (user_id),
  CONSTRAINT ck_limits_code CHECK (nutrient_code IN ('SUGAR','SALT','FAT')),
  CONSTRAINT ck_limits_val  CHECK (max_g_per_100g BETWEEN 0 AND 100)
);

CREATE TABLE limit_history (
  history_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  nutrient_code VARCHAR2(10) NOT NULL,
  old_value     NUMBER(6,2),
  new_value     NUMBER(6,2),
  changed_by    NUMBER,
  changed_on    DATE DEFAULT SYSDATE,
  CONSTRAINT pk_limit_hist PRIMARY KEY (history_id),
  CONSTRAINT fk_lh_user FOREIGN KEY (changed_by) REFERENCES users (user_id)
);

CREATE TABLE alerts (
  alert_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  product_id   NUMBER NOT NULL,
  alert_type   VARCHAR2(10) NOT NULL,
  message      VARCHAR2(300),
  status       VARCHAR2(10) DEFAULT 'OPEN' NOT NULL,
  created_on   DATE DEFAULT SYSDATE,
  closed_by    NUMBER,
  closed_on    DATE,
  closing_note VARCHAR2(500),
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT fk_alerts_product FOREIGN KEY (product_id) REFERENCES products (product_id),
  CONSTRAINT fk_alerts_user FOREIGN KEY (closed_by) REFERENCES users (user_id),
  CONSTRAINT ck_alerts_type CHECK (alert_type IN ('SUGAR','SALT','FAT','ADDITIVE')),
  CONSTRAINT ck_alerts_status CHECK (status IN ('OPEN','CLOSED')),
  CONSTRAINT ck_alerts_closed CHECK (status = 'OPEN'
    OR (closed_by IS NOT NULL AND closing_note IS NOT NULL))   -- rule 4
);

CREATE TABLE inspection_notes (
  note_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  product_id   NUMBER NOT NULL,
  inspector_id NUMBER NOT NULL,
  note_text    VARCHAR2(500 CHAR) NOT NULL,
  note_date    DATE DEFAULT SYSDATE,
  CONSTRAINT pk_inspection_notes PRIMARY KEY (note_id),
  CONSTRAINT fk_in_product   FOREIGN KEY (product_id)   REFERENCES products (product_id),
  CONSTRAINT fk_in_inspector FOREIGN KEY (inspector_id) REFERENCES users (user_id)
);

-- ---------- HISTORY, CONSUMER, PREDICTION ---------------------------
CREATE TABLE audit_log (
  log_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id     NUMBER,
  action      VARCHAR2(100) NOT NULL,
  details     VARCHAR2(500),
  action_time DATE DEFAULT SYSDATE,
  CONSTRAINT pk_audit PRIMARY KEY (log_id)
);

CREATE TABLE watchlist (
  user_id NUMBER NOT NULL, product_id NUMBER NOT NULL,
  added_on DATE DEFAULT SYSDATE,
  CONSTRAINT pk_watchlist PRIMARY KEY (user_id, product_id),
  CONSTRAINT fk_wl_user    FOREIGN KEY (user_id)    REFERENCES users (user_id),
  CONSTRAINT fk_wl_product FOREIGN KEY (product_id) REFERENCES products (product_id)
);

CREATE TABLE predictions (
  prediction_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  target_year     NUMBER(4) NOT NULL,
  method_name     VARCHAR2(30) NOT NULL,
  predicted_share NUMBER(6,2),
  created_on      DATE DEFAULT SYSDATE,
  actual_share    NUMBER(6,2),
  abs_error       NUMBER(6,2),
  kind            VARCHAR2(10) DEFAULT 'FORECAST' NOT NULL,
  CONSTRAINT pk_predictions PRIMARY KEY (prediction_id),
  CONSTRAINT uq_pred UNIQUE (target_year, method_name, kind)
);

-- ---------- STAGING AND REJECTED ROWS -------------------------------
-- All text on purpose: the raw file is loaded exactly as it is.
CREATE TABLE stg_products (
  code VARCHAR2(100), product_name VARCHAR2(1000), brands VARCHAR2(1000),
  categories_en VARCHAR2(4000), countries_en VARCHAR2(2000),
  manufacturing_places VARCHAR2(1000), labels_en VARCHAR2(2000),
  created_datetime VARCHAR2(50), energy_100g VARCHAR2(50),
  fat_100g VARCHAR2(50), sugars_100g VARCHAR2(50), salt_100g VARCHAR2(50),
  additives_n VARCHAR2(20), additives_en VARCHAR2(4000),
  additives_tags VARCHAR2(4000), nutriscore_grade VARCHAR2(50)
);

CREATE TABLE rejected_rows (
  reject_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  barcode      VARCHAR2(100),
  product_name VARCHAR2(500 CHAR),
  reason       VARCHAR2(300) NOT NULL,
  rejected_on  DATE DEFAULT SYSDATE,
  CONSTRAINT pk_rejected PRIMARY KEY (reject_id)
);