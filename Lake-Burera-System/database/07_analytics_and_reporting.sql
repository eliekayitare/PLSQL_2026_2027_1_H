-- ============================================================
-- File: 07_analytics_and_reporting.sql
-- Purpose: Configure alert bands, manage alerts and report facts
-- ============================================================

SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

CREATE OR REPLACE PACKAGE PKG_MONITORING AS
    PROCEDURE configure_thresholds_from_batch (
        p_batch_id IN NUMBER
    );

    PROCEDURE acknowledge_alert (
        p_alert_id IN NUMBER
    );

    PROCEDURE resolve_alert (
        p_alert_id IN NUMBER
    );
END PKG_MONITORING;
/

CREATE OR REPLACE PACKAGE BODY PKG_MONITORING AS
    PROCEDURE configure_thresholds_from_batch(p_batch_id IN NUMBER) IS
        l_status IMPORT_BATCHES.batch_status%TYPE;
        l_source_type DATA_SOURCES.source_type%TYPE;
        l_station_count NUMBER;
        l_station_id STATIONS.station_id%TYPE;
        l_valid_count NUMBER;
        l_low_critical NUMBER;
        l_low_warning NUMBER;
        l_high_warning NUMBER;
        l_high_critical NUMBER;
        l_existing_count NUMBER;
        l_open_alert_count NUMBER;
        l_reading_id WATER_LEVEL_READINGS.reading_id%TYPE;
        l_water_level WATER_LEVEL_READINGS.water_level_m%TYPE;
        l_observed_at WATER_LEVEL_READINGS.observed_at%TYPE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');

        SELECT b.batch_status, s.source_type
        INTO l_status, l_source_type
        FROM IMPORT_BATCHES b
        JOIN DATA_SOURCES s ON s.source_id = b.source_id
        WHERE b.batch_id = p_batch_id;

        IF l_status <> 'COMPLETED' OR l_source_type <> 'TELEMETRY' THEN
            RAISE_APPLICATION_ERROR(
                -20070,
                'Thresholds require a completed TELEMETRY import batch.'
            );
        END IF;

        SELECT COUNT(DISTINCT s.station_id), MIN(s.station_id)
        INTO l_station_count, l_station_id
        FROM STAGING_WATER_LEVELS st
        JOIN STATIONS s ON s.station_code = TRIM(st.station_code)
        WHERE st.batch_id = p_batch_id;

        IF l_station_count <> 1 THEN
            RAISE_APPLICATION_ERROR(
                -20071,
                'Threshold configuration requires rows for exactly one known station.'
            );
        END IF;

        SELECT
            COUNT(*),
            PERCENTILE_CONT(0.02) WITHIN GROUP (ORDER BY level_m),
            PERCENTILE_CONT(0.05) WITHIN GROUP (ORDER BY level_m),
            PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY level_m),
            PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY level_m)
        INTO
            l_valid_count,
            l_low_critical,
            l_low_warning,
            l_high_warning,
            l_high_critical
        FROM (
            SELECT ROUND(
                TO_NUMBER(
                    TRIM(water_level_raw),
                    '999999999999999999D999999999999999999',
                    'NLS_NUMERIC_CHARACTERS=''.,'''
                ),
                4
            ) AS level_m
            FROM STAGING_WATER_LEVELS
            WHERE batch_id = p_batch_id
              AND TRIM(water_level_raw) IS NOT NULL
              AND VALIDATE_CONVERSION(
                  TRIM(water_level_raw)
                  AS NUMBER,
                  '999999999999999999D999999999999999999',
                  'NLS_NUMERIC_CHARACTERS=''.,'''
              ) = 1
        );

        IF l_valid_count < 100 THEN
            RAISE_APPLICATION_ERROR(
                -20072,
                'At least 100 valid telemetry values are required for alert bands.'
            );
        END IF;

        IF l_low_critical >= l_low_warning
           OR l_low_warning >= l_high_warning
           OR l_high_warning >= l_high_critical THEN
            RAISE_APPLICATION_ERROR(
                -20073,
                'Telemetry percentiles do not produce four ordered alert bands.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_existing_count
        FROM WATER_LEVEL_THRESHOLDS
        WHERE station_id = l_station_id;

        MERGE INTO WATER_LEVEL_THRESHOLDS target
        USING (
            SELECT l_station_id AS station_id FROM dual
        ) source
        ON (target.station_id = source.station_id)
        WHEN MATCHED THEN
            UPDATE SET
                target.source_batch_id = p_batch_id,
                target.low_critical_m = l_low_critical,
                target.low_warning_m = l_low_warning,
                target.high_warning_m = l_high_warning,
                target.high_critical_m = l_high_critical,
                target.is_active = 'Y',
                target.configured_by_user_id = PKG_SECURITY.current_user_id,
                target.configured_at = SYSTIMESTAMP
        WHEN NOT MATCHED THEN
            INSERT (
                station_id,
                source_batch_id,
                low_critical_m,
                low_warning_m,
                high_warning_m,
                high_critical_m,
                is_active,
                configured_by_user_id,
                configured_at
            )
            VALUES (
                l_station_id,
                p_batch_id,
                l_low_critical,
                l_low_warning,
                l_high_warning,
                l_high_critical,
                'Y',
                PKG_SECURITY.current_user_id,
                SYSTIMESTAMP
            );

        PKG_SECURITY.write_audit(
            CASE WHEN l_existing_count = 0 THEN 'INSERT' ELSE 'UPDATE' END,
            'WATER_LEVEL_THRESHOLDS',
            TO_CHAR(l_station_id),
            NULL,
            'low_critical=' || l_low_critical
                || '; low_warning=' || l_low_warning
                || '; high_warning=' || l_high_warning
                || '; high_critical=' || l_high_critical,
            'Configured historical telemetry percentile alert bands.'
        );

        SELECT COUNT(*)
        INTO l_open_alert_count
        FROM RISK_ALERTS
        WHERE station_id = l_station_id
          AND alert_type = 'LOW_WATER_LEVEL'
          AND alert_status IN ('OPEN', 'ACKNOWLEDGED');

        IF l_open_alert_count = 0 THEN
            BEGIN
                -- A threshold change must recheck telemetry already in storage.
                SELECT reading_id, water_level_m, observed_at
                INTO l_reading_id, l_water_level, l_observed_at
                FROM (
                    SELECT r.reading_id, r.water_level_m, r.observed_at
                    FROM WATER_LEVEL_READINGS r
                    JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
                    WHERE r.station_id = l_station_id
                      AND ds.source_type = 'TELEMETRY'
                      AND r.water_level_m <= l_low_critical
                      AND NOT EXISTS (
                          SELECT 1
                          FROM RISK_ALERTS a
                          WHERE a.reading_id = r.reading_id
                      )
                    ORDER BY r.observed_at DESC, r.reading_id DESC
                )
                WHERE ROWNUM = 1;

                INSERT INTO RISK_ALERTS (
                    station_id,
                    reading_id,
                    alert_type,
                    severity,
                    alert_message,
                    alert_status
                )
                VALUES (
                    l_station_id,
                    l_reading_id,
                    'LOW_WATER_LEVEL',
                    'CRITICAL',
                    'Telemetry reading from '
                    || TO_CHAR(l_observed_at, 'YYYY-MM-DD HH24:MI:SS')
                    || ' at '
                    || TO_CHAR(
                        l_water_level,
                        'FM999999990D0000',
                        'NLS_NUMERIC_CHARACTERS=''.,'''
                    )
                    || ' m is at or below the newly configured low-critical '
                    || 'threshold of '
                    || TO_CHAR(
                        l_low_critical,
                        'FM999999990D0000',
                        'NLS_NUMERIC_CHARACTERS=''.,'''
                    )
                    || ' m.',
                    'OPEN'
                );

                DBMS_OUTPUT.PUT_LINE(
                    'A critical low-water alert was created for existing '
                    || 'telemetry reading '
                    || l_reading_id
                    || '.'
                );
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    DBMS_OUTPUT.PUT_LINE(
                        'No unalerted telemetry reading is at or below the '
                        || 'new low-critical threshold.'
                    );
            END;
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'An open or acknowledged low-water alert already exists '
                || 'for this station.'
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'Statistical alert bands set from batch '
            || p_batch_id
            || ': low critical=' || TO_CHAR(l_low_critical)
            || ', low warning=' || TO_CHAR(l_low_warning)
            || ', high warning=' || TO_CHAR(l_high_warning)
            || ', high critical=' || TO_CHAR(l_high_critical)
            || ' m.'
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Import batch not found: ' || p_batch_id);
    END configure_thresholds_from_batch;

    PROCEDURE acknowledge_alert(p_alert_id IN NUMBER) IS
        l_status RISK_ALERTS.alert_status%TYPE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SELECT alert_status
        INTO l_status
        FROM RISK_ALERTS
        WHERE alert_id = p_alert_id
        FOR UPDATE;

        IF l_status <> 'OPEN' THEN
            RAISE_APPLICATION_ERROR(
                -20080,
                'Only an OPEN alert can be acknowledged.'
            );
        END IF;

        UPDATE RISK_ALERTS
        SET alert_status = 'ACKNOWLEDGED'
        WHERE alert_id = p_alert_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20081, 'Risk alert not found: ' || p_alert_id);
    END acknowledge_alert;

    PROCEDURE resolve_alert(p_alert_id IN NUMBER) IS
        l_status RISK_ALERTS.alert_status%TYPE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SELECT alert_status
        INTO l_status
        FROM RISK_ALERTS
        WHERE alert_id = p_alert_id
        FOR UPDATE;

        IF l_status = 'RESOLVED' THEN
            RAISE_APPLICATION_ERROR(-20082, 'Risk alert is already resolved.');
        END IF;

        UPDATE RISK_ALERTS
        SET alert_status = 'RESOLVED'
        WHERE alert_id = p_alert_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20081, 'Risk alert not found: ' || p_alert_id);
    END resolve_alert;
