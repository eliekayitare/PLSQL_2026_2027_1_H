-- =====================================================
-- File: 03_analytics_and_monitoring.sql
-- Purpose: create tables Forecasting, risk alerts and audit history
-- Author: Mugisha Adore Christian Student ID: 28859
-- =====================================================


-- 1. FORECAST METHODS
CREATE TABLE FORECAST_METHODS (
    method_id NUMBER GENERATED ALWAYS AS IDENTITY,
    method_code VARCHAR2(30) NOT NULL,
    method_name VARCHAR2(100) NOT NULL,
    description VARCHAR2(500),
    is_active CHAR(1) DEFAULT 'Y' NOT NULL,

    CONSTRAINT pk_forecast_methods PRIMARY KEY (method_id),
    CONSTRAINT uq_forecast_method_code UNIQUE (method_code),
    CONSTRAINT ck_forecast_method_active
        CHECK (is_active IN ('Y', 'N'))
);

MERGE INTO FORECAST_METHODS target
USING (
    SELECT 'SEASONAL_AVERAGE' AS method_code,
           'Seasonal monthly average' AS method_name,
           'Uses the average of prior monthly readings from the same calendar month.' AS description
    FROM dual
    UNION ALL
    SELECT 'LINEAR_TREND',
           'Linear trend regression',
           'Fits a least-squares line to historical monthly average readings.'
    FROM dual
) source
ON (target.method_code = source.method_code)
WHEN NOT MATCHED THEN
    INSERT (method_code, method_name, description, is_active)
    VALUES (source.method_code, source.method_name, source.description, 'Y');


-- 2. FORECAST RUNS
CREATE TABLE FORECAST_RUNS (
    run_id NUMBER GENERATED ALWAYS AS IDENTITY,
    method_id NUMBER NOT NULL,
    station_id NUMBER NOT NULL,
    initiated_by_user_id NUMBER,
    run_status VARCHAR2(20) DEFAULT 'PENDING' NOT NULL,
    training_start TIMESTAMP NOT NULL,
    training_end TIMESTAMP NOT NULL,
    forecast_origin TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    training_records NUMBER DEFAULT 0 NOT NULL,
    mae NUMBER(12,6),
    rmse NUMBER(12,6),
    mape NUMBER(12,6),
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_forecast_runs PRIMARY KEY (run_id),

    CONSTRAINT fk_run_method
        FOREIGN KEY (method_id) REFERENCES FORECAST_METHODS(method_id),

    CONSTRAINT fk_run_station
        FOREIGN KEY (station_id) REFERENCES STATIONS(station_id),

    CONSTRAINT fk_run_user
        FOREIGN KEY (initiated_by_user_id) REFERENCES APP_USERS(user_id),

    CONSTRAINT ck_run_status
        CHECK (run_status IN (
            'PENDING', 'RUNNING', 'COMPLETED', 'FAILED'
        )),

    CONSTRAINT ck_run_training_dates
        CHECK (training_end >= training_start),

    CONSTRAINT ck_run_training_records
        CHECK (training_records >= 0),

    CONSTRAINT ck_run_mae CHECK (mae IS NULL OR mae >= 0),
    CONSTRAINT ck_run_rmse CHECK (rmse IS NULL OR rmse >= 0),
    CONSTRAINT ck_run_mape CHECK (mape IS NULL OR mape >= 0)
);


-- 3. FORECASTS
CREATE TABLE FORECASTS (
    forecast_id NUMBER GENERATED ALWAYS AS IDENTITY,
    run_id NUMBER NOT NULL,
    target_at TIMESTAMP NOT NULL,
    predicted_level_m NUMBER(16,8) NOT NULL,
    lower_bound_m NUMBER(16,8),
    upper_bound_m NUMBER(16,8),
    confidence_level NUMBER(5,2),
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_forecasts PRIMARY KEY (forecast_id),

    CONSTRAINT fk_forecast_run
        FOREIGN KEY (run_id) REFERENCES FORECAST_RUNS(run_id),

    CONSTRAINT uq_forecast_target
        UNIQUE (run_id, target_at),

    CONSTRAINT ck_forecast_bounds CHECK (
        (lower_bound_m IS NULL AND upper_bound_m IS NULL)
        OR
        (lower_bound_m IS NOT NULL
         AND upper_bound_m IS NOT NULL
         AND lower_bound_m <= upper_bound_m)
    ),

    CONSTRAINT ck_forecast_confidence CHECK (
        confidence_level IS NULL
        OR confidence_level BETWEEN 0 AND 100
    )
);


