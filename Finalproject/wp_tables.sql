-- =====================================================================
-- Rwanda Water Point Maintenance and Failure Prediction
-- =====================================================================

-- ---------------------------------------------------------------------
-- SECTION 1: REFERENCE (LOOKUP) TABLES
-- ---------------------------------------------------------------------
CREATE TABLE wp_districts (
  district_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name  VARCHAR2(60) NOT NULL,
  CONSTRAINT wp_pk_districts PRIMARY KEY (district_id),
  CONSTRAINT wp_uq_districts_name UNIQUE (district_name)
);

CREATE TABLE wp_sectors (
  sector_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  district_id  NUMBER NOT NULL,
  sector_name  VARCHAR2(60) NOT NULL,
  CONSTRAINT wp_pk_sectors PRIMARY KEY (sector_id),
  CONSTRAINT wp_fk_sectors_district FOREIGN KEY (district_id)
      REFERENCES wp_districts (district_id),
  CONSTRAINT wp_uq_sectors_name UNIQUE (district_id, sector_name)
);

-- values map to a visible label instead of NULL (design decision 1).
INSERT INTO wp_water_technologies (tech_name) VALUES ('Unknown');
INSERT INTO wp_management_types   (mgmt_name) VALUES ('Unknown');

INSERT INTO wp_maintenance_types (type_name) VALUES ('Preventive');
INSERT INTO wp_maintenance_types (type_name) VALUES ('Corrective');
INSERT INTO wp_maintenance_types (type_name) VALUES ('Rehabilitation');

INSERT INTO wp_fault_causes (cause_name) VALUES ('Pipe Leak');
INSERT INTO wp_fault_causes (cause_name) VALUES ('Pump Failure');
INSERT INTO wp_fault_causes (cause_name) VALUES ('Dry Source');
INSERT INTO wp_fault_causes (cause_name) VALUES ('Broken Tap');
INSERT INTO wp_fault_causes (cause_name) VALUES ('Vandalism');
INSERT INTO wp_fault_causes (cause_name) VALUES ('Other');
COMMIT;

-- ---------------------------------------------------------------------
-- SECTION 2: USERS AND WATER POINTS
-- ---------------------------------------------------------------------
CREATE TABLE wp_users (
  user_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  full_name    VARCHAR2(100) NOT NULL,
  email        VARCHAR2(120) NOT NULL,
  role         VARCHAR2(30)  NOT NULL,
  district_id  NUMBER,
  is_active    CHAR(1) DEFAULT 'N' NOT NULL,
  created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT wp_pk_users PRIMARY KEY (user_id),
  CONSTRAINT wp_uq_users_email UNIQUE (email),
  CONSTRAINT wp_ck_users_role CHECK (role IN
      ('Admin','District_Officer','Technician','Reporter')),
  CONSTRAINT wp_ck_users_active CHECK (is_active IN ('Y','N')),
  CONSTRAINT wp_fk_users_district FOREIGN KEY (district_id)
      REFERENCES wp_districts (district_id)
);

