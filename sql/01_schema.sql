-- =====================================================================
-- INSY 8311 Final Project - Phase 1: Database design
-- Weather-Index Crop Insurance, Rwanda
-- Oracle 12c+ (identity columns). Run as your own schema user.
-- Naming: PK_, FK_, UQ_, CK_ prefixes. Simulated data is flagged.
-- =====================================================================

-- ---------- Access ----------
CREATE TABLE role (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_role PRIMARY KEY (role_id),
  CONSTRAINT uq_role_name UNIQUE (role_name),
  CONSTRAINT ck_role_name CHECK (role_name IN
    ('FARMER','MANAGER','UNDERWRITER','CLAIMS_OFFICER','ADMIN'))
);

-- ---------- Geography ----------
CREATE TABLE district_location (
  district_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name VARCHAR2(60) NOT NULL,
  province      VARCHAR2(40),
  latitude      NUMBER(8,5)  NOT NULL,
  longitude     NUMBER(8,5)  NOT NULL,
  CONSTRAINT pk_district PRIMARY KEY (district_id),
  CONSTRAINT uq_district_name UNIQUE (district_name),
  -- Rwanda lies roughly between lat -3 to -1 and lon 28.8 to 30.9
  CONSTRAINT ck_dist_lat CHECK (latitude  BETWEEN -3.2 AND -0.9),
  CONSTRAINT ck_dist_lon CHECK (longitude BETWEEN 28.8 AND 31.0)
);

-- ---------- People ----------
CREATE TABLE cooperative (
  cooperative_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  coop_name        VARCHAR2(100) NOT NULL,
  district_id      NUMBER NOT NULL,
  is_simulated     CHAR(1) DEFAULT 'Y' NOT NULL,
  CONSTRAINT pk_cooperative PRIMARY KEY (cooperative_id),
  CONSTRAINT uq_coop_name UNIQUE (coop_name),
  CONSTRAINT fk_coop_district FOREIGN KEY (district_id)
    REFERENCES district_location (district_id),
  CONSTRAINT ck_coop_sim CHECK (is_simulated IN ('Y','N'))
);

CREATE TABLE farmer (
  farmer_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  full_name       VARCHAR2(120) NOT NULL,
  phone           VARCHAR2(20),
  cooperative_id  NUMBER NOT NULL,
  district_id     NUMBER NOT NULL,
  registered_on   DATE DEFAULT SYSDATE NOT NULL,
  is_simulated    CHAR(1) DEFAULT 'Y' NOT NULL,
  CONSTRAINT pk_farmer PRIMARY KEY (farmer_id),
  CONSTRAINT fk_farmer_coop FOREIGN KEY (cooperative_id)
    REFERENCES cooperative (cooperative_id),
  CONSTRAINT fk_farmer_district FOREIGN KEY (district_id)
    REFERENCES district_location (district_id),
  CONSTRAINT ck_farmer_sim CHECK (is_simulated IN ('Y','N'))
);

CREATE TABLE user_account (
  user_id         NUMBER GENERATED ALWAYS AS IDENTITY,
  username        VARCHAR2(50) NOT NULL,
  password_hash   VARCHAR2(128) NOT NULL,
  role_id         NUMBER NOT NULL,
  farmer_id       NUMBER,      -- set when the user IS a farmer (rule 5, rule 7)
  cooperative_id  NUMBER,      -- set for managers (rule 7)
  is_active       CHAR(1) DEFAULT 'Y' NOT NULL,
  created_at      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_user PRIMARY KEY (user_id),
  CONSTRAINT uq_username UNIQUE (username),
  CONSTRAINT uq_user_farmer UNIQUE (farmer_id),
  CONSTRAINT fk_user_role FOREIGN KEY (role_id) REFERENCES role (role_id),
  CONSTRAINT fk_user_farmer FOREIGN KEY (farmer_id) REFERENCES farmer (farmer_id),
  CONSTRAINT fk_user_coop FOREIGN KEY (cooperative_id)
    REFERENCES cooperative (cooperative_id),
  CONSTRAINT ck_user_active CHECK (is_active IN ('Y','N'))
);

-- ---------- Products and seasons ----------
CREATE TABLE crop (
  crop_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  crop_name  VARCHAR2(50) NOT NULL,
  CONSTRAINT pk_crop PRIMARY KEY (crop_id),
  CONSTRAINT uq_crop_name UNIQUE (crop_name)
);