END PKG_MONITORING;
/

CREATE OR REPLACE VIEW V_MONTHLY_WATER_LEVELS AS
SELECT
    s.station_id,
    s.station_code,
    s.station_name,
    ds.source_type,
    TRUNC(r.observed_at, 'MM') AS month_start,
    COUNT(*) AS reading_count,
    ROUND(AVG(r.water_level_m), 4) AS average_level_m,
    MIN(r.water_level_m) AS minimum_level_m,
    MAX(r.water_level_m) AS maximum_level_m
FROM WATER_LEVEL_READINGS r
JOIN STATIONS s ON s.station_id = r.station_id
JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
GROUP BY
    s.station_id,
    s.station_code,
    s.station_name,
    ds.source_type,
    TRUNC(r.observed_at, 'MM')
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_WATER_LEVEL_OBSERVATIONS AS
SELECT
    s.station_id,
    s.station_code,
    s.station_name,
    ds.source_type,
    r.observed_at,
    r.water_level_m
FROM WATER_LEVEL_READINGS r
JOIN STATIONS s ON s.station_id = r.station_id
JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_CURRENT_WATER_LEVEL AS
SELECT
    station_id,
    station_code,
    station_name,
    observed_at,
    water_level_m
FROM (
    SELECT
        s.station_id,
        s.station_code,
        s.station_name,
        r.observed_at,
        r.water_level_m,
        ROW_NUMBER() OVER (
            PARTITION BY r.station_id
            ORDER BY r.observed_at DESC, r.reading_id DESC
        ) AS latest_rank
    FROM WATER_LEVEL_READINGS r
    JOIN STATIONS s ON s.station_id = r.station_id
    JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
    WHERE ds.source_type = 'TELEMETRY'
)
WHERE latest_rank = 1
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_HISTORICAL_EXTREMES AS
WITH ranked_observations AS (
    SELECT
        s.station_id,
        s.station_code,
        ds.source_type,
        r.observed_at,
        r.water_level_m,
        ROW_NUMBER() OVER (
            PARTITION BY r.station_id, ds.source_type
            ORDER BY r.water_level_m DESC, r.observed_at
        ) AS highest_rank,
        ROW_NUMBER() OVER (
            PARTITION BY r.station_id, ds.source_type
            ORDER BY r.water_level_m, r.observed_at
        ) AS lowest_rank
    FROM WATER_LEVEL_READINGS r
    JOIN STATIONS s ON s.station_id = r.station_id
    JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
)
SELECT
    station_id,
    station_code,
    source_type,
    COUNT(*) AS reading_count,
    MIN(observed_at) AS first_observation,
    MAX(observed_at) AS last_observation,
    MAX(CASE WHEN highest_rank = 1 THEN water_level_m END) AS maximum_level_m,
    MAX(CASE WHEN highest_rank = 1 THEN observed_at END) AS maximum_observed_at,
    MAX(CASE WHEN lowest_rank = 1 THEN water_level_m END) AS minimum_level_m,
    MAX(CASE WHEN lowest_rank = 1 THEN observed_at END) AS minimum_observed_at