CREATE TABLE wp_water_points (
  wp_id           VARCHAR2(50) NOT NULL,
  sector_id       NUMBER NOT NULL,
  tech_id         NUMBER NOT NULL,
  mgmt_id         NUMBER NOT NULL,
  latitude        NUMBER(10,6),
  longitude       NUMBER(10,6),
  install_year    NUMBER(4),
  status_date     DATE,
  current_status  VARCHAR2(30) DEFAULT 'Functional' NOT NULL,
  last_updated    TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT wp_pk_water_points PRIMARY KEY (wp_id),
  CONSTRAINT wp_fk_wp_sector FOREIGN KEY (sector_id) REFERENCES wp_sectors (sector_id),
  CONSTRAINT wp_fk_wp_tech   FOREIGN KEY (tech_id)   REFERENCES wp_water_technologies (tech_id),
  CONSTRAINT wp_fk_wp_mgmt   FOREIGN KEY (mgmt_id)   REFERENCES wp_management_types (mgmt_id),
  CONSTRAINT wp_ck_wp_status CHECK (current_status IN
      ('Functional','Non-Functional','Needs Repair')),
  CONSTRAINT wp_ck_wp_lat  CHECK (latitude  IS NULL OR latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT wp_ck_wp_lon  CHECK (longitude IS NULL OR longitude BETWEEN 28.8 AND 30.9),
  CONSTRAINT wp_ck_wp_year CHECK (install_year IS NULL OR install_year BETWEEN 1950 AND 2100)
);

-- ---------------------------------------------------------------------
-- SECTION 3: WORKFLOW (FAULTS AND REPAIRS)
-- ---------------------------------------------------------------------
CREATE TABLE wp_fault_reports (
  report_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  wp_id        VARCHAR2(50) NOT NULL,
  reported_by  NUMBER NOT NULL,
  cause_id     NUMBER NOT NULL,
  reported_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  priority     VARCHAR2(20) DEFAULT 'Normal' NOT NULL,
  case_status  VARCHAR2(20) DEFAULT 'Open' NOT NULL,
  source       VARCHAR2(10) DEFAULT 'LIVE' NOT NULL,
  CONSTRAINT wp_pk_fault_reports PRIMARY KEY (report_id),
  CONSTRAINT wp_fk_fr_wp    FOREIGN KEY (wp_id)       REFERENCES wp_water_points (wp_id),
  CONSTRAINT wp_fk_fr_user  FOREIGN KEY (reported_by) REFERENCES wp_users (user_id),
  CONSTRAINT wp_fk_fr_cause FOREIGN KEY (cause_id)    REFERENCES wp_fault_causes (cause_id),
  CONSTRAINT wp_ck_fr_priority CHECK (priority IN ('Normal','High')),
  CONSTRAINT wp_ck_fr_status   CHECK (case_status IN ('Open','Assigned','Closed')),
  CONSTRAINT wp_ck_fr_source   CHECK (source IN ('LIVE','SIMULATED'))
);

CREATE TABLE wp_repair_assignments (
  assignment_id        NUMBER GENERATED ALWAYS AS IDENTITY,
  report_id            NUMBER NOT NULL,
  assigned_by          NUMBER NOT NULL,
  technician_id        NUMBER NOT NULL,
  mtype_id             NUMBER NOT NULL,
  assigned_at          TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  completed_at         TIMESTAMP,
  approved_by_officer  CHAR(1) DEFAULT 'N' NOT NULL,
  duration_days        NUMBER(8,2),          -- filled by a trigger later
  source               VARCHAR2(10) DEFAULT 'LIVE' NOT NULL,
  CONSTRAINT wp_pk_repair_assignments PRIMARY KEY (assignment_id),
  CONSTRAINT wp_fk_ra_report FOREIGN KEY (report_id)     REFERENCES wp_fault_reports (report_id),
  CONSTRAINT wp_fk_ra_by     FOREIGN KEY (assigned_by)   REFERENCES wp_users (user_id),
  CONSTRAINT wp_fk_ra_tech   FOREIGN KEY (technician_id) REFERENCES wp_users (user_id),
  CONSTRAINT wp_fk_ra_mtype  FOREIGN KEY (mtype_id)      REFERENCES wp_maintenance_types (mtype_id),
  CONSTRAINT wp_ck_ra_approved CHECK (approved_by_officer IN ('Y','N')),
  CONSTRAINT wp_ck_ra_dates    CHECK (completed_at IS NULL OR completed_at >= assigned_at),
  CONSTRAINT wp_ck_ra_people   CHECK (assigned_by <> technician_id),
  CONSTRAINT wp_ck_ra_source   CHECK (source IN ('LIVE','SIMULATED'))
);

-- ---------------------------------------------------------------------
-- SECTION 4: ANALYTICS AND SYSTEM TABLES
-- ---------------------------------------------------------------------
CREATE TABLE wp_district_weather_daily (
  district_id   NUMBER NOT NULL,
  weather_date  DATE NOT NULL,
  rainfall_mm   NUMBER(7,2),
  temp_max      NUMBER(5,2),
  CONSTRAINT wp_pk_district_weather PRIMARY KEY (district_id, weather_date),
  CONSTRAINT wp_fk_dw_district FOREIGN KEY (district_id) REFERENCES wp_districts (district_id),
  CONSTRAINT wp_ck_dw_rain CHECK (rainfall_mm IS NULL OR rainfall_mm >= 0)
);

CREATE TABLE wp_risk_predictions (
  prediction_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  wp_id            VARCHAR2(50) NOT NULL,
  method           VARCHAR2(20) NOT NULL,
  risk_score       NUMBER(5,4) NOT NULL,       -- 0 to 1
  predicted_status VARCHAR2(30) NOT NULL,
  evaluated_at     DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT wp_pk_risk_predictions PRIMARY KEY (prediction_id),
  CONSTRAINT wp_fk_rp_wp FOREIGN KEY (wp_id) REFERENCES wp_water_points (wp_id),
  CONSTRAINT wp_uq_rp_wp_method UNIQUE (wp_id, method),
  CONSTRAINT wp_ck_rp_method CHECK (method IN ('RATE_LOOKUP','WEIGHTED_SCORE')),
  CONSTRAINT wp_ck_rp_score  CHECK (risk_score BETWEEN 0 AND 1),
  CONSTRAINT wp_ck_rp_status CHECK (predicted_status IN
      ('Functional','Non-Functional','Needs Repair'))
);


-- table_name and record_id are plain values (not FKs) because this
-- table records changes made to many different tables.
CREATE TABLE wp_audit_history (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  table_name  VARCHAR2(30) NOT NULL,
  record_id   VARCHAR2(50) NOT NULL,
  action      VARCHAR2(10) NOT NULL,
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_by  NUMBER,                              -- app user, if known
  db_user     VARCHAR2(128) DEFAULT SYS_CONTEXT('USERENV','SESSION_USER') NOT NULL,
  changed_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT wp_pk_audit_history PRIMARY KEY (audit_id),
  CONSTRAINT wp_fk_audit_user FOREIGN KEY (changed_by) REFERENCES wp_users (user_id),
  CONSTRAINT wp_ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

-- ---------------------------------------------------------------------
-- SECTION 5: DATA PIPELINE (everything is text so no bad value can
-- stop the load; PL/SQL decides what is valid)
-- Add more of the 54 WPdx columns here if you want to load the full file.
-- ---------------------------------------------------------------------
CREATE TABLE wp_stg_wpdx_raw (
  row_num             NUMBER GENERATED ALWAYS AS IDENTITY,
  wpdx_id             VARCHAR2(200),
  lat_deg             VARCHAR2(200),
  lon_deg             VARCHAR2(200),
  report_date         VARCHAR2(200),
  clean_country_name  VARCHAR2(200),
  clean_adm2          VARCHAR2(200),
  clean_adm3          VARCHAR2(200),
  water_tech_clean    VARCHAR2(200),
  management_clean    VARCHAR2(200),
  install_year        VARCHAR2(200),
  status_clean        VARCHAR2(200),
  notes               VARCHAR2(4000),
  CONSTRAINT wp_pk_stg_wpdx_raw PRIMARY KEY (row_num)
);

CREATE TABLE wp_stg_weather_raw (
  row_num       NUMBER GENERATED ALWAYS AS IDENTITY,
  district      VARCHAR2(200),
  weather_date  VARCHAR2(200),
  rainfall_mm   VARCHAR2(200),
  temp_max      VARCHAR2(200),
  CONSTRAINT wp_pk_stg_weather_raw PRIMARY KEY (row_num)
);

CREATE TABLE wp_load_rejects (
  reject_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  source_table   VARCHAR2(30) NOT NULL,
  source_row     NUMBER,
  reject_reason  VARCHAR2(200) NOT NULL,
  raw_data       VARCHAR2(4000),
  rejected_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
  CONSTRAINT wp_pk_load_rejects PRIMARY KEY (reject_id),
  CONSTRAINT wp_ck_rejects_source CHECK (source_table IN
      ('STG_WPDX_RAW','STG_WEATHER_RAW'))
);

-- ---------------------------------------------------------------------
-- SECTION 6: INDEXES ON FOREIGN KEY COLUMNS
-- ---------------------------------------------------------------------
CREATE INDEX wp_ix_users_district   ON wp_users (district_id);
CREATE INDEX wp_ix_wp_sector        ON wp_water_points (sector_id);
CREATE INDEX wp_ix_wp_tech          ON wp_water_points (tech_id);
CREATE INDEX wp_ix_fr_wp            ON wp_fault_reports (wp_id);
CREATE INDEX wp_ix_fr_user          ON wp_fault_reports (reported_by);
CREATE INDEX wp_ix_fr_cause         ON wp_fault_reports (cause_id);
CREATE INDEX wp_ix_ra_report        ON wp_repair_assignments (report_id);
CREATE INDEX wp_ix_ra_by            ON wp_repair_assignments (assigned_by);
CREATE INDEX wp_ix_ra_tech          ON wp_repair_assignments (technician_id);
CREATE INDEX wp_ix_ra_mtype         ON wp_repair_assignments (mtype_id);
CREATE INDEX wp_ix_audit_user       ON wp_audit_history (changed_by);
CREATE INDEX wp_ix_audit_lookup     ON wp_audit_history (table_name, record_id);

