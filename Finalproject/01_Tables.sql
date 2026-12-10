-- =====================================================================
-- INSY 8311 Final Project: Uganda Water Point Management System
-- File 01: Schema (14 tables).
-- Run as your project user, NOT as SYS.
-- Business rules (who may do what, closing a repair needs a note, etc.)
-- This file holds structural constraints: PK, FK, NOT NULL, CHECK.
-- =====================================================================

-- ---------- 1. SECURITY: roles and users ----------
CREATE TABLE app_role (
  role_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  role_name   VARCHAR2(30)  NOT NULL UNIQUE,   -- ADMIN, DISTRICT_OFFICER, REPORTER
  description VARCHAR2(200)
);

CREATE TABLE district (
  district_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  district_name VARCHAR2(100) NOT NULL UNIQUE,
  region_name   VARCHAR2(50)  NOT NULL        -- Central/Eastern/Northern/Western
);

CREATE TABLE app_user (
  user_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  username     VARCHAR2(50)  NOT NULL UNIQUE,
  full_name    VARCHAR2(150) NOT NULL,
  email        VARCHAR2(150),
  role_id      NUMBER NOT NULL REFERENCES app_role(role_id),
  district_id  NUMBER REFERENCES district(district_id), -- NULL for national roles
  is_active    CHAR(1) DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y','N')),
  created_at   DATE DEFAULT SYSDATE NOT NULL
);

-- ---------- 2. LOCATION AND LOOKUPS ----------
CREATE TABLE subcounty (
  subcounty_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  subcounty_name VARCHAR2(100) NOT NULL,
  district_id    NUMBER NOT NULL REFERENCES district(district_id),
  CONSTRAINT uq_subcounty UNIQUE (district_id, subcounty_name)
);

CREATE TABLE data_source (
  source_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  source_name   VARCHAR2(200) NOT NULL UNIQUE  -- cleaned name, e.g. 'Water for People'
);

CREATE TABLE water_tech (
  tech_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tech_name VARCHAR2(100) NOT NULL UNIQUE      -- Hand Pump, Public Tapstand, ...
);

-- ---------- 3. CORE TABLE ----------
CREATE TABLE water_point (
  wpdx_id             VARCHAR2(30) PRIMARY KEY,           -- unique in raw data
  lat_deg             NUMBER(10,7) NOT NULL
                        CHECK (lat_deg BETWEEN -1.5 AND 4.0),    -- inside Uganda
  lon_deg             NUMBER(10,7) NOT NULL
                        CHECK (lon_deg BETWEEN 29.5 AND 35.1),
  subcounty_id        NUMBER REFERENCES subcounty(subcounty_id),
  parish_name         VARCHAR2(100),                      -- adm4 kept as text
  source_id           NUMBER REFERENCES data_source(source_id),
  tech_id             NUMBER REFERENCES water_tech(tech_id),
  management_type     VARCHAR2(60),
  water_source_cat    VARCHAR2(60),
  install_year        NUMBER(4),
  installer           VARCHAR2(200),
  report_date         DATE,
  current_status      VARCHAR2(40) NOT NULL
                        CHECK (current_status IN ('Functional',
                                                  'Functional, needs repair',
                                                  'Functional, not in use',
                                                  'Non-Functional',
                                                  'Non-Functional, dry season',
                                                  'Abandoned/Decommissioned')),
  local_population    NUMBER,
  assigned_population NUMBER,
  pressure            NUMBER(8,3),
  is_urban            CHAR(1) CHECK (is_urban IN ('Y','N')),
  last_updated        DATE DEFAULT SYSDATE NOT NULL
);

-- ---------- 4. OPERATIONS ----------
CREATE TABLE repair_request (
  request_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  wpdx_id         VARCHAR2(30) NOT NULL REFERENCES water_point(wpdx_id),
  reported_by     NUMBER NOT NULL REFERENCES app_user(user_id),
  assigned_to     NUMBER REFERENCES app_user(user_id),
  priority        VARCHAR2(10) DEFAULT 'MEDIUM' NOT NULL
                    CHECK (priority IN ('LOW','MEDIUM','HIGH','CRITICAL')),
  status          VARCHAR2(12) DEFAULT 'OPEN' NOT NULL
                    CHECK (status IN ('OPEN','ASSIGNED','CLOSED','REJECTED')),
  description     VARCHAR2(500),
  resolution_note VARCHAR2(500),
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  closed_at       DATE
);

CREATE TABLE alert (
  alert_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  wpdx_id         VARCHAR2(30) REFERENCES water_point(wpdx_id),
  alert_type      VARCHAR2(40) NOT NULL,      -- e.g. WENT_NON_FUNCTIONAL, HIGH_RISK
  severity        VARCHAR2(10) NOT NULL CHECK (severity IN ('INFO','WARNING','CRITICAL')),
  message         VARCHAR2(400) NOT NULL,
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  is_acknowledged CHAR(1) DEFAULT 'N' NOT NULL CHECK (is_acknowledged IN ('Y','N')),
  acknowledged_by NUMBER REFERENCES app_user(user_id)
);

-- ---------- 5. HISTORY AND AUDIT ----------
CREATE TABLE water_point_status_history (
  history_id  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  wpdx_id     VARCHAR2(30) NOT NULL REFERENCES water_point(wpdx_id),
  old_status  VARCHAR2(40),
  new_status  VARCHAR2(40) NOT NULL,
  reason      VARCHAR2(300),
  changed_by  VARCHAR2(50) NOT NULL,          -- username (works from SQL Developer too)
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE audit_log (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  table_name  VARCHAR2(50)  NOT NULL,
  record_key  VARCHAR2(100) NOT NULL,
  action      VARCHAR2(10)  NOT NULL CHECK (action IN ('INSERT','UPDATE','DELETE')),
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_by  VARCHAR2(50)  NOT NULL,
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- 6. DATA LOADING REPORT ----------
CREATE TABLE load_run (
  run_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  started_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at   TIMESTAMP,
  rows_read     NUMBER DEFAULT 0,
  rows_loaded   NUMBER DEFAULT 0,
  rows_rejected NUMBER DEFAULT 0
);

CREATE TABLE load_reject (
  reject_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  run_id        NUMBER NOT NULL REFERENCES load_run(run_id),
  wpdx_id       VARCHAR2(30),
  reject_reason VARCHAR2(300) NOT NULL,
  raw_data      VARCHAR2(4000),               -- the original row, never lost
  rejected_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- 7. PREDICTION ----------
CREATE TABLE prediction_result (
  prediction_id  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  wpdx_id        VARCHAR2(30) NOT NULL REFERENCES water_point(wpdx_id),
  model_name     VARCHAR2(40) NOT NULL,       -- e.g. BASELINE, LOGISTIC
  fail_probability NUMBER(5,4) NOT NULL CHECK (fail_probability BETWEEN 0 AND 1),
  horizon_months NUMBER(3) DEFAULT 12 NOT NULL,
  generated_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- Helpful indexes for the foreign keys 
CREATE INDEX ix_wp_subcounty ON water_point(subcounty_id);
CREATE INDEX ix_wp_status    ON water_point(current_status);
CREATE INDEX ix_rr_wp        ON repair_request(wpdx_id);
CREATE INDEX ix_hist_wp      ON water_point_status_history(wpdx_id);
CREATE INDEX ix_alert_wp     ON alert(wpdx_id);