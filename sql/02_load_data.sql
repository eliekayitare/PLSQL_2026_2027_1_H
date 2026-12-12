-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 02: load raw data, then clean it with PL/SQL
-- Run as QUAKE, after the directory QUAKE_DIR has been granted

SET SERVEROUTPUT ON

-- External table: Oracle reads the CSV files directly
CREATE TABLE ext_earthquakes (
    time_txt         VARCHAR2(40),
    latitude         VARCHAR2(40),
    longitude        VARCHAR2(40),
    depth            VARCHAR2(40),
    mag              VARCHAR2(40),
    mag_type         VARCHAR2(40),
    nst              VARCHAR2(40),
    gap              VARCHAR2(40),
    dmin             VARCHAR2(40),
    rms              VARCHAR2(40),
    net              VARCHAR2(40),
    event_id         VARCHAR2(60),
    updated_txt      VARCHAR2(40),
    place            VARCHAR2(300),
    event_type       VARCHAR2(60),
    horizontal_error VARCHAR2(40),
    depth_error      VARCHAR2(40),
    mag_error        VARCHAR2(40),
    mag_nst          VARCHAR2(40),
    status           VARCHAR2(40),
    location_source  VARCHAR2(40),
    mag_source       VARCHAR2(40)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY quake_dir
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY 0X'0A'
        CHARACTERSET AL32UTF8
        NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL
    )
    LOCATION ('quakes_2010_2017.csv', 'quakes_2018_2025.csv')
)
REJECT LIMIT UNLIMITED;

-- Application users (one for each role)
INSERT INTO app_users (username, full_name, role_id)
SELECT 'ADMIN1', 'System Administrator', role_id FROM roles
WHERE role_name = 'ADMIN'
  AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'ADMIN1');

INSERT INTO app_users (username, full_name, role_id)
SELECT 'OFFICER1', 'Disaster Management Officer', role_id FROM roles
WHERE role_name = 'OFFICER'
  AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'OFFICER1');

INSERT INTO app_users (username, full_name, role_id)
SELECT 'PUBLIC1', 'Public User', role_id FROM roles
WHERE role_name = 'PUBLIC'
  AND NOT EXISTS (SELECT 1 FROM app_users WHERE username = 'PUBLIC1');

COMMIT;

-- Checks who is allowed to do what
CREATE OR REPLACE PACKAGE pkg_security AS
    PROCEDURE require_role(p_username VARCHAR2, p_role VARCHAR2,
                           p_other_role VARCHAR2 DEFAULT NULL);
    FUNCTION get_user_id(p_username VARCHAR2) RETURN NUMBER;
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

    PROCEDURE require_role(p_username VARCHAR2, p_role VARCHAR2,
                           p_other_role VARCHAR2 DEFAULT NULL) IS
        v_active app_users.is_active%TYPE;
        v_role   roles.role_name%TYPE;
    BEGIN
        SELECT u.is_active, r.role_name
          INTO v_active, v_role
          FROM app_users u
          JOIN roles r ON r.role_id = u.role_id
         WHERE u.username = UPPER(p_username);

        IF v_active = 'N' THEN
            RAISE_APPLICATION_ERROR(-20002,
                'Account ' || p_username || ' is inactive.');
        END IF;

        IF v_role <> p_role
           AND (p_other_role IS NULL OR v_role <> p_other_role) THEN
            RAISE_APPLICATION_ERROR(-20003,
                'Role ' || v_role || ' is not allowed to do this action.');
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Unknown user: ' || p_username);
    END require_role;

    FUNCTION get_user_id(p_username VARCHAR2) RETURN NUMBER IS
        v_id app_users.user_id%TYPE;
    BEGIN
        SELECT user_id INTO v_id
          FROM app_users
         WHERE username = UPPER(p_username);
        RETURN v_id;
    END get_user_id;

END pkg_security;
/

-- Loads and cleans the data
CREATE OR REPLACE PACKAGE pkg_import AS
    PROCEDURE load_data(p_username VARCHAR2);
END pkg_import;
/