-- 4. WATER-LEVEL ALERT THRESHOLDS
CREATE TABLE WATER_LEVEL_THRESHOLDS (
    threshold_id NUMBER GENERATED ALWAYS AS IDENTITY,
    station_id NUMBER NOT NULL,
    source_batch_id NUMBER,
    low_critical_m NUMBER(12,4) NOT NULL,
    low_warning_m NUMBER(12,4) NOT NULL,
    high_warning_m NUMBER(12,4) NOT NULL,
    high_critical_m NUMBER(12,4) NOT NULL,
    is_active CHAR(1) DEFAULT 'Y' NOT NULL,
    configured_by_user_id NUMBER,
    configured_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_water_level_thresholds PRIMARY KEY (threshold_id),
    CONSTRAINT uq_water_threshold_station UNIQUE (station_id),
    CONSTRAINT fk_threshold_station
        FOREIGN KEY (station_id) REFERENCES STATIONS(station_id),
    CONSTRAINT fk_threshold_batch
        FOREIGN KEY (source_batch_id) REFERENCES IMPORT_BATCHES(batch_id),
    CONSTRAINT fk_threshold_user
        FOREIGN KEY (configured_by_user_id) REFERENCES APP_USERS(user_id),
    CONSTRAINT ck_threshold_active CHECK (is_active IN ('Y', 'N')),
    CONSTRAINT ck_threshold_order CHECK (
        low_critical_m < low_warning_m
        AND low_warning_m < high_warning_m
        AND high_warning_m < high_critical_m
    )
);


-- 5. RISK ALERTS
CREATE TABLE RISK_ALERTS (
    alert_id NUMBER GENERATED ALWAYS AS IDENTITY,
    station_id NUMBER NOT NULL,
    reading_id NUMBER,
    forecast_id NUMBER,
    alert_type VARCHAR2(50) NOT NULL,
    severity VARCHAR2(15) NOT NULL,
    alert_message VARCHAR2(1000) NOT NULL,
    alert_status VARCHAR2(20) DEFAULT 'OPEN' NOT NULL,
    created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    resolved_by_user_id NUMBER,
    resolved_at TIMESTAMP,

    CONSTRAINT pk_risk_alerts PRIMARY KEY (alert_id),

    CONSTRAINT fk_alert_station
        FOREIGN KEY (station_id) REFERENCES STATIONS(station_id),

    CONSTRAINT fk_alert_reading
        FOREIGN KEY (reading_id)
        REFERENCES WATER_LEVEL_READINGS(reading_id),

    CONSTRAINT fk_alert_forecast
        FOREIGN KEY (forecast_id)
        REFERENCES FORECASTS(forecast_id),

    CONSTRAINT fk_alert_user
        FOREIGN KEY (resolved_by_user_id)
        REFERENCES APP_USERS(user_id),

    CONSTRAINT uq_alert_reading UNIQUE (reading_id),
    CONSTRAINT uq_alert_forecast UNIQUE (forecast_id),

    CONSTRAINT ck_alert_severity
        CHECK (severity IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')),

    CONSTRAINT ck_alert_status
        CHECK (alert_status IN ('OPEN', 'ACKNOWLEDGED', 'RESOLVED')),

    CONSTRAINT ck_alert_reference
        CHECK (
            (reading_id IS NOT NULL AND forecast_id IS NULL)
            OR (reading_id IS NULL AND forecast_id IS NOT NULL)
        ),

    CONSTRAINT ck_alert_resolution
        CHECK (
            (alert_status != 'RESOLVED' AND resolved_at IS NULL)
            OR
            (alert_status = 'RESOLVED' AND resolved_at IS NOT NULL)
        )
);


-- 6. AUDIT LOG
CREATE TABLE AUDIT_LOG (
    audit_id NUMBER GENERATED ALWAYS AS IDENTITY,
    user_id NUMBER,
    action_type VARCHAR2(30) NOT NULL,
    entity_name VARCHAR2(100) NOT NULL,
    entity_id VARCHAR2(100),
    old_values CLOB,
    new_values CLOB,
    action_description VARCHAR2(1000),
    performed_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_audit_log PRIMARY KEY (audit_id),

    CONSTRAINT fk_audit_user
        FOREIGN KEY (user_id) REFERENCES APP_USERS(user_id),

    CONSTRAINT ck_audit_action
        CHECK (action_type IN (
            'INSERT', 'UPDATE', 'DELETE', 'LOGIN',
            'LOGOUT', 'IMPORT', 'FORECAST', 'OTHER'
        ))
);

CREATE INDEX ix_import_batches_source_file_status
    ON IMPORT_BATCHES (source_id, file_name, batch_status);

CREATE INDEX ix_rejected_records_time
    ON REJECTED_RECORDS (rejected_at, batch_id);

CREATE INDEX ix_risk_alerts_station_status_time
    ON RISK_ALERTS (station_id, alert_status, created_at);

CREATE UNIQUE INDEX uq_active_risk_alert_station_type
    ON RISK_ALERTS (
        CASE WHEN alert_status IN ('OPEN', 'ACKNOWLEDGED') THEN station_id END,
        CASE WHEN alert_status IN ('OPEN', 'ACKNOWLEDGED') THEN alert_type END
    );

CREATE INDEX ix_audit_log_performed_at
    ON AUDIT_LOG (performed_at);


