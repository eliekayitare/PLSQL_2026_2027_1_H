CREATE OR REPLACE PACKAGE sl_dob_import AUTHID DEFINER AS
    PROCEDURE process_batch(p_first_stage_id IN NUMBER, p_last_stage_id IN NUMBER);
END sl_dob_import;
/
SHOW ERRORS PACKAGE sl_dob_import

CREATE OR REPLACE PACKAGE BODY sl_dob_import AS
    FUNCTION source_date(p_value IN VARCHAR2) RETURN DATE IS
        l_result DATE;
    BEGIN
        IF REGEXP_LIKE(p_value, '^[0-9]{8}$', 'c') THEN
            SELECT TO_DATE(p_value DEFAULT NULL ON CONVERSION ERROR, 'FXYYYYMMDD')
            INTO l_result
            FROM dual;
        ELSIF REGEXP_LIKE(p_value, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$', 'c') THEN
            SELECT TO_DATE(p_value DEFAULT NULL ON CONVERSION ERROR, 'FXYYYY-MM-DD')
            INTO l_result
            FROM dual;
        END IF;

        RETURN l_result;
    END source_date;

    FUNCTION source_exclusion(
        p_category IN VARCHAR2, p_description IN VARCHAR2, p_comments IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        -- Match explicit record labels. Dismissed/resolved categories and
        -- ordinary narrative mentions of tests or deletions are retained.
        IF REGEXP_LIKE(p_category, '(^|-[[:space:]]*)DELETED[[:space:]]*$', 'i')
           OR REGEXP_LIKE(p_description,
               '^[[:space:]]*(RECORD DELETED|VIOLATION DELETED|DELETED RECORD|DELETED VIOLATION)[.]?[[:space:]]*$', 'i')
           OR REGEXP_LIKE(p_comments,
               '^[[:space:]]*(RECORD DELETED|VIOLATION DELETED|DELETED RECORD|DELETED VIOLATION)[.]?[[:space:]]*$', 'i') THEN
            RETURN 'SOURCE_DELETED_RECORD';
        ELSIF REGEXP_LIKE(p_category, '(^|-[[:space:]]*)TEST( RECORD| VIOLATION| ENTRY)?[[:space:]]*$', 'i')
           OR REGEXP_LIKE(p_description,
               '^[[:space:]]*(THIS IS A TEST( RECORD| VIOLATION| ENTRY)?|TEST RECORD|TEST VIOLATION|TEST ENTRY)[.]?[[:space:]]*$', 'i')
           OR REGEXP_LIKE(p_comments,
               '^[[:space:]]*(THIS IS A TEST( RECORD| VIOLATION| ENTRY)?|TEST RECORD|TEST VIOLATION|TEST ENTRY)[.]?[[:space:]]*$', 'i') THEN
            RETURN 'SOURCE_TEST_RECORD';
        END IF;
        RETURN NULL;
    END source_exclusion;

    PROCEDURE process_batch(p_first_stage_id IN NUMBER, p_last_stage_id IN NUMBER) IS
        CURSOR pending_rows IS
            SELECT *
            FROM sl_stg_dob_violations
            WHERE stage_id BETWEEN p_first_stage_id AND p_last_stage_id
              AND processing_status = 'NEW'
            ORDER BY stage_id;

        TYPE stage_rows IS TABLE OF pending_rows%ROWTYPE;
        TYPE id_list IS TABLE OF sl_stg_dob_violations.stage_id%TYPE;
        TYPE reason_list IS TABLE OF sl_rejected_records.rejection_reason%TYPE;
        TYPE widths IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(128);
        l_rows stage_rows;
        l_loaded id_list;
        l_rejected id_list;
        l_reasons reason_list;
        l_byte_width widths;
        l_char_width widths;
        l_reason sl_rejected_records.rejection_reason%TYPE;
        l_source_id VARCHAR2(100);
        l_bin VARCHAR2(100);
        l_description sl_stg_dob_violations.description%TYPE;
        l_issue_raw VARCHAR2(100);
        l_disposition_raw VARCHAR2(100);
        l_issue_date DATE;
        l_disposition_date DATE;
        l_property_id sl_properties.property_id%TYPE;
        l_existing PLS_INTEGER;

        FUNCTION fits(p_column IN VARCHAR2, p_value IN VARCHAR2) RETURN BOOLEAN IS
        BEGIN
            RETURN p_value IS NULL OR (
                LENGTHB(p_value) <= l_byte_width(p_column)
                AND LENGTH(p_value) <= l_char_width(p_column)
            );
        END fits;
    BEGIN
        SAVEPOINT sl_dob_import_start;
        IF p_first_stage_id IS NULL OR p_last_stage_id IS NULL
           OR p_first_stage_id < 1 OR p_first_stage_id > p_last_stage_id
           OR p_first_stage_id <> TRUNC(p_first_stage_id)
           OR p_last_stage_id <> TRUNC(p_last_stage_id) THEN
            RAISE_APPLICATION_ERROR(-20001, 'Supply a valid inclusive range of stage IDs.');
        END IF;

        -- Serialize this package with staging and with other package runs.
        LOCK TABLE sl_stg_dob_violations IN EXCLUSIVE MODE NOWAIT;

        FOR col IN (
            SELECT table_name, column_name, data_length, char_length
            FROM user_tab_columns
            WHERE table_name IN ('SL_PROPERTIES', 'SL_VIOLATIONS')
              AND data_type IN ('VARCHAR2', 'CHAR')
        ) LOOP
            l_byte_width(col.table_name || '.' || col.column_name) := col.data_length;
            l_char_width(col.table_name || '.' || col.column_name) := col.char_length;
        END LOOP;

        OPEN pending_rows;
        LOOP
            FETCH pending_rows BULK COLLECT INTO l_rows LIMIT 500;
            EXIT WHEN l_rows.COUNT = 0;
            l_loaded := id_list();
            l_rejected := id_list();
            l_reasons := reason_list();

            FOR i IN 1 .. l_rows.COUNT LOOP
                l_reason := source_exclusion(
                    l_rows(i).violation_category, l_rows(i).description, l_rows(i).disposition_comments
                );
                l_property_id := NULL;
                l_source_id := TRIM(l_rows(i).isn_dob_bis_viol);
                l_bin := TRIM(l_rows(i).bin);
                l_description := l_rows(i).description;
                IF REGEXP_LIKE(l_description, '^[[:space:]]*$', 'c') THEN
                    l_description := NULL;
                END IF;
                l_issue_raw := TRIM(l_rows(i).issue_date);
                l_disposition_raw := TRIM(l_rows(i).disposition_date);
                l_issue_date := source_date(l_issue_raw);
                l_disposition_date := source_date(l_disposition_raw);

                -- Blank, zero, or a borough-only BIN does not identify a building.
                IF REGEXP_LIKE(l_bin, '^0+$|^[1-5]000000$', 'c') THEN
                    l_bin := NULL;
                END IF;

                IF l_reason IS NOT NULL THEN
                    NULL; -- Keep the source exclusion reason.
                ELSIF l_source_id IS NULL THEN
                    l_reason := 'MISSING_SOURCE_ID';
                ELSIF NOT REGEXP_LIKE(l_source_id, '^[0-9]+$', 'c')
                   OR NOT fits('SL_VIOLATIONS.SOURCE_RECORD_ID', l_source_id) THEN
                    l_reason := 'INVALID_SOURCE_ID';
                ELSIF l_issue_raw IS NULL THEN
                    l_reason := 'MISSING_ISSUE_DATE';
                ELSIF l_issue_date IS NULL THEN
                    l_reason := 'INVALID_ISSUE_DATE';
                ELSIF l_disposition_raw IS NOT NULL AND l_disposition_date IS NULL THEN
                    l_reason := 'INVALID_DISPOSITION_DATE';
                ELSIF l_bin IS NOT NULL AND NOT REGEXP_LIKE(l_bin, '^[1-5][0-9]{6}$', 'c') THEN
                    l_reason := 'INVALID_BIN';
                ELSIF NOT fits('SL_VIOLATIONS.VIOLATION_NUMBER', TRIM(l_rows(i).violation_number))
                   OR NOT fits('SL_VIOLATIONS.VIOLATION_TYPE_CODE', TRIM(l_rows(i).violation_type_code))
                   OR NOT fits('SL_VIOLATIONS.DESCRIPTION', l_description)
                   OR NOT fits('SL_VIOLATIONS.DISPOSITION_COMMENTS', l_rows(i).disposition_comments) THEN
                    l_reason := 'VIOLATION_TEXT_TOO_LONG';
                ELSIF l_bin IS NOT NULL AND (
                       NOT fits('SL_PROPERTIES.BOROUGH', TRIM(l_rows(i).boro))
                    OR NOT fits('SL_PROPERTIES.BLOCK_CODE', TRIM(l_rows(i).block))
                    OR NOT fits('SL_PROPERTIES.LOT_CODE', TRIM(l_rows(i).lot))
                    OR NOT fits('SL_PROPERTIES.HOUSE_NUMBER', TRIM(l_rows(i).house_number))
                    OR NOT fits('SL_PROPERTIES.STREET', TRIM(l_rows(i).street))
                ) THEN
                    l_reason := 'PROPERTY_TEXT_TOO_LONG';
                END IF;

                IF l_reason IS NULL THEN
                    SELECT COUNT(*) INTO l_existing
                    FROM sl_violations
                    WHERE source_record_id = l_source_id;
                    IF l_existing > 0 THEN
                        l_reason := 'DUPLICATE_SOURCE_ID';
                    END IF;
                END IF;

                IF l_reason IS NOT NULL THEN
                    l_rejected.EXTEND;
                    l_reasons.EXTEND;
                    l_rejected(l_rejected.LAST) := l_rows(i).stage_id;
                    l_reasons(l_reasons.LAST) := l_reason;
                    CONTINUE;
                END IF;

                IF l_bin IS NOT NULL THEN
                    MERGE INTO sl_properties property
                    USING (SELECT l_bin AS bin FROM dual) source
                    ON (property.nyc_bin = source.bin)
                    WHEN NOT MATCHED THEN
                        INSERT (nyc_bin, borough, block_code, lot_code, house_number, street)
                        VALUES (source.bin, TRIM(l_rows(i).boro), TRIM(l_rows(i).block),
                                TRIM(l_rows(i).lot), TRIM(l_rows(i).house_number), TRIM(l_rows(i).street));

                    SELECT property_id INTO l_property_id
                    FROM sl_properties WHERE nyc_bin = l_bin;
                END IF;

                INSERT INTO sl_violations (
                    source_record_id, property_id, violation_number, violation_type_code,
                    issue_date, description, disposition_date, disposition_comments, source_system
                ) VALUES (
                    l_source_id, l_property_id, TRIM(l_rows(i).violation_number),
                    TRIM(l_rows(i).violation_type_code), l_issue_date, l_description,
                    l_disposition_date, l_rows(i).disposition_comments, 'NYC_DOB_BIS'
                );
                l_loaded.EXTEND;
                l_loaded(l_loaded.LAST) := l_rows(i).stage_id;
            END LOOP;

            IF l_loaded.COUNT > 0 THEN
                FORALL i IN 1 .. l_loaded.COUNT
                    UPDATE sl_stg_dob_violations SET processing_status = 'LOADED'
                    WHERE stage_id = l_loaded(i);
            END IF;

            IF l_rejected.COUNT > 0 THEN
                FORALL i IN 1 .. l_rejected.COUNT
                    INSERT INTO sl_rejected_records (stage_id, rejection_reason)
                    VALUES (l_rejected(i), l_reasons(i));

                FORALL i IN 1 .. l_rejected.COUNT
                    UPDATE sl_stg_dob_violations SET processing_status = 'REJECTED'
                    WHERE stage_id = l_rejected(i);
            END IF;
        END LOOP;
        CLOSE pending_rows;
    EXCEPTION
        WHEN OTHERS THEN
            IF pending_rows%ISOPEN THEN
                CLOSE pending_rows;
            END IF;
            ROLLBACK TO sl_dob_import_start;
            RAISE;
    END process_batch;
END sl_dob_import;
/
SHOW ERRORS PACKAGE BODY sl_dob_import

SELECT object_type, status
FROM user_objects
WHERE object_name = 'SL_DOB_IMPORT'
ORDER BY object_type;
