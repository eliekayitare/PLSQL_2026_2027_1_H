-- ============================================================
-- File: 02_data_management.sql
-- Purpose:
--    create tables Manages data imports, observations, and rejected records.
-- Author: Mugisha Adore Christian Student ID: 28859
-- ============================================================


-- 1. IMPORT BATCHES
CREATE TABLE IMPORT_BATCHES (
    batch_id NUMBER GENERATED ALWAYS AS IDENTITY,
    source_id NUMBER NOT NULL,
    initiated_by_user_id NUMBER,
    file_name VARCHAR2(255) NOT NULL,
    batch_status VARCHAR2(20) DEFAULT 'PENDING' NOT NULL,
    started_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    completed_at TIMESTAMP,

    CONSTRAINT pk_import_batches PRIMARY KEY (batch_id),

    CONSTRAINT uq_batch_source
        UNIQUE (batch_id, source_id),

    CONSTRAINT fk_batch_source
        FOREIGN KEY (source_id) REFERENCES DATA_SOURCES(source_id),

    CONSTRAINT fk_batch_user
        FOREIGN KEY (initiated_by_user_id) REFERENCES APP_USERS(user_id),

    CONSTRAINT ck_batch_status
        CHECK (batch_status IN (
            'PENDING', 'PROCESSING', 'COMPLETED', 'FAILED'
        ))
);


-- 2. WATER LEVEL READINGS
CREATE TABLE WATER_LEVEL_READINGS (
    reading_id NUMBER GENERATED ALWAYS AS IDENTITY,
    station_id NUMBER NOT NULL,
    source_id NUMBER NOT NULL,
    batch_id NUMBER NOT NULL,
    observed_at TIMESTAMP NOT NULL,
    water_level_m NUMBER(12,4) NOT NULL,
    recorded_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_water_readings PRIMARY KEY (reading_id),

    CONSTRAINT fk_reading_station
        FOREIGN KEY (station_id) REFERENCES STATIONS(station_id),

    CONSTRAINT fk_reading_batch_source
        FOREIGN KEY (batch_id, source_id)
        REFERENCES IMPORT_BATCHES(batch_id, source_id),

    CONSTRAINT uq_water_reading
        UNIQUE (station_id, source_id, observed_at)
);


-- 3. REJECTED RECORDS
CREATE TABLE REJECTED_RECORDS (
    rejection_id NUMBER GENERATED ALWAYS AS IDENTITY,
    batch_id NUMBER NOT NULL,
    source_row_number NUMBER NOT NULL,
    raw_record CLOB,
    rejection_reason VARCHAR2(1000) NOT NULL,
    rejected_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_rejected_records PRIMARY KEY (rejection_id),

    CONSTRAINT fk_rejected_batch
        FOREIGN KEY (batch_id) REFERENCES IMPORT_BATCHES(batch_id),

    CONSTRAINT uq_rejected_row
        UNIQUE (batch_id, source_row_number),

    CONSTRAINT ck_rejected_row_number
        CHECK (source_row_number > 0)
);


-- 4. IMPORT REPORTS
CREATE TABLE IMPORT_REPORTS (
    report_id NUMBER GENERATED ALWAYS AS IDENTITY,
    batch_id NUMBER NOT NULL,
    total_records NUMBER DEFAULT 0 NOT NULL,
    accepted_records NUMBER DEFAULT 0 NOT NULL,
    rejected_records NUMBER DEFAULT 0 NOT NULL,
    missing_value_records NUMBER DEFAULT 0 NOT NULL,
    generated_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_import_reports PRIMARY KEY (report_id),

    CONSTRAINT uq_import_report_batch UNIQUE (batch_id),

    CONSTRAINT fk_report_batch
        FOREIGN KEY (batch_id) REFERENCES IMPORT_BATCHES(batch_id),

    CONSTRAINT ck_report_counts CHECK (
        total_records >= 0
        AND accepted_records >= 0
        AND rejected_records >= 0
        AND missing_value_records >= 0
    ),

    CONSTRAINT ck_report_total CHECK (
        total_records = accepted_records + rejected_records
    ),

    CONSTRAINT ck_report_missing CHECK (
        missing_value_records <= rejected_records
    )
);