FROM ranked_observations
GROUP BY station_id, station_code, source_type
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_YEARLY_WATER_LEVELS AS
SELECT
    s.station_id,
    s.station_code,
    s.station_name,
    ds.source_type,
    EXTRACT(YEAR FROM r.observed_at) AS calendar_year,
    COUNT(*) AS reading_count,
    ROUND(AVG(r.water_level_m), 4) AS average_level_m,
    MIN(r.water_level_m) AS minimum_level_m,
    MAX(r.water_level_m) AS maximum_level_m
FROM WATER_LEVEL_READINGS r
JOIN STATIONS s ON s.station_id = r.station_id
JOIN DATA_SOURCES ds ON ds.source_id = r.source_id
GROUP BY
    s.station_id,
    s.station_code,
    s.station_name,
    ds.source_type,
    EXTRACT(YEAR FROM r.observed_at)
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_SEASONAL_WATER_LEVELS AS
SELECT
    station_id,
    station_code,
    station_name,
    source_type,
    EXTRACT(MONTH FROM month_start) AS calendar_month,
    SUM(reading_count) AS reading_count,
    COUNT(*) AS months_observed,
    ROUND(
        SUM(average_level_m * reading_count) / SUM(reading_count),
        4
    ) AS average_level_m,
    ROUND(STDDEV(average_level_m), 4) AS monthly_average_stddev_m
