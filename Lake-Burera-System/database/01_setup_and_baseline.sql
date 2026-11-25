-- ============================================================
-- File: 01_setup_and_baseline.sql
-- Purpose:
--     Creates the baseline database schema and inserts the initial values.
-- Scope:
--     Application roles and users, monitoring stations, and data sources.
-- Author: Mugisha Adore Christian Student ID: 28859
-- ============================================================

-- SET ECHO ON
-- SET FEEDBACK ON
SET SERVEROUTPUT ON
-- SET DEFINE OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK


-- 1. Create APP_ROLES
CREATE TABLE APP_ROLES (
    role_id NUMBER GENERATED ALWAYS AS IDENTITY,
    role_name VARCHAR2(30) NOT NULL,
    description VARCHAR2(200),

    CONSTRAINT pk_app_roles PRIMARY KEY (role_id),
    CONSTRAINT uq_app_roles_name UNIQUE (role_name)
);
-- Insert the initial roles:
INSERT INTO APP_ROLES (role_name, description)
VALUES ('ADMIN', 'Manages users and system configuration');

INSERT INTO APP_ROLES (role_name, description)
VALUES ('ANALYST', 'Performs water-level analysis and forecasting');

INSERT INTO APP_ROLES (role_name, description)
VALUES ('OPERATOR', 'Monitors water levels and manages alerts');

INSERT INTO APP_ROLES (role_name, description)
VALUES ('VIEWER', 'Views reports and monitoring information');


-- 2. Create APP_USERS
CREATE TABLE APP_USERS (
    user_id NUMBER GENERATED ALWAYS AS IDENTITY,
    username VARCHAR2(50) NOT NULL,
    email VARCHAR2(150) NOT NULL,
    password_hash VARCHAR2(255) NOT NULL,
    role_id NUMBER NOT NULL,
    account_status VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL,
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_app_users PRIMARY KEY (user_id),
    CONSTRAINT uq_app_users_username UNIQUE (username),
    CONSTRAINT uq_app_users_email UNIQUE (email),
    CONSTRAINT fk_app_users_role
        FOREIGN KEY (role_id) REFERENCES APP_ROLES(role_id),
    CONSTRAINT ck_app_users_status
        CHECK (account_status IN ('ACTIVE', 'INACTIVE', 'LOCKED'))
);
-- insert a user:
INSERT INTO APP_USERS (
    username,
    email,
    password_hash,
    role_id,
    account_status
)
SELECT
    'burera_admin',
    'admin@burera.local',
    'TEMPORARY_HASH_TO_REPLACE',
    role_id,
    'ACTIVE'
FROM APP_ROLES
WHERE role_name = 'ADMIN';

COMMIT;

-- 3. Create STATIONS
CREATE TABLE STATIONS (
    station_id NUMBER GENERATED ALWAYS AS IDENTITY,
    station_code VARCHAR2(20) NOT NULL,
    station_name VARCHAR2(100) NOT NULL,
    water_body VARCHAR2(100) NOT NULL,
    district VARCHAR2(100),
    country VARCHAR2(50) DEFAULT 'Rwanda' NOT NULL,
    gauge_reference VARCHAR2(200),
    is_active CHAR(1) DEFAULT 'Y' NOT NULL,

    CONSTRAINT pk_stations PRIMARY KEY (station_id),
    CONSTRAINT uq_stations_code UNIQUE (station_code),
    CONSTRAINT ck_stations_active CHECK (is_active IN ('Y', 'N'))
);
-- Insert the monitoring station:
INSERT INTO STATIONS (
    station_code,
    station_name,
    water_body,
    district,
    country,
    gauge_reference
)
VALUES (
    '294702',
    'Ntaruka',
    'Lake Burera',
    'Burera',
    'Rwanda',
    'Water level relative to station gauge reference'
);


-- 4. Create DATA_SOURCES
CREATE TABLE DATA_SOURCES (
    source_id NUMBER GENERATED ALWAYS AS IDENTITY,
    source_code VARCHAR2(30) NOT NULL,
    source_name VARCHAR2(100) NOT NULL,
    source_type VARCHAR2(20) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    description VARCHAR2(300),

    CONSTRAINT pk_data_sources PRIMARY KEY (source_id),
    CONSTRAINT uq_data_sources_code UNIQUE (source_code),
    CONSTRAINT ck_data_sources_type
        CHECK (source_type IN ('HISTORICAL', 'OBSERVERS', 'TELEMETRY')),
    CONSTRAINT ck_data_sources_dates
        CHECK (end_date >= start_date)
);
-- Insert the 3 dataset sources:
INSERT INTO DATA_SOURCES (
    source_code, source_name, source_type,
    start_date, end_date, description
)
VALUES (
    'HISTORICAL', 'Historical Records', 'HISTORICAL',
    DATE '1974-01-01', DATE '2014-08-10',
    'Historical water-level observations'
);

INSERT INTO DATA_SOURCES (
    source_code, source_name, source_type,
    start_date, end_date, description
)
VALUES (
    'OBSERVERS', 'Observer Records', 'OBSERVERS',
    DATE '2016-03-20', DATE '2017-02-28',
    'Water-level observations recorded by observers'
);

INSERT INTO DATA_SOURCES (
    source_code, source_name, source_type,
    start_date, end_date, description
)
VALUES (
    'TELEMETRY', 'Telemetry Records', 'TELEMETRY',
    DATE '2018-02-27', DATE '2026-09-21',
    'Water-level observations collected through telemetry'
);

COMMIT;



SELECT
    batch_id,
    COUNT(*) AS invalid_timestamps
FROM STAGING_WATER_LEVELS
WHERE VALIDATE_CONVERSION(
    observed_at_raw AS TIMESTAMP WITH TIME ZONE,
    'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
) = 0
GROUP BY batch_id
ORDER BY batch_id;