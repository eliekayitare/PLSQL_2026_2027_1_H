

SET SERVEROUTPUT ON SIZE UNLIMITED

-- PART 1: LOAD
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE ext_traffic';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -942 THEN RAISE; END IF;
END;
/

-- ext_traffic
CREATE TABLE ext_traffic (
    holiday              VARCHAR2(100),
    temp                 VARCHAR2(50),
    rain_1h              VARCHAR2(50),
    snow_1h              VARCHAR2(50),
    clouds_all           VARCHAR2(50),
    weather_main         VARCHAR2(100),
    weather_description  VARCHAR2(200),
    date_time            VARCHAR2(50),
    traffic_volume       VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY data_dir
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE
        SKIP 1
        BADFILE 'ext_traffic.bad'
        LOGFILE 'ext_traffic.log'
        FIELDS TERMINATED BY ','
        MISSING FIELD VALUES ARE NULL
        (holiday CHAR(100), temp CHAR(50), rain_1h CHAR(50), snow_1h CHAR(50),
         clouds_all CHAR(50), weather_main CHAR(100), weather_description CHAR(200),
         date_time CHAR(50), traffic_volume CHAR(50))
    )
    LOCATION ('Metro_Interstate_Traffic_Volume.csv')
)
REJECT LIMIT UNLIMITED;

-- Load
SELECT COUNT(*) AS rows_in_file FROM ext_traffic;

EXEC pkg_ui.run_load(fn_user_id('admin_grace'), 'Y');

-- PART 2: PREDICTION
BEGIN
    pkg_forecast.evaluate_last_week(
        p_user_id   => fn_user_id('admin_grace'),
        p_road_id   => fn_road_id('I-94', 'WB'),
        p_test_from => DATE '2018-09-03',
        p_test_to   => DATE '2018-09-30');

    pkg_forecast.generate_last_week(
        p_user_id => fn_user_id('admin_grace'),
        p_road_id => fn_road_id('I-94', 'WB'),
        p_from    => DATE '2018-10-01',
        p_days    => 7);

    COMMIT;
END;
/
