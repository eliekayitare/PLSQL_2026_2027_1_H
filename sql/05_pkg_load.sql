
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE stg_rta_bad PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE stg_rta_bad (
  raw_line VARCHAR2(4000)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY rta_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET WE8MSWIN1252
    NOBADFILE
    NOLOGFILE
    FIELDS TERMINATED BY '|'
    MISSING FIELD VALUES ARE NULL
    (raw_line CHAR(4000))
  )
  LOCATION ('rta.bad')
)
REJECT LIMIT UNLIMITED;

-- 1. Package specification
CREATE OR REPLACE PACKAGE pkg_load AS
  -- TRUE while the bulk load runs; triggers check it so historical rows
  -- don't create thousands of alerts or tickets.
  g_loading BOOLEAN := FALSE;

  -- Cleaning helpers (public so they can be used inside SQL statements)
  FUNCTION fn_clean (p_val VARCHAR2) RETURN VARCHAR2;
  FUNCTION fn_clean_area (p_val VARCHAR2) RETURN VARCHAR2;

  -- Main load. p_reload => 'Y' clears loaded data and loads again.
  PROCEDURE run_load (p_user_id NUMBER, p_reload VARCHAR2 DEFAULT 'N');

  -- Prints the report of a load run (latest run if no id given)
  PROCEDURE show_report (p_run_id NUMBER DEFAULT NULL);
END pkg_load;
/

