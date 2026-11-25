-- ===========================================
-- File: 04_data_staging.sql
-- Purpose: Temporarily store raw imported records
-- Author: Mugisha Adore Christian Student ID: 28859
-- ===========================================

CREATE TABLE STAGING_WATER_LEVELS (
    staging_id NUMBER GENERATED ALWAYS AS IDENTITY,
    batch_id NUMBER NOT NULL,
    source_row_number NUMBER NOT NULL,
    station_code VARCHAR2(30),
    observed_at_raw VARCHAR2(100),
    water_level_raw VARCHAR2(100),
    imported_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    processing_status VARCHAR2(20) DEFAULT 'PENDING' NOT NULL,

    CONSTRAINT pk_staging_water_levels
        PRIMARY KEY (staging_id),

    CONSTRAINT fk_staging_batch
        FOREIGN KEY (batch_id)
        REFERENCES IMPORT_BATCHES(batch_id),

    CONSTRAINT uq_staging_batch_row
        UNIQUE (batch_id, source_row_number),

    CONSTRAINT ck_staging_status
        CHECK (
            processing_status IN (
                'PENDING',
                'ACCEPTED',
                'REJECTED'
            )
        ),

    CONSTRAINT ck_staging_row_number
        CHECK (source_row_number > 0)
);


