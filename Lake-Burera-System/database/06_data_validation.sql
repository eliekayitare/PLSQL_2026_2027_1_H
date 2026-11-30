
-- ===========================================
-- LAKE BURERA WATER-LEVEL MONITORING SYSTEM
-- File: 06_data_validation.sql
-- Package: PKG_DATA_VALIDATION
-- ===========================================

CREATE OR REPLACE PACKAGE PKG_DATA_VALIDATION AS

    -- Custom exceptions
    e_batch_not_found EXCEPTION;
    e_batch_not_processable EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_batch_not_found, -20001);
    PRAGMA EXCEPTION_INIT(e_batch_not_processable, -20002);

    -- Process one import batch
    PROCEDURE create_batch (
        p_source_type IN VARCHAR2,
        p_file_name IN VARCHAR2,
        p_batch_id OUT NUMBER
    );

    PROCEDURE complete_batch (
        p_batch_id IN NUMBER
    );

    PROCEDURE fail_batch (
        p_batch_id IN NUMBER
    );

    PROCEDURE reprocess_batch (
        p_batch_id IN NUMBER
    );

    PROCEDURE process_batch (
        p_batch_id IN NUMBER
    );

    -- Process all pending import batches
    PROCEDURE process_all_batches;

    -- Retrieve the current status of a batch
    FUNCTION get_batch_status (
        p_batch_id IN NUMBER
    ) RETURN VARCHAR2;

END PKG_DATA_VALIDATION;
/



