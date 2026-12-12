-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 01: tables, keys and constraints

-- Who can use the system
CREATE TABLE roles (
    role_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_name   VARCHAR2(20) NOT NULL UNIQUE
                CHECK (role_name IN ('PUBLIC', 'OFFICER', 'ADMIN'))
);

CREATE TABLE app_users (
    user_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username    VARCHAR2(50) NOT NULL UNIQUE,
    full_name   VARCHAR2(100) NOT NULL,
    role_id     NUMBER NOT NULL REFERENCES roles,
    is_active   CHAR(1) DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y', 'N')),
    created_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- Reference lists
CREATE TABLE regions (
    region_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_name VARCHAR2(200) NOT NULL UNIQUE
);

CREATE TABLE mag_types (
    mag_type    VARCHAR2(10) PRIMARY KEY
);

-- One row for every data load
CREATE TABLE data_imports (
    import_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    imported_by   NUMBER NOT NULL REFERENCES app_users,
    started_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    rows_read     NUMBER DEFAULT 0 NOT NULL,
    rows_loaded   NUMBER DEFAULT 0 NOT NULL,
    rows_rejected NUMBER DEFAULT 0 NOT NULL
);

-- Raw data exactly as downloaded (all text, so nothing is refused)
CREATE TABLE stg_earthquakes (
    time_txt         VARCHAR2(40),
    latitude         VARCHAR2(40),
    longitude        VARCHAR2(40),
    depth            VARCHAR2(40),
    mag              VARCHAR2(40),
    mag_type         VARCHAR2(40),
    nst              VARCHAR2(40),
    gap              VARCHAR2(40),
    dmin             VARCHAR2(40),
    rms              VARCHAR2(40),
    net              VARCHAR2(40),
    event_id         VARCHAR2(60),
    updated_txt      VARCHAR2(40),
    place            VARCHAR2(300),
    event_type       VARCHAR2(60),
    horizontal_error VARCHAR2(40),
    depth_error      VARCHAR2(40),
    mag_error        VARCHAR2(40),
    mag_nst          VARCHAR2(40),
    status           VARCHAR2(40),
    location_source  VARCHAR2(40),
    mag_source       VARCHAR2(40)
);

-- Bad rows are kept here with the reason
CREATE TABLE rejected_rows (
    reject_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    import_id   NUMBER NOT NULL REFERENCES data_imports,
    event_id    VARCHAR2(60),
    raw_data    VARCHAR2(2000),
    reason      VARCHAR2(300) NOT NULL,
    rejected_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- Clean earthquake records
CREATE TABLE earthquakes (
    quake_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    event_id     VARCHAR2(60) NOT NULL UNIQUE,
    event_time   TIMESTAMP NOT NULL,
    latitude     NUMBER(8,5) NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude    NUMBER(8,5) NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    depth_km     NUMBER(7,3) CHECK (depth_km BETWEEN -100 AND 1000),
    magnitude    NUMBER(4,2) CHECK (magnitude BETWEEN -1 AND 10),
    mag_type     VARCHAR2(10) REFERENCES mag_types,
    region_id    NUMBER NOT NULL REFERENCES regions,
    place        VARCHAR2(300),
    status       VARCHAR2(40),
    data_flag    VARCHAR2(100),
    is_active    CHAR(1) DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y', 'N')),
    import_id    NUMBER NOT NULL REFERENCES data_imports
);

-- Alerts
CREATE TABLE alert_rules (
    rule_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    rule_name     VARCHAR2(60) NOT NULL UNIQUE,
    min_magnitude NUMBER(4,2) NOT NULL CHECK (min_magnitude BETWEEN 0 AND 10),
    is_active     CHAR(1) DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y', 'N'))
);

CREATE TABLE alerts (
    alert_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    quake_id     NUMBER NOT NULL REFERENCES earthquakes,
    rule_id      NUMBER NOT NULL REFERENCES alert_rules,
    status       VARCHAR2(10) DEFAULT 'OPEN' NOT NULL
                 CHECK (status IN ('OPEN', 'PUBLISHED', 'CLOSED')),
    created_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    updated_by   NUMBER REFERENCES app_users,
    closed_at    TIMESTAMP,
    CONSTRAINT uq_alert_once UNIQUE (quake_id, rule_id)
);

CREATE TABLE response_notes (
    note_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    alert_id    NUMBER NOT NULL REFERENCES alerts,
    officer_id  NUMBER NOT NULL REFERENCES app_users,
    note_text   VARCHAR2(1000) NOT NULL,
    created_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- History of important changes
CREATE TABLE audit_log (
    audit_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name  VARCHAR2(30) NOT NULL,
    action      VARCHAR2(10) NOT NULL,
    record_key  VARCHAR2(60),
    old_value   VARCHAR2(1000),
    new_value   VARCHAR2(1000),
    changed_by  VARCHAR2(60) NOT NULL,
    changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- Forecasts of monthly earthquake counts
CREATE TABLE predictions (
    prediction_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_id       NUMBER REFERENCES regions,
    target_month    DATE NOT NULL,
    method          VARCHAR2(30) NOT NULL,
    predicted_count NUMBER(8,2) NOT NULL,
    created_at      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- Starting values
INSERT INTO roles (role_name) VALUES ('PUBLIC');
INSERT INTO roles (role_name) VALUES ('OFFICER');
INSERT INTO roles (role_name) VALUES ('ADMIN');
INSERT INTO alert_rules (rule_name, min_magnitude) VALUES ('HIGH PRIORITY', 6.5);
COMMIT;