CREATE TABLE season (
  season_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  season_code  VARCHAR2(10) NOT NULL,   -- e.g. 'A','B','C'
  season_year  NUMBER(4)    NOT NULL,
  start_date   DATE NOT NULL,
  end_date     DATE NOT NULL,
  CONSTRAINT pk_season PRIMARY KEY (season_id),
  CONSTRAINT uq_season UNIQUE (season_code, season_year),
  CONSTRAINT ck_season_dates CHECK (end_date > start_date),
  CONSTRAINT ck_season_code CHECK (season_code IN ('A','B','C'))
);

CREATE TABLE product (
  product_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  product_name    VARCHAR2(100) NOT NULL,
  created_by      NUMBER NOT NULL,      -- underwriter user_id
  created_at      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_product PRIMARY KEY (product_id),
  CONSTRAINT uq_product_name UNIQUE (product_name),
  CONSTRAINT fk_product_user FOREIGN KEY (created_by) REFERENCES user_account (user_id)
);

CREATE TABLE product_term (
  term_id          NUMBER GENERATED ALWAYS AS IDENTITY,
  product_id       NUMBER NOT NULL,
  season_id        NUMBER NOT NULL,
  trigger_mm       NUMBER(7,2) NOT NULL,   -- pays if season rainfall < trigger
  exit_mm          NUMBER(7,2) NOT NULL,   -- full payout at or below exit
  max_sum_insured  NUMBER(12,2) NOT NULL,
  payout_cap_pct   NUMBER(5,2) DEFAULT 100 NOT NULL,
  CONSTRAINT pk_product_term PRIMARY KEY (term_id),
  CONSTRAINT uq_term UNIQUE (product_id, season_id),
  CONSTRAINT fk_term_product FOREIGN KEY (product_id) REFERENCES product (product_id),
  CONSTRAINT fk_term_season  FOREIGN KEY (season_id)  REFERENCES season (season_id),
  CONSTRAINT ck_term_levels CHECK (exit_mm >= 0 AND exit_mm < trigger_mm),
  CONSTRAINT ck_term_sum CHECK (max_sum_insured > 0),
  CONSTRAINT ck_term_cap CHECK (payout_cap_pct > 0 AND payout_cap_pct <= 100)
);

-- ---------- Policy and claim ----------
CREATE TABLE policy (
  policy_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  farmer_id      NUMBER NOT NULL,
  crop_id        NUMBER NOT NULL,
  term_id        NUMBER NOT NULL,        -- gives product + season
  season_id      NUMBER NOT NULL,        -- kept for the unique rule 1
  district_id    NUMBER NOT NULL,        -- which rainfall series applies
  sum_insured    NUMBER(12,2) NOT NULL,
  purchase_date  DATE DEFAULT SYSDATE NOT NULL,
  status         VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL,
  is_simulated   CHAR(1) DEFAULT 'Y' NOT NULL,
  CONSTRAINT pk_policy PRIMARY KEY (policy_id),
  CONSTRAINT uq_policy_rule1 UNIQUE (farmer_id, crop_id, season_id),
  CONSTRAINT fk_policy_farmer   FOREIGN KEY (farmer_id)   REFERENCES farmer (farmer_id),
  CONSTRAINT fk_policy_crop     FOREIGN KEY (crop_id)     REFERENCES crop (crop_id),
  CONSTRAINT fk_policy_term     FOREIGN KEY (term_id)     REFERENCES product_term (term_id),
  CONSTRAINT fk_policy_season   FOREIGN KEY (season_id)   REFERENCES season (season_id),
  CONSTRAINT fk_policy_district FOREIGN KEY (district_id) REFERENCES district_location (district_id),
  CONSTRAINT ck_policy_sum CHECK (sum_insured > 0),
  CONSTRAINT ck_policy_status CHECK (status IN ('ACTIVE','CLOSED','CANCELLED')),
  CONSTRAINT ck_policy_sim CHECK (is_simulated IN ('Y','N'))
);
-- "bought before season starts" compares to season.start_date: needs a trigger.