CREATE OR REPLACE PACKAGE BODY pkg_import AS

    -- Finds a region, or creates it the first time it appears
    FUNCTION get_region_id(p_name VARCHAR2) RETURN NUMBER IS
        v_id regions.region_id%TYPE;
    BEGIN
        SELECT region_id INTO v_id FROM regions WHERE region_name = p_name;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            INSERT INTO regions (region_name) VALUES (p_name)
            RETURNING region_id INTO v_id;
            RETURN v_id;
    END get_region_id;

    PROCEDURE add_mag_type(p_type VARCHAR2) IS
    BEGIN
        INSERT INTO mag_types (mag_type) VALUES (p_type);
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN NULL;
    END add_mag_type;

    PROCEDURE load_data(p_username VARCHAR2) IS
        CURSOR c_raw IS SELECT * FROM stg_earthquakes;

        TYPE t_raw_tab   IS TABLE OF c_raw%ROWTYPE;
        TYPE t_quake_tab IS TABLE OF earthquakes%ROWTYPE INDEX BY PLS_INTEGER;
        TYPE t_bad_tab   IS TABLE OF rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
        TYPE t_seen_tab  IS TABLE OF BOOLEAN INDEX BY VARCHAR2(60);

        v_raw       t_raw_tab;
        v_good      t_quake_tab;
        v_bad       t_bad_tab;
        v_seen      t_seen_tab;
        v_q         earthquakes%ROWTYPE;
        v_empty     earthquakes%ROWTYPE;
        v_import_id data_imports.import_id%TYPE;
        v_reason    VARCHAR2(300);
        v_count     NUMBER;
        v_read      NUMBER := 0;
        v_loaded    NUMBER := 0;
        v_rejected  NUMBER := 0;
        e_bad_row   EXCEPTION;
    BEGIN
        pkg_security.require_role(p_username, 'ADMIN');

        EXECUTE IMMEDIATE
            'ALTER SESSION SET NLS_NUMERIC_CHARACTERS = ''.,''';

        -- Step 1: raw files into the staging table (header lines removed)
        DELETE FROM stg_earthquakes;
        INSERT INTO stg_earthquakes
        SELECT * FROM ext_earthquakes
         WHERE NVL(time_txt, '?') <> 'time';

        INSERT INTO data_imports (imported_by)
        VALUES (pkg_security.get_user_id(p_username))
        RETURNING import_id INTO v_import_id;

        -- Step 2: check every row, 1000 at a time
        OPEN c_raw;
        LOOP
            FETCH c_raw BULK COLLECT INTO v_raw LIMIT 1000;
            EXIT WHEN v_raw.COUNT = 0;

            v_good.DELETE;
            v_bad.DELETE;

            FOR i IN 1 .. v_raw.COUNT LOOP
                v_read := v_read + 1;
                BEGIN
                    v_q := v_empty;

                    IF v_raw(i).event_id IS NULL THEN
                        v_reason := 'Missing event ID';
                        RAISE e_bad_row;
                    END IF;

                    IF v_seen.EXISTS(v_raw(i).event_id) THEN
                        v_reason := 'Duplicate event ID in files';
                        RAISE e_bad_row;
                    END IF;
                    v_seen(v_raw(i).event_id) := TRUE;

                    SELECT COUNT(*) INTO v_count FROM earthquakes
                     WHERE event_id = v_raw(i).event_id;
                    IF v_count > 0 THEN
                        v_reason := 'Already loaded earlier';
                        RAISE e_bad_row;
                    END IF;

                    IF LOWER(TRIM(v_raw(i).event_type)) <> 'earthquake' THEN
                        v_reason := 'Not an earthquake: ' || v_raw(i).event_type;
                        RAISE e_bad_row;
                    END IF;

                    IF v_raw(i).time_txt IS NULL
                       OR v_raw(i).latitude IS NULL
                       OR v_raw(i).longitude IS NULL THEN
                        v_reason := 'Missing time or location';
                        RAISE e_bad_row;
                    END IF;

                    v_q.event_id   := v_raw(i).event_id;
                    v_q.event_time := TO_TIMESTAMP(
                        REPLACE(REPLACE(v_raw(i).time_txt, 'T', ' '), 'Z'),
                        'YYYY-MM-DD HH24:MI:SS.FF3');
                    v_q.latitude   := TO_NUMBER(v_raw(i).latitude);
                    v_q.longitude  := TO_NUMBER(v_raw(i).longitude);
                    v_q.depth_km   := TO_NUMBER(v_raw(i).depth);
                    v_q.magnitude  := TO_NUMBER(v_raw(i).mag);

                    IF v_q.latitude NOT BETWEEN -90 AND 90
                       OR v_q.longitude NOT BETWEEN -180 AND 180 THEN
                        v_reason := 'Location out of range';
                        RAISE e_bad_row;
                    END IF;

                    IF v_q.magnitude NOT BETWEEN -1 AND 10
                       OR v_q.depth_km NOT BETWEEN -100 AND 1000 THEN
                        v_reason := 'Magnitude or depth out of range';
                        RAISE e_bad_row;
                    END IF;

                    -- Missing values are flagged, never invented
                    IF v_q.depth_km IS NULL THEN
                        v_q.data_flag := 'MISSING_DEPTH ';
                    END IF;
                    IF v_q.magnitude IS NULL THEN
                        v_q.data_flag := v_q.data_flag || 'MISSING_MAGNITUDE';
                    END IF;

                    v_q.mag_type := LOWER(TRIM(v_raw(i).mag_type));
                    IF v_q.mag_type IS NOT NULL THEN
                        add_mag_type(v_q.mag_type);
                    END IF;

                    -- Region is the text after the last comma of the place
                    v_q.place     := v_raw(i).place;
                    v_q.region_id := get_region_id(NVL(TRIM(
                        SUBSTR(v_raw(i).place,
                               INSTR(v_raw(i).place, ',', -1) + 1)),
                        'Unknown'));
                    v_q.status    := v_raw(i).status;
                    v_q.import_id := v_import_id;

                    v_good(v_good.COUNT + 1) := v_q;
                EXCEPTION
                    WHEN OTHERS THEN
                        IF SQLCODE <> 1 THEN
                            v_reason := SUBSTR(SQLERRM, 1, 300);
                        END IF;
                        v_bad(v_bad.COUNT + 1).import_id := v_import_id;
                        v_bad(v_bad.COUNT).event_id := v_raw(i).event_id;
                        v_bad(v_bad.COUNT).reason   := v_reason;
                        v_bad(v_bad.COUNT).raw_data :=
                            v_raw(i).time_txt || ',' || v_raw(i).latitude || ',' ||
                            v_raw(i).longitude || ',' || v_raw(i).depth || ',' ||
                            v_raw(i).mag || ',' || v_raw(i).place || ',' ||
                            v_raw(i).event_type;
                END;
            END LOOP;

            -- Step 3: save the whole batch at once
            FORALL i IN 1 .. v_good.COUNT
                INSERT INTO earthquakes (event_id, event_time, latitude,
                    longitude, depth_km, magnitude, mag_type, region_id,
                    place, status, data_flag, import_id)
                VALUES (v_good(i).event_id, v_good(i).event_time,
                    v_good(i).latitude, v_good(i).longitude,
                    v_good(i).depth_km, v_good(i).magnitude,
                    v_good(i).mag_type, v_good(i).region_id,
                    v_good(i).place, v_good(i).status,
                    v_good(i).data_flag, v_good(i).import_id);

            FORALL i IN 1 .. v_bad.COUNT
                INSERT INTO rejected_rows (import_id, event_id, raw_data, reason)
                VALUES (v_bad(i).import_id, v_bad(i).event_id,
                    v_bad(i).raw_data, v_bad(i).reason);

            v_loaded   := v_loaded + v_good.COUNT;
            v_rejected := v_rejected + v_bad.COUNT;
        END LOOP;
        CLOSE c_raw;

        UPDATE data_imports
           SET rows_read = v_read,
               rows_loaded = v_loaded,
               rows_rejected = v_rejected
         WHERE import_id = v_import_id;

        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Rows read:     ' || v_read);
        DBMS_OUTPUT.PUT_LINE('Rows loaded:   ' || v_loaded);
        DBMS_OUTPUT.PUT_LINE('Rows rejected: ' || v_rejected);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END load_data;

END pkg_import;
/

-- Run the load
BEGIN
    pkg_import.load_data('ADMIN1');
END;
/

-- Load report
SELECT rows_read, rows_loaded, rows_rejected FROM data_imports;

SELECT reason, COUNT(*) AS total
  FROM rejected_rows
 GROUP BY reason
 ORDER BY total DESC;