CREATE OR REPLACE PACKAGE BODY PKG_DATA_VALIDATION AS

    c_limit CONSTANT PLS_INTEGER := 1000;

    CURSOR c_staging(p_batch_id NUMBER, p_source_id NUMBER) IS
        SELECT
            normalized.staging_id,
            normalized.source_row_number,
            normalized.station_code,
            normalized.observed_at_raw,
            normalized.water_level_raw,
            ROW_NUMBER() OVER (
                PARTITION BY normalized.station_id, normalized.observed_at_utc
                ORDER BY normalized.staging_id
            ) AS duplicate_rank,
            normalized.station_id,
            readings.reading_id AS existing_reading_id
        FROM (
            SELECT
                st.staging_id,
                st.source_row_number,
                st.station_code,
                st.observed_at_raw,
                st.water_level_raw,
                s.station_id,
                CASE
                    WHEN TRIM(st.observed_at_raw) IS NOT NULL
                     AND VALIDATE_CONVERSION(
                         TRIM(st.observed_at_raw)
                         AS TIMESTAMP WITH TIME ZONE,
                         'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
                     ) = 1
                    THEN CAST(
                        SYS_EXTRACT_UTC(
                            TO_TIMESTAMP_TZ(
                                TRIM(st.observed_at_raw),
                                'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
                            )
                        ) AS TIMESTAMP
                    )
                END AS observed_at_utc
            FROM STAGING_WATER_LEVELS st
            LEFT JOIN STATIONS s
                ON s.station_code = TRIM(st.station_code)
            WHERE st.batch_id = p_batch_id
              AND st.processing_status = 'PENDING'
        ) normalized
        LEFT JOIN WATER_LEVEL_READINGS readings
            ON readings.station_id = normalized.station_id
           AND readings.source_id = p_source_id
           AND readings.observed_at = normalized.observed_at_utc
        ORDER BY normalized.source_row_number;

    TYPE t_staging_tab IS TABLE OF c_staging%ROWTYPE
        INDEX BY PLS_INTEGER;

    TYPE t_number_tab IS TABLE OF NUMBER
        INDEX BY PLS_INTEGER;

    TYPE t_varchar_tab IS TABLE OF VARCHAR2(4000)
        INDEX BY PLS_INTEGER;

    TYPE t_timestamp_tab IS TABLE OF TIMESTAMP
        INDEX BY PLS_INTEGER;

    TYPE t_status_tab IS TABLE OF VARCHAR2(10)
        INDEX BY PLS_INTEGER;

    PROCEDURE create_batch (
        p_source_type IN VARCHAR2,
        p_file_name IN VARCHAR2,
        p_batch_id OUT NUMBER
    ) IS
        l_source_id DATA_SOURCES.source_id%TYPE;
        l_existing_batch_count NUMBER;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        IF TRIM(p_source_type) IS NULL OR TRIM(p_file_name) IS NULL THEN
            RAISE_APPLICATION_ERROR(
                -20060,
                'Source type and import file name are required.'
            );
        END IF;

        BEGIN
            SELECT source_id
            INTO l_source_id
            FROM DATA_SOURCES
            WHERE source_type = UPPER(TRIM(p_source_type));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20061, 'Requested data source does not exist.');
        END;

        SELECT COUNT(*)
        INTO l_existing_batch_count
        FROM IMPORT_BATCHES
        WHERE source_id = l_source_id
          AND file_name = TRIM(p_file_name)
          AND batch_status IN ('PROCESSING', 'COMPLETED');

        IF l_existing_batch_count > 0 THEN
            RAISE_APPLICATION_ERROR(
                -20067,
                'This source file already has a PROCESSING or COMPLETED batch.'
            );
        END IF;

        INSERT INTO IMPORT_BATCHES (
            source_id,
            initiated_by_user_id,
            file_name,
            batch_status,
            started_at
        )
        VALUES (
            l_source_id,
            PKG_SECURITY.current_user_id,
            TRIM(p_file_name),
            'PROCESSING',
            SYSTIMESTAMP
        )
        RETURNING batch_id INTO p_batch_id;
    END create_batch;

    PROCEDURE complete_batch(p_batch_id IN NUMBER) IS
        l_batch_status IMPORT_BATCHES.batch_status%TYPE;
        l_staged_count NUMBER;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SELECT batch_status
        INTO l_batch_status
        FROM IMPORT_BATCHES
        WHERE batch_id = p_batch_id
        FOR UPDATE;

        IF l_batch_status <> 'PROCESSING' THEN
            RAISE_APPLICATION_ERROR(
                -20062,
                'Only a PROCESSING import batch can be completed.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_staged_count
        FROM STAGING_WATER_LEVELS
        WHERE batch_id = p_batch_id;

        IF l_staged_count = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20063,
                'An import batch with no staging rows cannot be completed.'
            );
        END IF;

        UPDATE IMPORT_BATCHES
        SET batch_status = 'COMPLETED'
        WHERE batch_id = p_batch_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Import batch not found: ' || p_batch_id);
    END complete_batch;

    PROCEDURE fail_batch(p_batch_id IN NUMBER) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        UPDATE IMPORT_BATCHES
        SET batch_status = 'FAILED'
        WHERE batch_id = p_batch_id
          AND batch_status = 'PROCESSING';

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20064,
                'Import batch is missing or is no longer PROCESSING.'
            );
        END IF;
    END fail_batch;

    PROCEDURE reprocess_batch(p_batch_id IN NUMBER) IS
        l_batch_status IMPORT_BATCHES.batch_status%TYPE;
        l_alert_count NUMBER;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        SAVEPOINT before_batch_reprocessing;

        SELECT batch_status
        INTO l_batch_status
        FROM IMPORT_BATCHES
        WHERE batch_id = p_batch_id
        FOR UPDATE;

        IF l_batch_status <> 'COMPLETED' THEN
            RAISE_APPLICATION_ERROR(
                -20065,
                'Only completed batches can be safely reprocessed.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_alert_count
        FROM RISK_ALERTS a
        JOIN WATER_LEVEL_READINGS r ON r.reading_id = a.reading_id
        WHERE r.batch_id = p_batch_id;

        IF l_alert_count > 0 THEN
            RAISE_APPLICATION_ERROR(
                -20066,
                'Batch has linked risk alerts; resolve or archive them before reprocessing.'
            );
        END IF;

        DELETE FROM WATER_LEVEL_READINGS
        WHERE batch_id = p_batch_id;

        DELETE FROM REJECTED_RECORDS
        WHERE batch_id = p_batch_id;

        DELETE FROM IMPORT_REPORTS
        WHERE batch_id = p_batch_id;

        UPDATE STAGING_WATER_LEVELS
        SET processing_status = 'PENDING'
        WHERE batch_id = p_batch_id;

        process_batch(p_batch_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO before_batch_reprocessing;
            RAISE_APPLICATION_ERROR(-20001, 'Import batch not found: ' || p_batch_id);
        WHEN OTHERS THEN
            ROLLBACK TO before_batch_reprocessing;
            RAISE;
    END reprocess_batch;


    PROCEDURE process_batch(p_batch_id IN NUMBER) IS

        l_staging_records t_staging_tab;

        l_staging_ids t_number_tab;
        l_staging_statuses t_status_tab;

        l_reading_station_ids t_number_tab;
        l_reading_source_ids t_number_tab;
        l_reading_timestamps t_timestamp_tab;
        l_reading_levels t_number_tab;

        l_rejected_rows t_number_tab;
        l_rejected_records t_varchar_tab;
        l_rejection_reasons t_varchar_tab;

        l_source_id NUMBER;
        l_batch_status VARCHAR2(20);

        l_total_count NUMBER := 0;
        l_pending_count NUMBER := 0;
        l_accepted_count NUMBER := 0;
        l_rejected_count NUMBER := 0;
        l_missing_count NUMBER := 0;

        l_status_index PLS_INTEGER := 0;
        l_valid_index PLS_INTEGER := 0;
        l_rejected_index PLS_INTEGER := 0;

        l_reason VARCHAR2(4000);
        l_timestamp TIMESTAMP;
        l_water_level NUMBER;

    BEGIN

        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SAVEPOINT before_batch_processing;

        SELECT source_id, batch_status
        INTO l_source_id, l_batch_status
        FROM IMPORT_BATCHES
        WHERE batch_id = p_batch_id;

        IF l_batch_status <> 'COMPLETED' THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                'Only completed import batches can be processed.'
            );
        END IF;

        SELECT COUNT(*)
        INTO l_total_count
        FROM STAGING_WATER_LEVELS
        WHERE batch_id = p_batch_id;

        IF l_total_count = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20003,
                'This batch contains no staging records.'
            );
        END IF;

        DECLARE
            l_existing_report NUMBER;
        BEGIN
            SELECT COUNT(*)
            INTO l_existing_report
            FROM IMPORT_REPORTS
            WHERE batch_id = p_batch_id;

            IF l_existing_report > 0 THEN
                RAISE_APPLICATION_ERROR(
                    -20004,
                    'This batch has already been processed.'
                );
            END IF;
        END;

        SELECT COUNT(*)
        INTO l_pending_count
        FROM STAGING_WATER_LEVELS
        WHERE batch_id = p_batch_id
          AND processing_status = 'PENDING';

        IF l_pending_count <> l_total_count THEN
            RAISE_APPLICATION_ERROR(
                -20005,
                'Batch contains rows that are not pending; no report exists.'
            );
        END IF;

        OPEN c_staging(p_batch_id, l_source_id);

        LOOP

            FETCH c_staging
            BULK COLLECT INTO l_staging_records
            LIMIT c_limit;

            EXIT WHEN l_staging_records.COUNT = 0;

            FOR i IN 1 .. l_staging_records.COUNT LOOP

                l_reason := NULL;

                IF TRIM(l_staging_records(i).station_code) IS NULL THEN
                    l_reason := 'Missing station code';

                    l_missing_count := l_missing_count + 1;

                ELSIF l_staging_records(i).station_id IS NULL THEN
                    l_reason := 'Unknown station code';

                ELSIF TRIM(l_staging_records(i).observed_at_raw) IS NULL THEN
                    l_reason := 'Missing observation timestamp';

                    l_missing_count := l_missing_count + 1;

                ELSIF VALIDATE_CONVERSION(
                    TRIM(l_staging_records(i).observed_at_raw)
                    AS TIMESTAMP WITH TIME ZONE,
                    'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
                ) = 0 THEN
                    l_reason := 'Invalid observation timestamp';

                ELSIF TRIM(l_staging_records(i).water_level_raw) IS NULL THEN
                    l_reason := 'Missing water-level value';

                    l_missing_count := l_missing_count + 1;

                ELSIF VALIDATE_CONVERSION(
                    TRIM(l_staging_records(i).water_level_raw)
                    AS NUMBER,
                    '999999999999999999D999999999999999999',
                    'NLS_NUMERIC_CHARACTERS=''.,'''
                ) = 0 THEN
                    l_reason := 'Invalid numeric water-level value';

                ELSIF l_staging_records(i).duplicate_rank > 1 THEN
                    l_reason := 'Duplicate timestamp within batch';

                ELSIF l_staging_records(i).existing_reading_id IS NOT NULL THEN
                    l_reason := 'Duplicate timestamp already loaded for source';

                END IF;


                IF l_reason IS NULL THEN

                    BEGIN

                        SELECT CAST(
                            SYS_EXTRACT_UTC(
                                TO_TIMESTAMP_TZ(
                                    TRIM(l_staging_records(i).observed_at_raw),
                                    'YYYY-MM-DD"T"HH24:MI:SS.FF7TZH:TZM'
                                )
                            ) AS TIMESTAMP
                        )
                        INTO l_timestamp
                        FROM dual;

                        l_water_level :=
                            ROUND(TO_NUMBER(
                                TRIM(l_staging_records(i).water_level_raw),
                                '999999999999999999D999999999999999999',
                                'NLS_NUMERIC_CHARACTERS=''.,'''
                            ), 4);

                        l_valid_index := l_valid_index + 1;

                        l_reading_station_ids(l_valid_index) :=
                            l_staging_records(i).station_id;

                        l_reading_source_ids(l_valid_index) :=
                            l_source_id;

                        l_reading_timestamps(l_valid_index) :=
                            l_timestamp;

                        l_reading_levels(l_valid_index) :=
                            l_water_level;

                    EXCEPTION
                        WHEN OTHERS THEN
                            l_reason := 'Data conversion failed: ' || SQLERRM;
                    END;

                END IF;


                l_status_index := l_status_index + 1;

                l_staging_ids(l_status_index) :=
                    l_staging_records(i).staging_id;


                IF l_reason IS NULL THEN

                    l_staging_statuses(l_status_index) := 'ACCEPTED';

                ELSE

                    l_staging_statuses(l_status_index) := 'REJECTED';

                    l_rejected_index := l_rejected_index + 1;

                    l_rejected_rows(l_rejected_index) :=
                        l_staging_records(i).source_row_number;

                    l_rejected_records(l_rejected_index) :=
                        l_staging_records(i).station_code || ',' ||
                        l_staging_records(i).observed_at_raw || ',' ||
                        NVL(l_staging_records(i).water_level_raw, '<NULL>');

                    l_rejection_reasons(l_rejected_index) := l_reason;

                    IF l_reason IS NOT NULL THEN
                        l_rejected_count := l_rejected_count + 1;
                    END IF;

                END IF;

            END LOOP;


            IF l_valid_index > 0 THEN

                FORALL i IN 1 .. l_valid_index

                    INSERT INTO WATER_LEVEL_READINGS (
                        station_id,
                        source_id,
                        batch_id,
                        observed_at,
                        water_level_m
                    )
                    VALUES (
                        l_reading_station_ids(i),
                        l_reading_source_ids(i),
                        p_batch_id,
                        l_reading_timestamps(i),
                        l_reading_levels(i)
                    );

                l_accepted_count := l_accepted_count + l_valid_index;

                l_valid_index := 0;

            END IF;


            IF l_rejected_index > 0 THEN

                FORALL i IN 1 .. l_rejected_index

                    INSERT INTO REJECTED_RECORDS (
                        batch_id,
                        source_row_number,
                        raw_record,
                        rejection_reason,
                        rejected_at
                    )
                    VALUES (
                        p_batch_id,
                        l_rejected_rows(i),
                        l_rejected_records(i),
                        l_rejection_reasons(i),
                        SYSTIMESTAMP
                    );

                l_rejected_index := 0;

            END IF;


            FORALL i IN 1 .. l_status_index

                UPDATE STAGING_WATER_LEVELS
                SET processing_status = l_staging_statuses(i)
                WHERE staging_id = l_staging_ids(i);

            l_status_index := 0;

        END LOOP;

        CLOSE c_staging;


        INSERT INTO IMPORT_REPORTS (
            batch_id,
            total_records,
            accepted_records,
            rejected_records,
            missing_value_records,
            generated_at
        )
        VALUES (
            p_batch_id,
            l_total_count,
            l_accepted_count,
            l_rejected_count,
            l_missing_count,
            SYSTIMESTAMP
        );

        PKG_SECURITY.write_audit(
            'IMPORT',
            'IMPORT_BATCHES',
            TO_CHAR(p_batch_id),
            NULL,
            'total=' || l_total_count
                || '; accepted=' || l_accepted_count
                || '; rejected=' || l_rejected_count
                || '; missing=' || l_missing_count,
            'Staging batch validation completed.'
        );

    EXCEPTION

        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO before_batch_processing;

            RAISE_APPLICATION_ERROR(
                -20001,
                'Import batch not found: ' || p_batch_id
            );

        WHEN OTHERS THEN

            IF c_staging%ISOPEN THEN
                CLOSE c_staging;
            END IF;

            ROLLBACK TO before_batch_processing;

            RAISE;

    END process_batch;


    PROCEDURE process_all_batches IS

    BEGIN

        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        FOR batch_record IN (
            SELECT batch_id
            FROM IMPORT_BATCHES
            WHERE batch_status = 'COMPLETED'
              AND EXISTS (
                  SELECT 1
                  FROM STAGING_WATER_LEVELS st
                  WHERE st.batch_id = IMPORT_BATCHES.batch_id
                    AND st.processing_status = 'PENDING'
              )
            ORDER BY batch_id
        ) LOOP

            process_batch(batch_record.batch_id);

        END LOOP;

    END process_all_batches;


    FUNCTION get_batch_status(p_batch_id IN NUMBER)
    RETURN VARCHAR2 IS

        l_status VARCHAR2(20);

    BEGIN

        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        SELECT batch_status
        INTO l_status
        FROM IMPORT_BATCHES
        WHERE batch_id = p_batch_id;

        RETURN l_status;

    EXCEPTION

        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(
                -20001,
                'Import batch not found: ' || p_batch_id
            );

    END get_batch_status;

END PKG_DATA_VALIDATION;
/