CREATE TABLE claim (
  claim_id          NUMBER GENERATED ALWAYS AS IDENTITY,
  policy_id         NUMBER NOT NULL,
  season_rainfall_mm NUMBER(8,2) NOT NULL,
  -- snapshot of terms used, protects the audit trail if terms change
  trigger_mm        NUMBER(7,2) NOT NULL,
  exit_mm           NUMBER(7,2) NOT NULL,
  sum_insured       NUMBER(12,2) NOT NULL,
  payout_amount     NUMBER(12,2) NOT NULL,
  status            VARCHAR2(10) DEFAULT 'PENDING' NOT NULL,
  explanation       VARCHAR2(1000) NOT NULL,   -- plain-language reason
  decided_by        NUMBER,
  decision_reason   VARCHAR2(500),
  created_at        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  decided_at        TIMESTAMP,
  CONSTRAINT pk_claim PRIMARY KEY (claim_id),
  CONSTRAINT uq_claim_policy UNIQUE (policy_id),            -- rule 3
  CONSTRAINT fk_claim_policy FOREIGN KEY (policy_id) REFERENCES policy (policy_id),
  CONSTRAINT fk_claim_decider FOREIGN KEY (decided_by) REFERENCES user_account (user_id),
  CONSTRAINT ck_claim_status CHECK (status IN ('PENDING','APPROVED','REJECTED')),
  CONSTRAINT ck_claim_payout CHECK (payout_amount >= 0 AND payout_amount <= sum_insured), -- rule 4
  CONSTRAINT ck_claim_below  CHECK (season_rainfall_mm < trigger_mm),                      -- rule 3
  CONSTRAINT ck_claim_decision CHECK (
    (status = 'PENDING' AND decided_by IS NULL)
    OR (status IN ('APPROVED','REJECTED') AND decided_by IS NOT NULL
        AND decision_reason IS NOT NULL AND decided_at IS NOT NULL))
);

-- ---------- Rainfall data pipeline ----------
-- Staging: loose text types so no row fails on load
CREATE TABLE rainfall_staging (
  stg_id         NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name  VARCHAR2(100),
  obs_date       VARCHAR2(30),
  precipitation  VARCHAR2(30),
  loaded_at      TIMESTAMP DEFAULT SYSTIMESTAMP,
  CONSTRAINT pk_rain_stg PRIMARY KEY (stg_id)
);

CREATE TABLE rainfall_daily (
  rain_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  district_id  NUMBER NOT NULL,
  obs_date     DATE   NOT NULL,
  rain_mm      NUMBER(7,2) NOT NULL,
  CONSTRAINT pk_rain_daily PRIMARY KEY (rain_id),
  CONSTRAINT uq_rain_day UNIQUE (district_id, obs_date),
  CONSTRAINT fk_rain_district FOREIGN KEY (district_id) REFERENCES district_location (district_id),
  CONSTRAINT ck_rain_mm CHECK (rain_mm >= 0 AND rain_mm <= 400)  -- justify this max in your report
);

CREATE TABLE rainfall_rejected (
  reject_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name  VARCHAR2(100),
  obs_date       VARCHAR2(30),
  precipitation  VARCHAR2(30),
  reject_reason  VARCHAR2(200) NOT NULL,
  rejected_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_rain_rej PRIMARY KEY (reject_id)
);

CREATE TABLE load_report (
  report_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  run_at         TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  rows_read      NUMBER NOT NULL,
  rows_loaded    NUMBER NOT NULL,
  rows_rejected  NUMBER NOT NULL,
  notes          VARCHAR2(500),
  CONSTRAINT pk_load_report PRIMARY KEY (report_id),
  CONSTRAINT ck_load_counts CHECK (rows_loaded + rows_rejected = rows_read)
);

-- ---------- System ----------
CREATE TABLE audit_log (
  audit_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  table_name   VARCHAR2(50) NOT NULL,
  record_id    NUMBER,
  action       VARCHAR2(10) NOT NULL,
  old_value    VARCHAR2(1000),
  new_value    VARCHAR2(1000),
  changed_by   VARCHAR2(100) NOT NULL,   -- app user or DB user
  changed_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit PRIMARY KEY (audit_id),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE','DENIED'))
);

CREATE TABLE notification (
  notif_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id     NUMBER NOT NULL,
  message     VARCHAR2(500) NOT NULL,
  is_read     CHAR(1) DEFAULT 'N' NOT NULL,
  created_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_notification PRIMARY KEY (notif_id),
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES user_account (user_id),
  CONSTRAINT ck_notif_read CHECK (is_read IN ('Y','N'))
);

-- ---------- Indexes on foreign keys / frequent lookups ----------
CREATE INDEX ix_farmer_coop    ON farmer (cooperative_id);
CREATE INDEX ix_policy_term    ON policy (term_id);
CREATE INDEX ix_policy_dist    ON policy (district_id, season_id);
CREATE INDEX ix_rain_date      ON rainfall_daily (obs_date);
CREATE INDEX ix_audit_table    ON audit_log (table_name, record_id);
CREATE INDEX ix_notif_user     ON notification (user_id, is_read);
