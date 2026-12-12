-- Run before compiling 04_dob_import_package.sql. Existing rows are preserved.
DECLARE
    l_column_count PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO l_column_count
    FROM user_tab_columns
    WHERE table_name = 'SL_STG_DOB_VIOLATIONS'
      AND column_name = 'VIOLATION_CATEGORY';

    IF l_column_count = 0 THEN
        EXECUTE IMMEDIATE
            'ALTER TABLE sl_stg_dob_violations ADD (violation_category VARCHAR2(100 BYTE))';
    END IF;
END;
/

SELECT column_name, data_type, data_length, nullable
FROM user_tab_columns
WHERE table_name = 'SL_STG_DOB_VIOLATIONS' AND column_name = 'VIOLATION_CATEGORY';
