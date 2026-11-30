-- ===========================================
-- File: 04_data_staging.sql
-- Purpose: create table and Temporarily store raw imported records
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


SET SERVEROUTPUT ON
SET VERIFY OFF
ACCEPT app_password CHAR PROMPT 'Application password: ' HIDE

BEGIN
    PKG_USER_INTERFACE.sign_in('burera_admin', '&app_password');
    PKG_USER_INTERFACE.initialize_forecast_methods;
    PKG_USER_INTERFACE.run_forecast('294702', 6);
    PKG_USER_INTERFACE.show_forecast_comparison;
    PKG_USER_INTERFACE.sign_out;
END;
/
UNDEFINE app_password

commit;