FROM V_MONTHLY_WATER_LEVELS
GROUP BY
    station_id,
    station_code,
    station_name,
    source_type,
    EXTRACT(MONTH FROM month_start)
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_IMPORT_QUALITY AS
SELECT
    b.batch_id,
    b.file_name,
    ds.source_type,
    b.batch_status,
    COUNT(st.staging_id) AS staged_records,
    SUM(CASE WHEN st.processing_status = 'PENDING' THEN 1 ELSE 0 END)
        AS pending_records,
    r.accepted_records,
    r.rejected_records,
    r.missing_value_records,
    CASE
        WHEN r.total_records > 0
        THEN ROUND(100 * r.rejected_records / r.total_records, 2)
    END AS rejected_percent,
    b.started_at,
    b.completed_at
FROM IMPORT_BATCHES b
JOIN DATA_SOURCES ds ON ds.source_id = b.source_id
LEFT JOIN STAGING_WATER_LEVELS st ON st.batch_id = b.batch_id
LEFT JOIN IMPORT_REPORTS r ON r.batch_id = b.batch_id
GROUP BY
    b.batch_id,
    b.file_name,
    ds.source_type,
    b.batch_status,
    r.total_records,
    r.accepted_records,
    r.rejected_records,
    r.missing_value_records,
    b.started_at,
    b.completed_at
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_REJECTED_RECORD_DETAILS AS
SELECT
    r.batch_id,
    b.file_name,
    ds.source_type,
    r.source_row_number,
    r.rejection_reason,
    r.rejected_at
FROM REJECTED_RECORDS r
JOIN IMPORT_BATCHES b ON b.batch_id = r.batch_id
JOIN DATA_SOURCES ds ON ds.source_id = b.source_id
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_TELEMETRY_STAGED_TIMESTAMPS AS
SELECT
    b.batch_id,
    st.station_code,
    st.source_row_number,
    CASE
        WHEN VALIDATE_CONVERSION(
            st.observed_at_raw AS TIMESTAMP WITH TIME ZONE,
            'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
        ) = 1
        THEN TO_TIMESTAMP_TZ(
            st.observed_at_raw,
            'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
        )
    END AS observed_at