-- 2. Package body
CREATE OR REPLACE PACKAGE BODY pkg_load AS

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

  -- Empty, 'na', 'nan', 'unknown' -> 'Unknown'; '?' (bad dash in the source) -> '-'
  FUNCTION fn_clean (p_val VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(200) := TRIM(REPLACE(p_val, '?', '-'));
  BEGIN
    IF v IS NULL OR LOWER(v) IN ('unknown', 'na', 'nan') THEN
      RETURN 'Unknown';
    END IF;
    RETURN v;
  END fn_clean;

  -- Area also fixes the data-entry error where two areas were merged into one value
  FUNCTION fn_clean_area (p_val VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(200) := fn_clean(p_val);
  BEGIN
    IF v = 'Rural village areasOffice areas' THEN
      RETURN 'Unknown';
    END IF;
    RETURN v;
  END fn_clean_area;

  -- Whole number check (PL/SQL-safe replacement for VALIDATE_CONVERSION)
  FUNCTION is_int (p_val VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN REGEXP_LIKE(TRIM(p_val), '^\d+$');
  END is_int;

  -- Only an active ADMIN may run the load (replaced by pkg_security in step 7)
  PROCEDURE check_admin (p_user_id NUMBER) IS
    l_active app_users.is_active%TYPE;
    l_role   roles.role_name%TYPE;
  BEGIN
    SELECT u.is_active, r.role_name INTO l_active, l_role
    FROM app_users u JOIN roles r ON r.role_id = u.role_id
    WHERE u.user_id = p_user_id;

    IF l_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the admin.');
    END IF;
    IF l_role <> 'ADMIN' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Role ' || l_role || ' cannot RUN_LOAD.');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' does not exist.');
  END check_admin;

  -- Removes previously loaded data (used only when p_reload = 'Y')
  PROCEDURE clear_loaded_data IS
  BEGIN
    DELETE FROM accident_alerts;
    DELETE FROM tickets;
    DELETE FROM accident_vehicles;
    DELETE FROM accidents;
    DELETE FROM vehicles;
    DELETE FROM drivers;
    DELETE FROM road_segments;
    DELETE FROM areas;
    DELETE FROM violations WHERE violation_code <> 'NO_LICENSE';
  END clear_loaded_data;

  PROCEDURE line (p_label VARCHAR2, p_value NUMBER) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label || ' ', 36, '.') || LPAD(TO_CHAR(p_value, 'FM999,999'), 8));
  END line;

  PROCEDURE show_report (p_run_id NUMBER DEFAULT NULL) IS
    l_run load_runs%ROWTYPE;
    l_user app_users.username%TYPE;
  BEGIN
    SELECT * INTO l_run FROM load_runs
    WHERE run_id = NVL(p_run_id, (SELECT MAX(run_id) FROM load_runs));
    SELECT username INTO l_user FROM app_users WHERE user_id = l_run.run_by;

    DBMS_OUTPUT.PUT_LINE('Load run ' || l_run.run_id || ' started '
      || TO_CHAR(l_run.started_at, 'DD-MON-YYYY HH24:MI:SS') || ' by ' || l_user);
    line('Rows read from source', l_run.rows_read);
    line('Rows loaded into ACCIDENTS', l_run.rows_loaded);
    line('Rows rejected', l_run.rows_rejected);
    IF l_run.rows_rejected > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Rejected by reason:');
      FOR r IN (SELECT reason, COUNT(*) n FROM load_rejects
                WHERE run_id = l_run.run_id GROUP BY reason ORDER BY 2 DESC) LOOP
        line('  ' || r.reason, r.n);
      END LOOP;
    END IF;
  END show_report;

  PROCEDURE run_load (p_user_id NUMBER, p_reload VARCHAR2 DEFAULT 'N') IS

    -- Raw rows in file order; dup_rank > 1 marks an exact duplicate of an earlier row
    CURSOR c_raw IS
      SELECT r.*,
             ROW_NUMBER() OVER (
               PARTITION BY time_raw, day_of_week, age_band_driver, sex_driver, education,
                            veh_driver_rel, driving_exp, vehicle_type, vehicle_owner, service_year,
                            vehicle_defect, area, lanes, road_alignment, junction_type, surface_type,
                            surface_cond, light_cond, weather, collision_type, num_vehicles,
                            num_casualties, vehicle_movement, casualty_class, casualty_sex,
                            casualty_age_band, casualty_severity, casualty_work, casualty_fitness,
                            pedestrian_move, cause, severity
               ORDER BY line_no) AS dup_rank
      FROM stg_rta_raw r
      ORDER BY line_no;

    TYPE t_raw_tab IS TABLE OF c_raw%ROWTYPE;
    l_raw t_raw_tab;

    -- A cleaned, valid row ready to insert
    TYPE t_clean IS RECORD (
      line_no      NUMBER,
      segment_id   NUMBER,
      acc_time     VARCHAR2(5),
      day_of_week  VARCHAR2(10),
      light        VARCHAR2(40),
      weather      VARCHAR2(40),
      surface_cond VARCHAR2(40),
      collision    VARCHAR2(60),
      cause        VARCHAR2(60),
      severity     VARCHAR2(10),
      casualties   NUMBER,
      vehicles     NUMBER,
      age_band     VARCHAR2(20),
      sex          VARCHAR2(10),
      education    VARCHAR2(40),
      experience   VARCHAR2(30),
      relation     VARCHAR2(30),
      license      VARCHAR2(12),
      vtype        VARCHAR2(40),
      owner        VARCHAR2(30),
      service_year VARCHAR2(20),
      defect       VARCHAR2(30),
      movement     VARCHAR2(40)
    );
    TYPE t_clean_tab IS TABLE OF t_clean INDEX BY PLS_INTEGER;
    l_ok t_clean_tab;

    -- A rejected row
    TYPE t_rej IS RECORD (
      line_no        NUMBER,
      reason         VARCHAR2(30),
      detail         VARCHAR2(200),
      raw_time       VARCHAR2(100),
      raw_day        VARCHAR2(100),
      raw_area       VARCHAR2(100),
      raw_vehicle    VARCHAR2(100),
      raw_casualties VARCHAR2(100),
      raw_severity   VARCHAR2(100)
    );
    TYPE t_rej_tab IS TABLE OF t_rej INDEX BY PLS_INTEGER;
    l_rej t_rej_tab;

    -- Road segment lookup: 'area|junction|lanes|alignment|surface' -> segment_id
    TYPE t_seg_map IS TABLE OF NUMBER INDEX BY VARCHAR2(400);
    l_seg t_seg_map;

    l_run_id    NUMBER;
    l_existing  NUMBER;
    l_start     PLS_INTEGER;
    l_read      NUMBER := 0;
    l_parse     NUMBER := 0;
    l_loaded    NUMBER;
    l_rejected  NUMBER;
    l_reason    VARCHAR2(30);
    l_detail    VARCHAR2(200);
    l_sev       VARCHAR2(10);
    l_time      VARCHAR2(100);
    l_h         NUMBER;
    l_m         NUMBER;
    l_cas       NUMBER;
    l_veh       NUMBER;
    l_area      VARCHAR2(100);
    l_key       VARCHAR2(400);
    n           PLS_INTEGER;
    idx         PLS_INTEGER;

    -- Counters for the "values fixed / flagged" part of the report
    l_fix_area     NUMBER := 0;
    l_fix_merged   NUMBER := 0;
    l_fix_vehicle  NUMBER := 0;
    l_fix_exp      NUMBER := 0;
    l_fix_qmark    NUMBER := 0;
    l_flag_nolic   NUMBER := 0;
    l_flag_under   NUMBER := 0;

    PROCEDURE add_reject (p_row c_raw%ROWTYPE, p_reason VARCHAR2, p_detail VARCHAR2) IS
      k PLS_INTEGER := l_rej.COUNT + 1;
    BEGIN
      l_rej(k).line_no        := p_row.line_no;
      l_rej(k).reason         := p_reason;
      l_rej(k).detail         := SUBSTR(p_detail, 1, 200);
      l_rej(k).raw_time       := p_row.time_raw;
      l_rej(k).raw_day        := p_row.day_of_week;
      l_rej(k).raw_area       := p_row.area;
      l_rej(k).raw_vehicle    := p_row.vehicle_type;
      l_rej(k).raw_casualties := p_row.num_casualties;
      l_rej(k).raw_severity   := p_row.severity;
    END add_reject;

  BEGIN
    check_admin(p_user_id);

    SELECT COUNT(*) INTO l_existing FROM accidents WHERE source_row IS NOT NULL;
    IF l_existing > 0 AND NVL(UPPER(p_reload), 'N') <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20020, 'Data is already loaded (' || l_existing
        || ' accidents). Run with p_reload => ''Y'' to clear and reload.');
    END IF;

    g_loading := TRUE;
    l_start   := DBMS_UTILITY.GET_TIME;

    IF l_existing > 0 THEN
      clear_loaded_data;
    END IF;

    INSERT INTO load_runs (run_by) VALUES (p_user_id) RETURNING run_id INTO l_run_id;

    -- 1. Lookup tables, built from the cleaned values
    INSERT INTO areas (area_name)
    SELECT DISTINCT pkg_load.fn_clean_area(area) FROM stg_rta_raw;

    INSERT INTO road_segments (area_id, junction_type, lanes, alignment, surface_type)
    SELECT DISTINCT a.area_id,
           pkg_load.fn_clean(r.junction_type), pkg_load.fn_clean(r.lanes),
           pkg_load.fn_clean(r.road_alignment), pkg_load.fn_clean(r.surface_type)
    FROM stg_rta_raw r
    JOIN areas a ON a.area_name = pkg_load.fn_clean_area(r.area);

    -- Violations come from causes that are offences (not outcomes like Overturning)
    INSERT INTO violations (violation_code, description, default_fine, is_critical)
    SELECT SUBSTR(UPPER(REGEXP_REPLACE(c, '[^A-Za-z]+', '_')), 1, 30), c,
           CASE WHEN c IN ('Driving under the influence of drugs', 'Drunk driving', 'Overspeed',
                           'Driving at high speed', 'No priority to pedestrian', 'Overloading')
                THEN 50000 ELSE 25000 END,
           CASE WHEN c IN ('Driving under the influence of drugs', 'Drunk driving', 'Overspeed',
                           'Driving at high speed', 'No priority to pedestrian', 'Overloading')
                THEN 'Y' ELSE 'N' END
    FROM (SELECT DISTINCT pkg_load.fn_clean(cause) c FROM stg_rta_raw)
    WHERE c NOT IN ('Unknown', 'Other', 'Overturning', 'Turnover');

    FOR s IN (SELECT rs.segment_id, a.area_name, rs.junction_type, rs.lanes, rs.alignment, rs.surface_type
              FROM road_segments rs JOIN areas a ON a.area_id = rs.area_id) LOOP
      l_seg(s.area_name || '|' || s.junction_type || '|' || s.lanes || '|'
            || s.alignment || '|' || s.surface_type) := s.segment_id;
    END LOOP;

    -- 2. Rows the external table could not parse (from rta.bad)
    BEGIN
      FOR b IN (SELECT raw_line FROM stg_rta_bad) LOOP
        l_parse := l_parse + 1;
        INSERT INTO load_rejects (run_id, line_no, reason, detail, raw_time)
        VALUES (l_run_id, 0, 'PARSE_ERROR', SUBSTR(b.raw_line, 1, 200), SUBSTR(b.raw_line, 1, 100));
      END LOOP;
    EXCEPTION
      WHEN OTHERS THEN NULL;   -- no rta.bad file means no parse errors
    END;

    -- 3. Main loop: 1000 rows at a time
    OPEN c_raw;
    LOOP
      FETCH c_raw BULK COLLECT INTO l_raw LIMIT 1000;
      EXIT WHEN l_raw.COUNT = 0;

      l_ok.DELETE;
      l_rej.DELETE;

      FOR i IN 1 .. l_raw.COUNT LOOP
        l_read   := l_read + 1;
        l_reason := NULL;
        l_detail := NULL;
        l_time   := TRIM(l_raw(i).time_raw);
        l_sev    := CASE UPPER(TRIM(l_raw(i).severity))
                      WHEN 'SLIGHT INJURY'  THEN 'SLIGHT'
                      WHEN 'SERIOUS INJURY' THEN 'SERIOUS'
                      WHEN 'FATAL INJURY'   THEN 'FATAL'
                    END;

        -- Validation, in order. The first failed check is the reason.
        IF l_raw(i).dup_rank > 1 THEN
          l_reason := 'DUPLICATE_ROW';
          l_detail := 'Same values as an earlier row';
        ELSIF l_sev IS NULL THEN
          l_reason := 'MISSING_SEVERITY';
          l_detail := 'Severity is empty or not Slight/Serious/Fatal';
        ELSIF l_time IS NULL OR NOT REGEXP_LIKE(l_time, '^\d{1,2}:\d{2}(:\d{2})?$') THEN
          l_reason := 'BAD_TIME_FORMAT';
          l_detail := 'Time is not H:MM or H:MM:SS';
        ELSIF TRIM(l_raw(i).day_of_week) NOT IN
              ('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')
              OR l_raw(i).day_of_week IS NULL THEN
          l_reason := 'BAD_DAY';
          l_detail := 'Day of week not recognised';
        ELSIF NOT is_int(l_raw(i).num_casualties) OR NOT is_int(l_raw(i).num_vehicles) THEN
          l_reason := 'BAD_NUMBER';
          l_detail := 'Casualties or vehicles is not a whole number';
        ELSE
          l_h   := TO_NUMBER(REGEXP_SUBSTR(l_time, '\d+', 1, 1));
          l_m   := TO_NUMBER(REGEXP_SUBSTR(l_time, '\d+', 1, 2));
          l_cas := TO_NUMBER(TRIM(l_raw(i).num_casualties));
          l_veh := TO_NUMBER(TRIM(l_raw(i).num_vehicles));

          IF l_h > 23 OR l_m > 59 THEN
            l_reason := 'BAD_TIME_FORMAT';
            l_detail := 'Hour or minute out of range';
          ELSIF l_cas > 20 THEN
            l_reason := 'OUTLIER_CASUALTIES';
            l_detail := 'More than 20 casualties';
          ELSIF l_sev IN ('SERIOUS', 'FATAL') AND l_cas < 1 THEN
            l_reason := 'INCONSISTENT_SEVERITY';
            l_detail := l_sev || ' accident with 0 casualties (rule R3)';
          ELSIF l_veh < 1 THEN
            l_reason := 'BAD_NUMBER';
            l_detail := 'Vehicles involved must be at least 1';
          END IF;
        END IF;

        IF l_reason IS NULL THEN
          -- Find the road segment for this row
          l_area := fn_clean_area(l_raw(i).area);
          l_key  := l_area || '|' || fn_clean(l_raw(i).junction_type) || '|' || fn_clean(l_raw(i).lanes)
                    || '|' || fn_clean(l_raw(i).road_alignment) || '|' || fn_clean(l_raw(i).surface_type);
          IF NOT l_seg.EXISTS(l_key) THEN
            l_reason := 'NO_SEGMENT';
            l_detail := 'Road segment not found';
          END IF;
        END IF;

        IF l_reason IS NOT NULL THEN
          add_reject(l_raw(i), l_reason, l_detail);
        ELSE
          -- Count what cleaning changed (for the report)
          IF l_raw(i).area IS NULL OR LOWER(TRIM(l_raw(i).area)) = 'unknown' THEN l_fix_area := l_fix_area + 1; END IF;
          IF TRIM(l_raw(i).area) = 'Rural village areasOffice areas' THEN l_fix_merged := l_fix_merged + 1; END IF;
          IF l_raw(i).vehicle_type IS NULL THEN l_fix_vehicle := l_fix_vehicle + 1; END IF;
          IF l_raw(i).driving_exp IS NULL OR LOWER(TRIM(l_raw(i).driving_exp)) = 'unknown' THEN l_fix_exp := l_fix_exp + 1; END IF;
          IF INSTR(l_raw(i).vehicle_type, '?') > 0 THEN l_fix_qmark := l_fix_qmark + 1; END IF;

          n := l_ok.COUNT + 1;
          l_ok(n).line_no      := l_raw(i).line_no;
          l_ok(n).segment_id   := l_seg(l_key);
          l_ok(n).acc_time     := LPAD(l_h, 2, '0') || ':' || LPAD(l_m, 2, '0');
          l_ok(n).day_of_week  := TRIM(l_raw(i).day_of_week);
          l_ok(n).light        := fn_clean(l_raw(i).light_cond);
          l_ok(n).weather      := fn_clean(l_raw(i).weather);
          l_ok(n).surface_cond := fn_clean(l_raw(i).surface_cond);
          l_ok(n).collision    := fn_clean(l_raw(i).collision_type);
          l_ok(n).cause        := fn_clean(l_raw(i).cause);
          l_ok(n).severity     := l_sev;
          l_ok(n).casualties   := l_cas;
          l_ok(n).vehicles     := l_veh;
          l_ok(n).age_band     := fn_clean(l_raw(i).age_band_driver);
          l_ok(n).sex          := fn_clean(l_raw(i).sex_driver);
          l_ok(n).education    := fn_clean(l_raw(i).education);
          l_ok(n).experience   := fn_clean(l_raw(i).driving_exp);
          l_ok(n).relation     := fn_clean(l_raw(i).veh_driver_rel);
          l_ok(n).vtype        := fn_clean(l_raw(i).vehicle_type);
          l_ok(n).owner        := fn_clean(l_raw(i).vehicle_owner);
          l_ok(n).service_year := fn_clean(l_raw(i).service_year);
          l_ok(n).defect       := fn_clean(l_raw(i).vehicle_defect);
          l_ok(n).movement     := fn_clean(l_raw(i).vehicle_movement);

          -- Licence status: No Licence first, then Under 18 (rule R4 uses this)
          IF l_ok(n).experience = 'No Licence' THEN
            l_ok(n).license := 'NO_LICENSE';
            l_flag_nolic := l_flag_nolic + 1;
          ELSIF l_ok(n).age_band = 'Under 18' THEN
            l_ok(n).license := 'UNDERAGE';
            l_flag_under := l_flag_under + 1;
          ELSE
            l_ok(n).license := 'VALID';
          END IF;
        END IF;
      END LOOP;

      IF l_ok.COUNT > 0 THEN
        -- Accidents first; any row the database refuses becomes a DB_ERROR reject
        BEGIN
          FORALL i IN 1 .. l_ok.COUNT SAVE EXCEPTIONS
            INSERT INTO accidents (segment_id, reported_by, accident_time, day_of_week, light_cond,
                                   weather, surface_cond, collision_type, cause, severity,
                                   casualties, vehicles_involved, status, source_row)
            VALUES (l_ok(i).segment_id, p_user_id, l_ok(i).acc_time, l_ok(i).day_of_week, l_ok(i).light,
                    l_ok(i).weather, l_ok(i).surface_cond, l_ok(i).collision, l_ok(i).cause, l_ok(i).severity,
                    l_ok(i).casualties, l_ok(i).vehicles, 'CLOSED', l_ok(i).line_no);
        EXCEPTION
          WHEN e_bulk_errors THEN
            FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
              idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
              n   := l_rej.COUNT + 1;
              l_rej(n).line_no := l_ok(idx).line_no;
              l_rej(n).reason  := 'DB_ERROR';
              l_rej(n).detail  := SUBSTR(SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), 1, 200);
            END LOOP;
        END;

        -- Drivers, only for accidents that were saved
        FORALL i IN 1 .. l_ok.COUNT
          INSERT INTO drivers (age_band, sex, education, experience, relation, license_status, source_row)
          SELECT l_ok(i).age_band, l_ok(i).sex, l_ok(i).education, l_ok(i).experience,
                 l_ok(i).relation, l_ok(i).license, l_ok(i).line_no
          FROM dual
          WHERE EXISTS (SELECT 1 FROM accidents a WHERE a.source_row = l_ok(i).line_no);

        -- Vehicles, linked to their driver
        FORALL i IN 1 .. l_ok.COUNT
          INSERT INTO vehicles (driver_id, vehicle_type, owner_type, service_year, defect, source_row)
          SELECT d.driver_id, l_ok(i).vtype, l_ok(i).owner, l_ok(i).service_year, l_ok(i).defect, l_ok(i).line_no
          FROM drivers d
          WHERE d.source_row = l_ok(i).line_no;

        -- Link each accident to its vehicle
        FORALL i IN 1 .. l_ok.COUNT
          INSERT INTO accident_vehicles (accident_id, vehicle_id, vehicle_movement)
          SELECT a.accident_id, v.vehicle_id, l_ok(i).movement
          FROM accidents a
          JOIN vehicles v ON v.source_row = a.source_row
          WHERE a.source_row = l_ok(i).line_no;
      END IF;

      IF l_rej.COUNT > 0 THEN
        FORALL i IN 1 .. l_rej.COUNT
          INSERT INTO load_rejects (run_id, line_no, reason, detail, raw_time, raw_day,
                                    raw_area, raw_vehicle, raw_casualties, raw_severity)
          VALUES (l_run_id, l_rej(i).line_no, l_rej(i).reason, l_rej(i).detail, l_rej(i).raw_time,
                  l_rej(i).raw_day, l_rej(i).raw_area, l_rej(i).raw_vehicle,
                  l_rej(i).raw_casualties, l_rej(i).raw_severity);
      END IF;
    END LOOP;
    CLOSE c_raw;

    -- 4. Totals per road segment, blackspot = 50+ accidents (moves to pkg_rules in step 7)
    UPDATE road_segments s
    SET accident_count = (SELECT COUNT(*) FROM accidents a WHERE a.segment_id = s.segment_id);
    UPDATE road_segments
    SET is_blackspot = CASE WHEN accident_count >= 50 THEN 'Y' ELSE 'N' END;

    -- 5. Close the run
    SELECT COUNT(*) INTO l_loaded   FROM accidents    WHERE source_row IS NOT NULL;
    SELECT COUNT(*) INTO l_rejected FROM load_rejects WHERE run_id = l_run_id;

    UPDATE load_runs
    SET finished_at   = SYSDATE,
        rows_read     = l_read + l_parse,
        rows_loaded   = l_loaded,
        rows_rejected = l_rejected,
        status        = 'DONE'
    WHERE run_id = l_run_id;

    COMMIT;
    g_loading := FALSE;

    -- 6. Report
    show_report(l_run_id);
    DBMS_OUTPUT.PUT_LINE('Values fixed or flagged (rows kept):');
    line('  Area empty/unknown -> Unknown', l_fix_area);
    line('  Area merged value -> Unknown', l_fix_merged);
    line('  Vehicle type empty -> Unknown', l_fix_vehicle);
    line('  Experience empty -> Unknown', l_fix_exp);
    line('  "?" replaced by "-" in vehicle', l_fix_qmark);
    line('  Driver flagged NO_LICENSE', l_flag_nolic);
    line('  Driver flagged UNDERAGE', l_flag_under);
    DBMS_OUTPUT.PUT_LINE('Load finished in '
      || ROUND((DBMS_UTILITY.GET_TIME - l_start) / 100, 1)
      || ' s (BULK COLLECT LIMIT 1000, FORALL)');

  EXCEPTION
    WHEN OTHERS THEN
      g_loading := FALSE;
      IF c_raw%ISOPEN THEN CLOSE c_raw; END IF;
      ROLLBACK;
      RAISE;
  END run_load;

END pkg_load;
/

SHOW ERRORS PACKAGE BODY pkg_load