-- =====================================================================
-- 00_drop_all.sql
-- Drops every project table so the scripts can be re-run from scratch.
-- Children are listed before parents. Missing tables are skipped.
-- =====================================================================
BEGIN
    FOR t IN (
        SELECT column_value AS table_name
        FROM   TABLE(sys.odcivarchar2list(
                   'AUDIT_LOG', 'INCIDENTS', 'ROADWORK_PERMITS', 'JAM_ALERTS',
                   'FORECAST_EVALUATIONS', 'TRAFFIC_FORECASTS', 'WEATHER_CONDITIONS',
                   'TRAFFIC_HOURS', 'LOAD_REJECTS', 'STG_TRAFFIC_RAW', 'LOAD_RUNS',
                   'HOLIDAYS', 'LOCATIONS', 'ROADS', 'ROLE_PERMISSIONS',
                   'APP_USERS', 'ROLES', 'EXT_TRAFFIC'))
    ) LOOP
        BEGIN
            EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
            DBMS_OUTPUT.PUT_LINE('Dropped ' || t.table_name);
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -942 THEN   -- table does not exist
                    NULL;
                ELSE
                    RAISE;
                END IF;
        END;
    END LOOP;
END;
/