FROM STAGING_WATER_LEVELS st
JOIN IMPORT_BATCHES b ON b.batch_id = st.batch_id
JOIN DATA_SOURCES ds ON ds.source_id = b.source_id
WHERE ds.source_type = 'TELEMETRY'
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_ACTIVE_RISK_THRESHOLDS AS
SELECT
    s.station_code,
    s.station_name,
    t.low_critical_m,
    t.low_warning_m,
    t.high_warning_m,
    t.high_critical_m,
    t.configured_at,
    b.file_name AS source_file
FROM WATER_LEVEL_THRESHOLDS t
JOIN STATIONS s ON s.station_id = t.station_id
LEFT JOIN IMPORT_BATCHES b ON b.batch_id = t.source_batch_id
WHERE t.is_active = 'Y'
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_OPEN_RISK_ALERTS AS
SELECT
    a.alert_id,
    s.station_code,
    s.station_name,
    a.alert_type,
    a.severity,
    a.alert_message,
    a.created_at
FROM RISK_ALERTS a
JOIN STATIONS s ON s.station_id = a.station_id
WHERE a.alert_status = 'OPEN'
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_FORECAST_COMPARISON AS
SELECT
    r.run_id,
    s.station_code,
    m.method_code,
    m.method_name,
    r.training_start,
    r.training_end,
    r.training_records,
    r.mae,
    r.rmse,
    r.mape,
    r.created_at
FROM FORECAST_RUNS r
JOIN STATIONS s ON s.station_id = r.station_id
JOIN FORECAST_METHODS m ON m.method_id = r.method_id
WHERE r.run_status = 'COMPLETED'
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_FORECAST_VALUES AS
SELECT
    r.run_id,
    s.station_code,
    m.method_code,
    m.method_name,
    r.training_start,
    r.training_end,
    r.forecast_origin,
    r.created_at AS run_created_at,
    f.target_at,
    f.predicted_level_m,
    f.lower_bound_m,
    f.upper_bound_m,
    f.confidence_level
FROM FORECASTS f
JOIN FORECAST_RUNS r ON r.run_id = f.run_id
JOIN STATIONS s ON s.station_id = r.station_id
JOIN FORECAST_METHODS m ON m.method_id = r.method_id
WHERE r.run_status = 'COMPLETED'
WITH READ ONLY;
/

CREATE OR REPLACE VIEW V_RISK_ALERT_HISTORY AS
SELECT
    a.alert_id,
    s.station_code,
    a.alert_type,
    a.severity,
    a.alert_message,
    a.alert_status,
    a.created_at,
    a.resolved_at
FROM RISK_ALERTS a
JOIN STATIONS s ON s.station_id = a.station_id
WITH READ ONLY;
/

CREATE OR REPLACE PACKAGE PKG_REPORTING AS
    PROCEDURE print_dashboard;
    PROCEDURE print_monthly_trend (
        p_station_code IN VARCHAR2,
        p_year IN NUMBER
    );
    PROCEDURE print_import_quality;
    PROCEDURE print_open_alerts;
    PROCEDURE print_forecast_comparison;
END PKG_REPORTING;
/

CREATE OR REPLACE PACKAGE BODY PKG_REPORTING AS
    PROCEDURE print_dashboard IS
        l_readings NUMBER;
        l_months NUMBER;
        l_batches NUMBER;
        l_alerts NUMBER;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        SELECT NVL(SUM(reading_count), 0), COUNT(*)
        INTO l_readings, l_months
        FROM V_MONTHLY_WATER_LEVELS;

        SELECT COUNT(*)
        INTO l_batches
        FROM IMPORT_REPORTS;

        SELECT COUNT(*)
        INTO l_alerts
        FROM V_OPEN_RISK_ALERTS;

        DBMS_OUTPUT.PUT_LINE('LAKE BURERA MONITORING DASHBOARD');
        DBMS_OUTPUT.PUT_LINE('Accepted readings: ' || TO_CHAR(l_readings));
        DBMS_OUTPUT.PUT_LINE('Station/source months: ' || TO_CHAR(l_months));
        DBMS_OUTPUT.PUT_LINE('Processed import batches: ' || TO_CHAR(l_batches));
        DBMS_OUTPUT.PUT_LINE('Open risk alerts: ' || TO_CHAR(l_alerts));
    END print_dashboard;

    PROCEDURE print_monthly_trend (
        p_station_code IN VARCHAR2,
        p_year IN NUMBER
    ) IS
        CURSOR c_months IS
            SELECT month_start, reading_count, average_level_m,
                   minimum_level_m, maximum_level_m
            FROM V_MONTHLY_WATER_LEVELS
            WHERE station_code = TRIM(p_station_code)
              AND EXTRACT(YEAR FROM month_start) = p_year
            ORDER BY month_start;
        l_found BOOLEAN := FALSE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        DBMS_OUTPUT.PUT_LINE(
            'MONTHLY WATER LEVELS: ' || TRIM(p_station_code) || ' / ' || p_year
        );

        FOR month_record IN c_months LOOP
            l_found := TRUE;
            DBMS_OUTPUT.PUT_LINE(
                TO_CHAR(month_record.month_start, 'YYYY-MM')
                || ' readings=' || month_record.reading_count
                || ' avg=' || TO_CHAR(month_record.average_level_m)
                || ' min=' || TO_CHAR(month_record.minimum_level_m)
                || ' max=' || TO_CHAR(month_record.maximum_level_m)
            );
        END LOOP;

        IF NOT l_found THEN
            DBMS_OUTPUT.PUT_LINE('No readings found for the requested station and year.');
        END IF;
    END print_monthly_trend;

    PROCEDURE print_import_quality IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        DBMS_OUTPUT.PUT_LINE('IMPORT QUALITY');
        FOR batch_record IN (
            SELECT batch_id, file_name, source_type, batch_status,
                   staged_records, pending_records, accepted_records,
                   rejected_records, missing_value_records, rejected_percent
            FROM V_IMPORT_QUALITY
            ORDER BY batch_id
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                'batch=' || batch_record.batch_id
                || ' file=' || batch_record.file_name
                || ' source=' || batch_record.source_type
                || ' status=' || batch_record.batch_status
                || ' staged=' || batch_record.staged_records
                || ' pending=' || batch_record.pending_records
                || ' accepted=' || NVL(TO_CHAR(batch_record.accepted_records), 'n/a')
                || ' rejected=' || NVL(TO_CHAR(batch_record.rejected_records), 'n/a')
                || ' missing=' || NVL(TO_CHAR(batch_record.missing_value_records), 'n/a')
                || ' rejected_pct=' || NVL(TO_CHAR(batch_record.rejected_percent), 'n/a')
            );
        END LOOP;
    END print_import_quality;

    PROCEDURE print_open_alerts IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        DBMS_OUTPUT.PUT_LINE('OPEN RISK ALERTS');
        FOR alert_record IN (
            SELECT alert_id, station_code, alert_type, severity,
                   alert_message, created_at
            FROM V_OPEN_RISK_ALERTS
            ORDER BY created_at DESC
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                '#' || alert_record.alert_id
                || ' ' || alert_record.severity
                || ' ' || alert_record.alert_type
                || ' station=' || alert_record.station_code
                || ' at=' || TO_CHAR(alert_record.created_at, 'YYYY-MM-DD HH24:MI')
                || ' ' || alert_record.alert_message
            );
        END LOOP;
    END print_open_alerts;

    PROCEDURE print_forecast_comparison IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        DBMS_OUTPUT.PUT_LINE('FORECAST METHOD COMPARISON');
        FOR forecast_record IN (
            SELECT station_code, method_code, method_name,
                   training_records, mae, rmse, mape
            FROM V_FORECAST_COMPARISON
            ORDER BY created_at DESC, method_code
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                forecast_record.station_code
                || ' ' || forecast_record.method_name
                || ' n=' || forecast_record.training_records
                || ' MAE=' || TO_CHAR(forecast_record.mae)
                || ' RMSE=' || TO_CHAR(forecast_record.rmse)
                || ' MAPE=' || TO_CHAR(forecast_record.mape)
            );
        END LOOP;
    END print_forecast_comparison;
END PKG_REPORTING;
/
