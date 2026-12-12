CREATE OR REPLACE PACKAGE pkg_rules AS

    -- Limits ----------------------------------------------------------
    c_jam_threshold       CONSTANT NUMBER := 6000;  -- vehicles/hour that count as a jam (R1)
    c_heavy_threshold     CONSTANT NUMBER := 4500;  -- vehicles/hour that count as heavy
    c_moderate_threshold  CONSTANT NUMBER := 2500;  -- vehicles/hour that count as moderate
    c_escalate_hours      CONSTANT NUMBER := 2;     -- hours before an alert escalates (R5)
    c_max_volume          CONSTANT NUMBER := 8000;  -- highest believable hourly volume (R7)
    c_max_forecast_days   CONSTANT NUMBER := 14;    -- longest forecast the system makes

    -- Custom exceptions -----------------------------------------------
    -- Access (R6)
    e_unknown_user      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,      -20010);
    e_account_inactive  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_account_inactive,  -20011);
    e_access_denied     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_access_denied,     -20012);
    e_unknown_action    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_action,    -20013);

    -- Permits (R1, R2, R3)
    e_self_decision     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_self_decision,     -20020);
    e_jam_hour          EXCEPTION;  PRAGMA EXCEPTION_INIT(e_jam_hour,          -20021);
    e_permit_overlap    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_permit_overlap,    -20022);
    e_bad_permit        EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_permit,        -20023);
    e_permit_state      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_permit_state,      -20024);
    e_reason_required   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_reason_required,   -20025);

    -- Incidents and alerts (R4, R5)
    e_open_incident     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_open_incident,     -20030);
    e_incident_state    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_incident_state,    -20031);
    e_bad_incident      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_incident,      -20032);
    e_alert_state       EXCEPTION;  PRAGMA EXCEPTION_INIT(e_alert_state,       -20033);

    -- Data, forecasts and users (R7)
    e_load_error        EXCEPTION;  PRAGMA EXCEPTION_INIT(e_load_error,        -20040);
    e_self_deactivate   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_self_deactivate,   -20041);
    e_bad_user          EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_user,          -20042);
    e_bad_forecast      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_forecast,      -20043);

END pkg_rules;
/

-- pkg_security
CREATE OR REPLACE PACKAGE pkg_security AS

    PROCEDURE check_access (
        p_user_id  IN app_users.user_id%TYPE,
        p_action   IN role_permissions.action_code%TYPE
    );

    FUNCTION has_permission (
        p_user_id  IN app_users.user_id%TYPE,
        p_action   IN role_permissions.action_code%TYPE
    ) RETURN VARCHAR2;

    FUNCTION  current_user_id RETURN app_users.user_id%TYPE;
    PROCEDURE clear_user;

END pkg_security;
/

-- body
CREATE OR REPLACE PACKAGE BODY pkg_security AS

    g_user_id  app_users.user_id%TYPE;

    PROCEDURE get_active_user (
        p_user_id    IN  app_users.user_id%TYPE,
        p_username   OUT app_users.username%TYPE,
        p_role_id    OUT roles.role_id%TYPE,
        p_role_name  OUT roles.role_name%TYPE
    ) IS
        l_status  app_users.status%TYPE;
    BEGIN
        IF p_user_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20010,
                'No user was given. Every action needs a user ID (rule R6).');
        END IF;

        SELECT u.username, u.status, r.role_id, r.role_name
        INTO   p_username, l_status, p_role_id, p_role_name
        FROM   app_users u
               JOIN roles r ON r.role_id = u.role_id
        WHERE  u.user_id = p_user_id;

        IF l_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20011,
                'Account ' || p_username || ' is inactive. Contact the admin (rule R6).');
        END IF;
    EXCEPTION

        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010,
                'User ' || p_user_id || ' does not exist (rule R6).');
    END get_active_user;

    PROCEDURE check_access (
        p_user_id  IN app_users.user_id%TYPE,
        p_action   IN role_permissions.action_code%TYPE
    ) IS
        l_username   app_users.username%TYPE;
        l_role_id    roles.role_id%TYPE;
        l_role_name  roles.role_name%TYPE;
        l_action     role_permissions.action_code%TYPE := UPPER(TRIM(p_action));
        l_count      NUMBER;
    BEGIN

        g_user_id := NULL;

        get_active_user(p_user_id, l_username, l_role_id, l_role_name);

        SELECT COUNT(*) INTO l_count
        FROM   role_permissions
        WHERE  action_code = l_action;

        IF l_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20013,
                'Unknown action ' || l_action || '. It is not in role_permissions.');
        END IF;

        SELECT COUNT(*) INTO l_count
        FROM   role_permissions
        WHERE  role_id = l_role_id
        AND    action_code = l_action;

        IF l_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20012,
                'Access denied: ' || l_username || ' (' || l_role_name ||
                ') cannot do ' || l_action || ' (rule R6).');
        END IF;

        g_user_id := p_user_id;
    END check_access;

    FUNCTION has_permission (
        p_user_id  IN app_users.user_id%TYPE,
        p_action   IN role_permissions.action_code%TYPE
    ) RETURN VARCHAR2 IS
        l_saved_user  app_users.user_id%TYPE := g_user_id;
    BEGIN
        check_access(p_user_id, p_action);
        g_user_id := l_saved_user;
        RETURN 'Y';
    EXCEPTION
        WHEN pkg_rules.e_unknown_user
          OR pkg_rules.e_account_inactive
          OR pkg_rules.e_access_denied
          OR pkg_rules.e_unknown_action THEN
            g_user_id := l_saved_user;
            RETURN 'N';
    END has_permission;

    FUNCTION current_user_id RETURN app_users.user_id%TYPE IS
    BEGIN
        RETURN g_user_id;
    END current_user_id;

    PROCEDURE clear_user IS
    BEGIN
        g_user_id := NULL;
    END clear_user;

END pkg_security;
/
CREATE OR REPLACE PACKAGE pkg_audit AS

    PROCEDURE log_change (
        p_action     IN audit_log.action%TYPE,
        p_table      IN audit_log.table_name%TYPE,
        p_record_id  IN audit_log.record_id%TYPE,
        p_old_value  IN audit_log.old_value%TYPE,
        p_new_value  IN audit_log.new_value%TYPE
    );

END pkg_audit;
/

CREATE OR REPLACE PACKAGE pkg_load AS

    PROCEDURE run_load (
        p_user_id  IN app_users.user_id%TYPE,
        p_replace  IN VARCHAR2 DEFAULT 'Y'
    );

    PROCEDURE print_report (
        p_user_id      IN app_users.user_id%TYPE,
        p_load_run_id  IN load_runs.load_run_id%TYPE DEFAULT NULL
    );

END pkg_load;
/

CREATE OR REPLACE PACKAGE pkg_officer AS

    PROCEDURE request_permit (
        p_user_id      IN  app_users.user_id%TYPE,
        p_location_id  IN  locations.location_id%TYPE,
        p_start        IN  DATE,
        p_end          IN  DATE,
        p_reason       IN  VARCHAR2,
        p_permit_id    OUT roadwork_permits.permit_id%TYPE
    );

    PROCEDURE log_incident (
        p_user_id      IN  app_users.user_id%TYPE,
        p_location_id  IN  locations.location_id%TYPE,
        p_type         IN  VARCHAR2,
        p_description  IN  VARCHAR2,
        p_incident_id  OUT incidents.incident_id%TYPE
    );

    PROCEDURE close_incident (
        p_user_id      IN app_users.user_id%TYPE,
        p_incident_id  IN incidents.incident_id%TYPE
    );

    PROCEDURE acknowledge_alert (
        p_user_id   IN app_users.user_id%TYPE,
        p_alert_id  IN jam_alerts.alert_id%TYPE
    );

END pkg_officer;
/

CREATE OR REPLACE PACKAGE pkg_planner AS

    PROCEDURE approve_permit (
        p_user_id    IN app_users.user_id%TYPE,
        p_permit_id  IN roadwork_permits.permit_id%TYPE,
        p_note       IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE reject_permit (
        p_user_id    IN app_users.user_id%TYPE,
        p_permit_id  IN roadwork_permits.permit_id%TYPE,
        p_note       IN VARCHAR2
    );

END pkg_planner;
/

CREATE OR REPLACE PACKAGE pkg_admin AS

    PROCEDURE create_user (
        p_admin_id   IN  app_users.user_id%TYPE,
        p_username   IN  VARCHAR2,
        p_full_name  IN  VARCHAR2,
        p_role_name  IN  VARCHAR2,
        p_email      IN  VARCHAR2,
        p_user_id    OUT app_users.user_id%TYPE
    );

    PROCEDURE deactivate_user (
        p_admin_id  IN app_users.user_id%TYPE,
        p_user_id   IN app_users.user_id%TYPE
    );

    PROCEDURE activate_user (
        p_admin_id  IN app_users.user_id%TYPE,
        p_user_id   IN app_users.user_id%TYPE
    );

END pkg_admin;
/

CREATE OR REPLACE PACKAGE pkg_alerts AS

    PROCEDURE escalate_overdue (
        p_user_id  IN app_users.user_id%TYPE,
        p_as_of    IN DATE DEFAULT SYSDATE
    );

END pkg_alerts;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

    PROCEDURE log_change (
        p_action     IN audit_log.action%TYPE,
        p_table      IN audit_log.table_name%TYPE,
        p_record_id  IN audit_log.record_id%TYPE,
        p_old_value  IN audit_log.old_value%TYPE,
        p_new_value  IN audit_log.new_value%TYPE
    ) IS
    BEGIN
        INSERT INTO audit_log (app_user_id, action, table_name, record_id, old_value, new_value)
        VALUES (pkg_security.current_user_id, p_action, p_table, p_record_id,
                SUBSTR(p_old_value, 1, 4000), SUBSTR(p_new_value, 1, 4000));
    END log_change;

END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

    -- Collection types. Oracle 11g cannot use fields of a collection of
    -- records inside FORALL, so each column has its own collection.
    TYPE t_stage_tab IS TABLE OF stg_traffic_raw%ROWTYPE;
    TYPE t_num_tab   IS TABLE OF NUMBER         INDEX BY PLS_INTEGER;
    TYPE t_date_tab  IS TABLE OF DATE           INDEX BY PLS_INTEGER;
    TYPE t_text_tab  IS TABLE OF VARCHAR2(400)  INDEX BY PLS_INTEGER;
    TYPE t_seen_tab  IS TABLE OF NUMBER         INDEX BY VARCHAR2(1000);

    c_batch_size  CONSTANT PLS_INTEGER := 1000;


    PROCEDURE run_load (
        p_user_id  IN app_users.user_id%TYPE,
        p_replace  IN VARCHAR2 DEFAULT 'Y'
    ) IS
        CURSOR c_stage (cp_run NUMBER) IS
            SELECT *
            FROM   stg_traffic_raw
            WHERE  load_run_id = cp_run
            ORDER  BY stg_id;

        l_rows        t_stage_tab;
        l_road_id     roads.road_id%TYPE;
        l_run_id      load_runs.load_run_id%TYPE;
        l_count       NUMBER;
        l_read        NUMBER := 0;
        l_accepted    NUMBER := 0;
        l_rejected    NUMBER := 0;

        -- Values of one row after conversion
        l_ts          DATE;
        l_volume      NUMBER;
        l_temp_k      NUMBER;
        l_temp_c      NUMBER;
        l_rain        NUMBER;
        l_snow        NUMBER;
        l_clouds      NUMBER;
        l_reason      VARCHAR2(30);
        l_detail      VARCHAR2(400);
        l_row_key     VARCHAR2(1000);
        l_hour_key    VARCHAR2(20);
        l_hour_id     NUMBER;

        -- Memory across batches: what has been seen already
        l_seen_rows   t_seen_tab;   -- exact rows               -> 1
        l_seen_hours  t_seen_tab;   -- hour 'YYYYMMDDHH24'       -> hour_id
        l_hour_vols   t_seen_tab;   -- hour                      -> volume
        l_seen_conds  t_seen_tab;   -- hour|weather description  -> 1
        l_seen_hols   t_seen_tab;   -- date 'YYYYMMDD'           -> 1

        -- Good traffic rows of the current batch
        ok_hour_id t_num_tab; ok_ts   t_date_tab; ok_volume t_num_tab;
        ok_temp    t_num_tab; ok_rain t_num_tab;  ok_snow   t_num_tab;
        ok_clouds  t_num_tab;
        -- Weather conditions of the current batch
        w_hour_id  t_num_tab;  w_main  t_text_tab; w_desc   t_text_tab;
        -- Rejected rows of the current batch
        r_stg_id   t_num_tab;  r_reason t_text_tab; r_detail t_text_tab;
        r_date     t_text_tab; r_temp   t_text_tab; r_rain   t_text_tab;
        r_volume   t_text_tab;
        -- Holidays found (all batches)
        h_date     t_date_tab; h_name  t_text_tab;

    BEGIN
        pkg_security.check_access(p_user_id, 'LOAD_DATA');

        l_road_id := fn_road_id('I-94', 'WB');
        IF l_road_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20040,
                'Load stopped: road I-94 WB is missing. Run 06_reference_data.sql first.');
        END IF;

        -- Already loaded? Only reload when asked to.
        SELECT COUNT(*) INTO l_count FROM traffic_hours WHERE road_id = l_road_id;
        IF l_count > 0 THEN
            IF UPPER(p_replace) = 'Y' THEN
                DELETE FROM weather_conditions
                WHERE  hour_id IN (SELECT hour_id FROM traffic_hours WHERE road_id = l_road_id);
                DELETE FROM traffic_hours WHERE road_id = l_road_id;
                DELETE FROM holidays;
            ELSE
                RAISE_APPLICATION_ERROR(-20040,
                    'Load stopped: ' || l_count || ' hours are already loaded. ' ||
                    'Run again with p_replace => ''Y'' to reload.');
            END IF;
        END IF;

        -- A new load run
        INSERT INTO load_runs (started_by) VALUES (p_user_id)
        RETURNING load_run_id INTO l_run_id;

        -- Copy the external table into staging. Dynamic SQL, so this
        -- package compiles even before ext_traffic exists (08_load.sql).
        DELETE FROM stg_traffic_raw;
        EXECUTE IMMEDIATE
            'INSERT INTO stg_traffic_raw (load_run_id, holiday, temp, rain_1h, snow_1h, ' ||
            '       clouds_all, weather_main, weather_description, date_time, traffic_volume) ' ||
            'SELECT :run, holiday, temp, rain_1h, snow_1h, clouds_all, weather_main, ' ||
            '       weather_description, date_time, RTRIM(traffic_volume, CHR(13) || '' '') ' ||
            'FROM   ext_traffic'
            USING l_run_id;
        l_read := SQL%ROWCOUNT;

        -- Clean the staging rows in batches of 1,000
        OPEN c_stage(l_run_id);
        LOOP
            FETCH c_stage BULK COLLECT INTO l_rows LIMIT c_batch_size;
            EXIT WHEN l_rows.COUNT = 0;

            FOR i IN 1 .. l_rows.COUNT LOOP
                l_reason := NULL;
                l_detail := NULL;

                l_ts     := fn_to_date(l_rows(i).date_time);
                l_volume := fn_to_number(l_rows(i).traffic_volume);
                l_temp_k := fn_to_number(l_rows(i).temp);
                l_rain   := fn_to_number(l_rows(i).rain_1h);
                l_snow   := fn_to_number(l_rows(i).snow_1h);
                l_clouds := fn_to_number(l_rows(i).clouds_all);
                l_temp_c := fn_kelvin_to_celsius(l_temp_k);

                l_row_key := l_rows(i).holiday || '|' || l_rows(i).temp || '|' ||
                             l_rows(i).rain_1h || '|' || l_rows(i).snow_1h || '|' ||
                             l_rows(i).clouds_all || '|' || l_rows(i).weather_main || '|' ||
                             l_rows(i).weather_description || '|' || l_rows(i).date_time || '|' ||
                             l_rows(i).traffic_volume;

                -- 1. Missing values
                IF l_rows(i).date_time IS NULL OR l_rows(i).traffic_volume IS NULL
                   OR l_rows(i).temp IS NULL OR l_rows(i).rain_1h IS NULL
                   OR l_rows(i).snow_1h IS NULL OR l_rows(i).clouds_all IS NULL
                   OR l_rows(i).weather_main IS NULL OR l_rows(i).weather_description IS NULL THEN
                    l_reason := 'MISSING_VALUE';
                    l_detail := 'A required column is empty.';

                -- 2. Wrong formats
                ELSIF l_ts IS NULL OR l_ts <> TRUNC(l_ts, 'HH') THEN
                    l_reason := 'BAD_FORMAT';
                    l_detail := 'date_time is not a whole hour in YYYY-MM-DD HH24:MI:SS.';
                ELSIF l_volume IS NULL OR l_temp_k IS NULL OR l_rain IS NULL
                      OR l_snow IS NULL OR l_clouds IS NULL THEN
                    l_reason := 'BAD_FORMAT';
                    l_detail := 'A number column holds text that is not a number.';
                ELSIF l_clouds NOT BETWEEN 0 AND 100 OR l_snow < 0 THEN
                    l_reason := 'BAD_FORMAT';
                    l_detail := 'Cloud cover must be 0-100 % and snow cannot be negative.';

                -- 3. Exact copy of an earlier row
                ELSIF l_seen_rows.EXISTS(l_row_key) THEN
                    l_reason := 'DUPLICATE_ROW';
                    l_detail := 'Exact copy of an earlier row.';

                -- 4. Impossible temperature (0 Kelvin is absolute zero)
                ELSIF l_temp_k <= 0 OR l_temp_c NOT BETWEEN -60 AND 60 THEN
                    l_reason := 'IMPOSSIBLE_TEMP';
                    l_detail := 'Temperature ' || l_temp_k || ' K is not possible.';

                -- 5. Impossible rainfall
                ELSIF l_rain < 0 OR l_rain > 1000 THEN
                    l_reason := 'IMPOSSIBLE_RAIN';
                    l_detail := 'Rain of ' || l_rain || ' mm in one hour is not possible.';

                -- 6. Volume outside the believable range (rule R7)
                ELSIF l_volume <= 0 OR l_volume > pkg_rules.c_max_volume THEN
                    l_reason := 'OUTLIER_VOLUME';
                    l_detail := 'Volume ' || l_volume || ' is outside 1-' || pkg_rules.c_max_volume || '.';
                END IF;

                l_seen_rows(l_row_key) := 1;
                l_hour_key := TO_CHAR(l_ts, 'YYYYMMDDHH24');

                -- 7. Same hour seen before: an extra weather condition,
                --    unless it conflicts with what was loaded.
                IF l_reason IS NULL AND l_seen_hours.EXISTS(l_hour_key) THEN
                    IF l_hour_vols(l_hour_key) <> l_volume THEN
                        l_reason := 'DUPLICATE_ROW';
                        l_detail := 'Hour already loaded with a different volume ('
                                    || l_hour_vols(l_hour_key) || ').';
                    ELSIF l_seen_conds.EXISTS(l_hour_key || '|' || l_rows(i).weather_description) THEN
                        l_reason := 'DUPLICATE_ROW';
                        l_detail := 'Hour and weather already loaded with other values.';
                    ELSE
                        -- Not an error: the traffic count is stored once,
                        -- this row only adds a weather condition.
                        w_hour_id(w_hour_id.COUNT + 1) := l_seen_hours(l_hour_key);
                        w_main(w_main.COUNT + 1)       := l_rows(i).weather_main;
                        w_desc(w_desc.COUNT + 1)       := l_rows(i).weather_description;
                        l_seen_conds(l_hour_key || '|' || l_rows(i).weather_description) := 1;
                        l_accepted := l_accepted + 1;
                    END IF;

                -- New, clean hour
                ELSIF l_reason IS NULL THEN
                    l_hour_id := seq_traffic_hours.NEXTVAL;
                    l_seen_hours(l_hour_key) := l_hour_id;
                    l_hour_vols(l_hour_key)  := l_volume;
                    l_seen_conds(l_hour_key || '|' || l_rows(i).weather_description) := 1;

                    ok_hour_id(ok_hour_id.COUNT + 1) := l_hour_id;
                    ok_ts(ok_ts.COUNT + 1)           := l_ts;
                    ok_volume(ok_volume.COUNT + 1)   := l_volume;
                    ok_temp(ok_temp.COUNT + 1)       := l_temp_c;
                    ok_rain(ok_rain.COUNT + 1)       := l_rain;
                    ok_snow(ok_snow.COUNT + 1)       := l_snow;
                    ok_clouds(ok_clouds.COUNT + 1)   := l_clouds;

                    w_hour_id(w_hour_id.COUNT + 1) := l_hour_id;
                    w_main(w_main.COUNT + 1)       := l_rows(i).weather_main;
                    w_desc(w_desc.COUNT + 1)       := l_rows(i).weather_description;
                    l_accepted := l_accepted + 1;
                END IF;

                -- Rejected: keep the row with its reason
                IF l_reason IS NOT NULL THEN
                    r_stg_id(r_stg_id.COUNT + 1) := l_rows(i).stg_id;
                    r_reason(r_reason.COUNT + 1) := l_reason;
                    r_detail(r_detail.COUNT + 1) := l_detail;
                    r_date(r_date.COUNT + 1)     := SUBSTR(l_rows(i).date_time, 1, 50);
                    r_temp(r_temp.COUNT + 1)     := SUBSTR(l_rows(i).temp, 1, 50);
                    r_rain(r_rain.COUNT + 1)     := SUBSTR(l_rows(i).rain_1h, 1, 50);
                    r_volume(r_volume.COUNT + 1) := SUBSTR(l_rows(i).traffic_volume, 1, 50);
                    l_rejected := l_rejected + 1;
                END IF;

                -- Holiday names: the raw data marks only midnight, so the
                -- DATE is stored and covers the whole day. 'None' = no holiday.
                IF l_ts IS NOT NULL
                   AND l_rows(i).holiday IS NOT NULL
                   AND l_rows(i).holiday <> 'None'
                   AND NOT l_seen_hols.EXISTS(TO_CHAR(l_ts, 'YYYYMMDD')) THEN
                    l_seen_hols(TO_CHAR(l_ts, 'YYYYMMDD')) := 1;
                    h_date(h_date.COUNT + 1) := TRUNC(l_ts);
                    h_name(h_name.COUNT + 1) := SUBSTR(l_rows(i).holiday, 1, 60);
                END IF;
            END LOOP;

            -- Write the batch: three bulk inserts instead of row by row
            FORALL j IN 1 .. ok_hour_id.COUNT
                INSERT INTO traffic_hours (hour_id, road_id, hour_ts, traffic_volume,
                                           temp_c, rain_mm, snow_mm, cloud_pct, load_run_id)
                VALUES (ok_hour_id(j), l_road_id, ok_ts(j), ok_volume(j),
                        ok_temp(j), ok_rain(j), ok_snow(j), ok_clouds(j), l_run_id);

            FORALL j IN 1 .. w_hour_id.COUNT
                INSERT INTO weather_conditions (hour_id, weather_main, weather_description)
                VALUES (w_hour_id(j), w_main(j), w_desc(j));

            FORALL j IN 1 .. r_stg_id.COUNT
                INSERT INTO load_rejects (load_run_id, stg_id, reason_code, reason_detail,
                                          raw_date_time, raw_temp, raw_rain_1h, raw_traffic_volume)
                VALUES (l_run_id, r_stg_id(j), r_reason(j), r_detail(j),
                        r_date(j), r_temp(j), r_rain(j), r_volume(j));

            -- Empty the batch collections for the next 1,000 rows
            ok_hour_id.DELETE; ok_ts.DELETE;   ok_volume.DELETE; ok_temp.DELETE;
            ok_rain.DELETE;    ok_snow.DELETE; ok_clouds.DELETE;
            w_hour_id.DELETE; w_main.DELETE; w_desc.DELETE;
            r_stg_id.DELETE;  r_reason.DELETE; r_detail.DELETE; r_date.DELETE;
            r_temp.DELETE;    r_rain.DELETE;   r_volume.DELETE;
        END LOOP;
        CLOSE c_stage;

        FORALL j IN 1 .. h_date.COUNT
            INSERT INTO holidays (holiday_date, holiday_name)
            VALUES (h_date(j), h_name(j));

        UPDATE load_runs
        SET    finished_at   = SYSDATE,
               rows_read     = l_read,
               rows_loaded   = l_accepted,
               rows_rejected = l_rejected
        WHERE  load_run_id = l_run_id;

        pkg_audit.log_change('LOAD', 'TRAFFIC_HOURS', l_run_id, NULL,
            'read=' || l_read || ', loaded=' || l_accepted || ', rejected=' || l_rejected);

        COMMIT;   -- the load commits its own work
        print_report(p_user_id, l_run_id);

    EXCEPTION
        WHEN OTHERS THEN
            IF c_stage%ISOPEN THEN
                CLOSE c_stage;
            END IF;
            ROLLBACK;
            RAISE;
    END run_load;


    PROCEDURE print_report (
        p_user_id      IN app_users.user_id%TYPE,
        p_load_run_id  IN load_runs.load_run_id%TYPE DEFAULT NULL
    ) IS
        l_run       load_runs%ROWTYPE;
        l_hours     NUMBER;
        l_conds     NUMBER;
        l_holidays  NUMBER;

        CURSOR c_reasons (cp_run NUMBER) IS
            SELECT reason_code, COUNT(*) AS rows_count
            FROM   load_rejects
            WHERE  load_run_id = cp_run
            GROUP  BY reason_code
            ORDER  BY COUNT(*) DESC;

        -- Two example rows per reason
        CURSOR c_examples (cp_run NUMBER) IS
            SELECT reason_code, raw_date_time, raw_temp, raw_rain_1h, raw_traffic_volume, reason_detail
            FROM  (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY reason_code ORDER BY reject_id) AS rn
                   FROM   load_rejects r
                   WHERE  load_run_id = cp_run)
            WHERE  rn <= 2
            ORDER  BY reason_code, rn;
    BEGIN
        pkg_security.check_access(p_user_id, 'LOAD_DATA');

        IF p_load_run_id IS NULL THEN
            SELECT * INTO l_run
            FROM   load_runs
            WHERE  load_run_id = (SELECT MAX(load_run_id) FROM load_runs);
        ELSE
            SELECT * INTO l_run FROM load_runs WHERE load_run_id = p_load_run_id;
        END IF;

        SELECT COUNT(*) INTO l_hours FROM traffic_hours WHERE load_run_id = l_run.load_run_id;
        SELECT COUNT(*) INTO l_conds
        FROM   weather_conditions w JOIN traffic_hours t ON t.hour_id = w.hour_id
        WHERE  t.load_run_id = l_run.load_run_id;
        SELECT COUNT(*) INTO l_holidays FROM holidays;

        DBMS_OUTPUT.PUT_LINE('==============================================================');
        DBMS_OUTPUT.PUT_LINE(' LOAD REPORT  run ' || l_run.load_run_id || '  started '
                             || TO_CHAR(l_run.started_at, 'DD-MON-YYYY HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('==============================================================');
        DBMS_OUTPUT.PUT_LINE(RPAD(' Rows read from the file', 40, '.') || LPAD(l_run.rows_read, 8));
        DBMS_OUTPUT.PUT_LINE(RPAD(' Rows accepted', 40, '.')            || LPAD(l_run.rows_loaded, 8));
        DBMS_OUTPUT.PUT_LINE(RPAD('   new hours in TRAFFIC_HOURS', 40, '.') || LPAD(l_hours, 8));
        DBMS_OUTPUT.PUT_LINE(RPAD('   weather conditions stored', 40, '.')  || LPAD(l_conds, 8));
        DBMS_OUTPUT.PUT_LINE(RPAD(' Rows rejected', 40, '.')            || LPAD(l_run.rows_rejected, 8));
        FOR r IN c_reasons(l_run.load_run_id) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD('   ' || r.reason_code, 40, '.') || LPAD(r.rows_count, 8));
        END LOOP;
        DBMS_OUTPUT.PUT_LINE(RPAD(' Holiday dates found', 40, '.')      || LPAD(l_holidays, 8));
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(' Examples of rejected rows:');
        FOR e IN c_examples(l_run.load_run_id) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || RPAD(e.reason_code, 16) || RPAD(NVL(e.raw_date_time, '-'), 21)
                                 || 'temp=' || RPAD(NVL(e.raw_temp, '-'), 8)
                                 || ' rain=' || RPAD(NVL(e.raw_rain_1h, '-'), 7)
                                 || ' volume=' || NVL(e.raw_traffic_volume, '-'));
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('==============================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20040, 'No load run found.');
    END print_report;

END pkg_load;
/

CREATE OR REPLACE PACKAGE pkg_ui AS

    -- ID of the last permit, incident or user created, so the next
    -- command can use it:  EXEC pkg_ui.approve_permit(2, pkg_ui.g_last_id);
    g_last_id  NUMBER;

    PROCEDURE menu                   (p_user_id IN NUMBER);
    PROCEDURE show_locations         (p_user_id IN NUMBER);
    PROCEDURE show_expected_traffic  (p_user_id IN NUMBER, p_day IN VARCHAR2);
    PROCEDURE show_jam_hours         (p_user_id IN NUMBER);
    PROCEDURE show_method_comparison (p_user_id IN NUMBER);

    PROCEDURE request_permit  (p_user_id IN NUMBER, p_location_id IN NUMBER,
                               p_start IN VARCHAR2, p_end IN VARCHAR2, p_reason IN VARCHAR2);
    PROCEDURE approve_permit  (p_user_id IN NUMBER, p_permit_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
    PROCEDURE reject_permit   (p_user_id IN NUMBER, p_permit_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
    PROCEDURE show_permits    (p_user_id IN NUMBER);

    PROCEDURE log_incident    (p_user_id IN NUMBER, p_location_id IN NUMBER,
                               p_type IN VARCHAR2, p_description IN VARCHAR2 DEFAULT NULL);
    PROCEDURE close_incident  (p_user_id IN NUMBER, p_incident_id IN NUMBER);
    PROCEDURE show_incidents  (p_user_id IN NUMBER);

    PROCEDURE show_alerts       (p_user_id IN NUMBER);
    PROCEDURE acknowledge_alert (p_user_id IN NUMBER, p_alert_id IN NUMBER);
    PROCEDURE escalate_alerts   (p_user_id IN NUMBER, p_hours_later IN NUMBER DEFAULT 0);

    PROCEDURE create_user     (p_admin_id IN NUMBER, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                               p_role_name IN VARCHAR2, p_email IN VARCHAR2 DEFAULT NULL);
    PROCEDURE deactivate_user (p_admin_id IN NUMBER, p_user_id IN NUMBER);
    PROCEDURE activate_user   (p_admin_id IN NUMBER, p_user_id IN NUMBER);
    PROCEDURE show_users      (p_admin_id IN NUMBER);

    PROCEDURE run_load        (p_admin_id IN NUMBER, p_replace IN VARCHAR2 DEFAULT 'N');

END pkg_ui;
/

CREATE OR REPLACE PACKAGE BODY pkg_ui AS

    c_line  CONSTANT VARCHAR2(80) := RPAD('-', 78, '-');

    -- Private helpers ---------------------------------------------------
    PROCEDURE say (p_text IN VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_text);
    END say;

    PROCEDURE title (p_text IN VARCHAR2) IS
    BEGIN
        say(RPAD('=', 78, '='));
        say(' ' || p_text);
        say(RPAD('=', 78, '='));
    END title;

    -- Prints the first line of an error (Oracle adds trigger and line
    -- details on the following lines, which users do not need).
    PROCEDURE blocked (p_error IN VARCHAR2) IS
        l_first  VARCHAR2(4000) := p_error;
    BEGIN
        IF INSTR(l_first, CHR(10)) > 0 THEN
            l_first := SUBSTR(l_first, 1, INSTR(l_first, CHR(10)) - 1);
        END IF;
        say('BLOCKED: ' || l_first);
    END blocked;

    FUNCTION fmt (p_date IN DATE) RETURN VARCHAR2 IS
    BEGIN
        RETURN TO_CHAR(p_date, 'DY DD-MON-YYYY HH24:MI', 'NLS_DATE_LANGUAGE=ENGLISH');
    END fmt;

    -- Accepts 'YYYY-MM-DD HH24:MI' or 'YYYY-MM-DD'; NULL if neither.
    FUNCTION to_dt (p_text IN VARCHAR2) RETURN DATE IS
    BEGIN
        RETURN NVL(fn_to_date(p_text, 'YYYY-MM-DD HH24:MI'), fn_to_date(p_text, 'YYYY-MM-DD'));
    END to_dt;

    FUNCTION username_of (p_user_id IN NUMBER) RETURN VARCHAR2 IS
        l_name  app_users.username%TYPE;
    BEGIN
        SELECT username INTO l_name FROM app_users WHERE user_id = p_user_id;
        RETURN l_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN '-';
    END username_of;


    -- Menu: what this user may do (uses has_permission) -------------
    PROCEDURE menu (p_user_id IN NUMBER) IS
        CURSOR c_actions IS
            SELECT DISTINCT action_code FROM role_permissions ORDER BY action_code;
    BEGIN
        title('Actions for ' || username_of(p_user_id));
        FOR a IN c_actions LOOP
            say('  ' || RPAD(a.action_code, 22)
                || CASE pkg_security.has_permission(p_user_id, a.action_code)
                        WHEN 'Y' THEN 'allowed' ELSE '-' END);
        END LOOP;
    END menu;


    PROCEDURE show_locations (p_user_id IN NUMBER) IS
        CURSOR c_loc IS
            SELECT l.location_id, r.road_name || ' ' || r.direction AS road, l.location_name
            FROM   locations l JOIN roads r ON r.road_id = l.road_id
            ORDER  BY l.location_id;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_TRAFFIC');
        title('Locations');
        say(LPAD('ID', 4) || '  ' || RPAD('ROAD', 12) || 'LOCATION');
        say(c_line);
        FOR r IN c_loc LOOP
            say(LPAD(r.location_id, 4) || '  ' || RPAD(r.road, 12) || r.location_name);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_locations;


    -- Road users: expected traffic for one day ----------------------
    PROCEDURE show_expected_traffic (p_user_id IN NUMBER, p_day IN VARCHAR2) IS
        l_day     DATE := TRUNC(to_dt(p_day));
        l_road    NUMBER := fn_road_id('I-94', 'WB');
        l_method  VARCHAR2(20);
        l_found   BOOLEAN := FALSE;
        CURSOR c_hours (cp_method VARCHAR2) IS
            SELECT forecast_hour, predicted_volume
            FROM   traffic_forecasts
            WHERE  road_id = l_road
            AND    method  = cp_method
            AND    forecast_hour >= l_day
            AND    forecast_hour <  l_day + 1
            ORDER  BY forecast_hour;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_TRAFFIC');
        IF l_day IS NULL THEN
            blocked('Type the day as YYYY-MM-DD, for example 2018-10-02.');
            RETURN;
        END IF;
        l_method := pkg_forecast.active_method(l_road);

        title('Expected traffic on I-94 WB, ' || TO_CHAR(l_day, 'FMDay DD-Mon-YYYY', 'NLS_DATE_LANGUAGE=ENGLISH')
              || ' (' || l_method || ')');
        say('HOUR   VEHICLES  LEVEL     ');
        say(c_line);
        FOR r IN c_hours(l_method) LOOP
            l_found := TRUE;
            say(TO_CHAR(r.forecast_hour, 'HH24:MI') || LPAD(r.predicted_volume, 10) || '  '
                || RPAD(pkg_forecast.traffic_level(r.predicted_volume), 10)
                || RPAD('#', ROUND(r.predicted_volume / 250), '#'));
        END LOOP;
        IF NOT l_found THEN
            say('No forecast for this day. Forecasts exist for the 7 days after the data ends.');
        END IF;
        say('Jam = ' || pkg_rules.c_jam_threshold || '+ vehicles/hour.  Each # = 250 vehicles.');
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_expected_traffic;


    PROCEDURE show_jam_hours (p_user_id IN NUMBER) IS
        l_road       NUMBER := fn_road_id('I-94', 'WB');
        l_method     VARCHAR2(20);
        l_threshold  NUMBER := pkg_rules.c_jam_threshold;
        l_count      NUMBER := 0;
        CURSOR c_jams (cp_method VARCHAR2) IS
            SELECT forecast_hour, predicted_volume
            FROM   traffic_forecasts
            WHERE  road_id = l_road
            AND    method  = cp_method
            AND    predicted_volume >= l_threshold
            ORDER  BY forecast_hour;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_TRAFFIC');
        l_method := pkg_forecast.active_method(l_road);
        title('Forecast jam hours on I-94 WB (' || l_method || ', ' || l_threshold || '+ vehicles/hour)');
        FOR r IN c_jams(l_method) LOOP
            l_count := l_count + 1;
            say('  ' || fmt(r.forecast_hour) || LPAD(r.predicted_volume, 8) || ' vehicles');
        END LOOP;
        say(l_count || ' jam hour(s). Road works will not be approved in these hours (rule R1).');
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_jam_hours;


    PROCEDURE show_method_comparison (p_user_id IN NUMBER) IS
    BEGIN
        title('Prediction methods compared on the same test weeks');
        pkg_forecast.print_comparison(p_user_id, fn_road_id('I-94', 'WB'));
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_method_comparison;


    -- Permits ------------------------------------------------------
    PROCEDURE request_permit (p_user_id IN NUMBER, p_location_id IN NUMBER,
                              p_start IN VARCHAR2, p_end IN VARCHAR2, p_reason IN VARCHAR2) IS
        l_id  NUMBER;
    BEGIN
        IF to_dt(p_start) IS NULL OR to_dt(p_end) IS NULL THEN
            blocked('Type times as YYYY-MM-DD HH24:MI, for example 2018-10-02 15:00.');
            RETURN;
        END IF;
        pkg_officer.request_permit(p_user_id, p_location_id, to_dt(p_start), to_dt(p_end), p_reason, l_id);
        COMMIT;
        g_last_id := l_id;
        say('OK: permit #' || l_id || ' requested for ' || fmt(to_dt(p_start)) || ' to '
            || fmt(to_dt(p_end)) || '. It now waits for a planner.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END request_permit;


    PROCEDURE approve_permit (p_user_id IN NUMBER, p_permit_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        pkg_planner.approve_permit(p_user_id, p_permit_id, p_note);
        COMMIT;
        say('OK: permit #' || p_permit_id || ' APPROVED by ' || username_of(p_user_id) || '.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END approve_permit;


    PROCEDURE reject_permit (p_user_id IN NUMBER, p_permit_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        pkg_planner.reject_permit(p_user_id, p_permit_id, p_note);
        COMMIT;
        say('OK: permit #' || p_permit_id || ' REJECTED by ' || username_of(p_user_id) || '.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END reject_permit;


    PROCEDURE show_permits (p_user_id IN NUMBER) IS
        CURSOR c_permits IS
            SELECT p.permit_id, l.location_name, p.start_ts, p.end_ts, p.status,
                   p.requested_by, p.decided_by
            FROM   roadwork_permits p JOIN locations l ON l.location_id = p.location_id
            ORDER  BY p.permit_id;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_OPERATIONS');
        title('Road-work permits');
        say(LPAD('#', 4) || '  ' || RPAD('LOCATION', 28) || RPAD('FROM', 23) || RPAD('TO', 8)
            || RPAD('STATUS', 11) || 'BY / DECIDED BY');
        say(c_line);
        FOR r IN c_permits LOOP
            say(LPAD(r.permit_id, 4) || '  ' || RPAD(SUBSTR(r.location_name, 1, 27), 28)
                || RPAD(fmt(r.start_ts), 23) || RPAD(TO_CHAR(r.end_ts, 'HH24:MI'), 8)
                || RPAD(r.status, 11) || username_of(r.requested_by)
                || CASE WHEN r.decided_by IS NOT NULL THEN ' / ' || username_of(r.decided_by) END);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_permits;


    -- Incidents ----------------------------------------------------
    PROCEDURE log_incident (p_user_id IN NUMBER, p_location_id IN NUMBER,
                            p_type IN VARCHAR2, p_description IN VARCHAR2 DEFAULT NULL) IS
        l_id  NUMBER;
    BEGIN
        pkg_officer.log_incident(p_user_id, p_location_id, p_type, p_description, l_id);
        COMMIT;
        g_last_id := l_id;
        say('OK: incident #' || l_id || ' (' || UPPER(p_type) || ') logged at location '
            || p_location_id || '.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END log_incident;


    PROCEDURE close_incident (p_user_id IN NUMBER, p_incident_id IN NUMBER) IS
        l_minutes  NUMBER;
    BEGIN
        pkg_officer.close_incident(p_user_id, p_incident_id);
        COMMIT;
        SELECT duration_min INTO l_minutes FROM incidents WHERE incident_id = p_incident_id;
        say('OK: incident #' || p_incident_id || ' closed after ' || l_minutes || ' minute(s).');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END close_incident;


    PROCEDURE show_incidents (p_user_id IN NUMBER) IS
        CURSOR c_inc IS
            SELECT i.incident_id, l.location_name, i.incident_type, i.status,
                   i.opened_at, i.duration_min, i.opened_by
            FROM   incidents i JOIN locations l ON l.location_id = i.location_id
            ORDER  BY i.incident_id;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_OPERATIONS');
        title('Incidents');
        say(LPAD('#', 4) || '  ' || RPAD('LOCATION', 28) || RPAD('TYPE', 11) || RPAD('STATUS', 8)
            || RPAD('OPENED', 23) || 'MINUTES');
        say(c_line);
        FOR r IN c_inc LOOP
            say(LPAD(r.incident_id, 4) || '  ' || RPAD(SUBSTR(r.location_name, 1, 27), 28)
                || RPAD(r.incident_type, 11) || RPAD(r.status, 8) || RPAD(fmt(r.opened_at), 23)
                || NVL(TO_CHAR(r.duration_min), '-'));
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_incidents;


    -- Alerts -------------------------------------------------------
    PROCEDURE show_alerts (p_user_id IN NUMBER) IS
        CURSOR c_alerts IS
            SELECT * FROM (
                SELECT a.alert_id, a.status, a.message, a.acknowledged_by
                FROM   jam_alerts a JOIN traffic_forecasts f ON f.forecast_id = a.forecast_id
                ORDER  BY f.forecast_hour)
            WHERE ROWNUM <= 30;
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_OPERATIONS');
        title('Jam alerts (first 30)');
        FOR r IN c_alerts LOOP
            say(LPAD(r.alert_id, 4) || '  ' || RPAD(r.status, 13) || r.message
                || CASE WHEN r.acknowledged_by IS NOT NULL THEN '  [' || username_of(r.acknowledged_by) || ']' END);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_alerts;


    PROCEDURE acknowledge_alert (p_user_id IN NUMBER, p_alert_id IN NUMBER) IS
    BEGIN
        pkg_officer.acknowledge_alert(p_user_id, p_alert_id);
        COMMIT;
        say('OK: alert #' || p_alert_id || ' acknowledged by ' || username_of(p_user_id) || '.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END acknowledge_alert;


    PROCEDURE escalate_alerts (p_user_id IN NUMBER, p_hours_later IN NUMBER DEFAULT 0) IS
    BEGIN
        IF NVL(p_hours_later, 0) > 0 THEN
            say('(Pretending it is ' || p_hours_later || ' hour(s) later.)');
        END IF;
        pkg_alerts.escalate_overdue(p_user_id, SYSDATE + NVL(p_hours_later, 0) / 24);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END escalate_alerts;


    -- Users --------------------------------------------------------
    PROCEDURE create_user (p_admin_id IN NUMBER, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                           p_role_name IN VARCHAR2, p_email IN VARCHAR2 DEFAULT NULL) IS
        l_id  NUMBER;
    BEGIN
        pkg_admin.create_user(p_admin_id, p_username, p_full_name, p_role_name, p_email, l_id);
        COMMIT;
        g_last_id := l_id;
        say('OK: user ' || LOWER(p_username) || ' created with ID ' || l_id || ' as ' || UPPER(p_role_name) || '.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END create_user;


    PROCEDURE deactivate_user (p_admin_id IN NUMBER, p_user_id IN NUMBER) IS
    BEGIN
        pkg_admin.deactivate_user(p_admin_id, p_user_id);
        COMMIT;
        say('OK: ' || username_of(p_user_id) || ' is now INACTIVE and cannot do any action.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END deactivate_user;


    PROCEDURE activate_user (p_admin_id IN NUMBER, p_user_id IN NUMBER) IS
    BEGIN
        pkg_admin.activate_user(p_admin_id, p_user_id);
        COMMIT;
        say('OK: ' || username_of(p_user_id) || ' is ACTIVE again.');
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK; blocked(SQLERRM);
    END activate_user;


    PROCEDURE show_users (p_admin_id IN NUMBER) IS
        CURSOR c_users IS
            SELECT u.user_id, u.username, u.full_name, r.role_name, u.status
            FROM   app_users u JOIN roles r ON r.role_id = u.role_id
            ORDER  BY u.user_id;
    BEGIN
        pkg_security.check_access(p_admin_id, 'MANAGE_USERS');
        title('Users');
        say(LPAD('ID', 4) || '  ' || RPAD('USERNAME', 18) || RPAD('NAME', 22) || RPAD('ROLE', 17) || 'STATUS');
        say(c_line);
        FOR r IN c_users LOOP
            say(LPAD(r.user_id, 4) || '  ' || RPAD(r.username, 18) || RPAD(r.full_name, 22)
                || RPAD(r.role_name, 17) || r.status);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END show_users;


    -- Data load ----------------------------------------------------
    PROCEDURE run_load (p_admin_id IN NUMBER, p_replace IN VARCHAR2 DEFAULT 'N') IS
    BEGIN
        pkg_load.run_load(p_admin_id, p_replace);   -- prints its own report
    EXCEPTION
        WHEN OTHERS THEN blocked(SQLERRM);
    END run_load;

END pkg_ui;
/

CREATE OR REPLACE PACKAGE BODY pkg_officer AS

    PROCEDURE request_permit (
        p_user_id      IN  app_users.user_id%TYPE,
        p_location_id  IN  locations.location_id%TYPE,
        p_start        IN  DATE,
        p_end          IN  DATE,
        p_reason       IN  VARCHAR2,
        p_permit_id    OUT roadwork_permits.permit_id%TYPE
    ) IS
        l_count    NUMBER;
        l_overlap  roadwork_permits.permit_id%TYPE;
    BEGIN
        pkg_security.check_access(p_user_id, 'REQUEST_PERMIT');

        SELECT COUNT(*) INTO l_count FROM locations WHERE location_id = p_location_id;
        IF l_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20023, 'Location ' || p_location_id || ' does not exist.');
        END IF;

        IF p_start IS NULL OR p_end IS NULL THEN
            RAISE_APPLICATION_ERROR(-20023, 'Start and end times are required.');
        ELSIF p_end <= p_start THEN
            RAISE_APPLICATION_ERROR(-20023, 'The end time must be after the start time.');
        ELSIF p_start <> TRUNC(p_start, 'HH') OR p_end <> TRUNC(p_end, 'HH') THEN
            RAISE_APPLICATION_ERROR(-20023, 'Permits start and end on whole hours (e.g. 15:00).');
        ELSIF TRIM(p_reason) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20023, 'A reason for the road works is required.');
        END IF;

        -- Rule R3: no overlap with an approved closure at this location
        l_overlap := fn_overlapping_permit(p_location_id, p_start, p_end, NULL);
        IF l_overlap IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20022,
                'These hours overlap approved permit #' || l_overlap
                || ' at the same location (rule R3).');
        END IF;

        INSERT INTO roadwork_permits (location_id, requested_by, start_ts, end_ts, reason)
        VALUES (p_location_id, p_user_id, p_start, p_end, TRIM(p_reason))
        RETURNING permit_id INTO p_permit_id;
    END request_permit;


    PROCEDURE log_incident (
        p_user_id      IN  app_users.user_id%TYPE,
        p_location_id  IN  locations.location_id%TYPE,
        p_type         IN  VARCHAR2,
        p_description  IN  VARCHAR2,
        p_incident_id  OUT incidents.incident_id%TYPE
    ) IS
        l_count  NUMBER;
        l_open   incidents.incident_id%TYPE;
        l_type   VARCHAR2(20) := UPPER(TRIM(p_type));
    BEGIN
        pkg_security.check_access(p_user_id, 'LOG_INCIDENT');

        SELECT COUNT(*) INTO l_count FROM locations WHERE location_id = p_location_id;
        IF l_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20032, 'Location ' || p_location_id || ' does not exist.');
        END IF;

        IF l_type IS NULL OR l_type NOT IN ('CRASH', 'BREAKDOWN', 'DEBRIS', 'FLOODING', 'OTHER') THEN
            RAISE_APPLICATION_ERROR(-20032,
                'Incident type must be CRASH, BREAKDOWN, DEBRIS, FLOODING or OTHER.');
        END IF;

        -- Rule R4: only one open incident per location
        SELECT MIN(incident_id) INTO l_open
        FROM   incidents
        WHERE  location_id = p_location_id
        AND    status = 'OPEN';

        IF l_open IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20030,
                'Incident #' || l_open || ' is still open at this location. '
                || 'Close it before logging a new one (rule R4).');
        END IF;

        INSERT INTO incidents (location_id, incident_type, description, opened_by)
        VALUES (p_location_id, l_type, p_description, p_user_id)
        RETURNING incident_id INTO p_incident_id;
    END log_incident;


    PROCEDURE close_incident (
        p_user_id      IN app_users.user_id%TYPE,
        p_incident_id  IN incidents.incident_id%TYPE
    ) IS
        l_status  incidents.status%TYPE;
    BEGIN
        pkg_security.check_access(p_user_id, 'CLOSE_INCIDENT');

        SELECT status INTO l_status
        FROM   incidents
        WHERE  incident_id = p_incident_id
        FOR UPDATE;

        IF l_status = 'CLOSED' THEN
            RAISE_APPLICATION_ERROR(-20031, 'Incident #' || p_incident_id || ' is already closed.');
        END IF;

        -- The trigger fills closed_at and duration_min
        UPDATE incidents
        SET    status = 'CLOSED',
               closed_by = p_user_id,
               closed_at = SYSDATE
        WHERE  incident_id = p_incident_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20031, 'Incident #' || p_incident_id || ' does not exist.');
    END close_incident;


    PROCEDURE acknowledge_alert (
        p_user_id   IN app_users.user_id%TYPE,
        p_alert_id  IN jam_alerts.alert_id%TYPE
    ) IS
        l_status  jam_alerts.status%TYPE;
    BEGIN
        pkg_security.check_access(p_user_id, 'ACKNOWLEDGE_ALERT');

        SELECT status INTO l_status
        FROM   jam_alerts
        WHERE  alert_id = p_alert_id
        FOR UPDATE;

        IF l_status = 'ACKNOWLEDGED' THEN
            RAISE_APPLICATION_ERROR(-20033, 'Alert #' || p_alert_id || ' is already acknowledged.');
        END IF;

        UPDATE jam_alerts
        SET    status = 'ACKNOWLEDGED',
               acknowledged_by = p_user_id,
               acknowledged_at = SYSDATE
        WHERE  alert_id = p_alert_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20033, 'Alert #' || p_alert_id || ' does not exist.');
    END acknowledge_alert;

END pkg_officer;
/

CREATE OR REPLACE PACKAGE BODY pkg_planner AS

    -- Private: shared by approve and reject.
    PROCEDURE decide (
        p_user_id     IN app_users.user_id%TYPE,
        p_permit_id   IN roadwork_permits.permit_id%TYPE,
        p_new_status  IN VARCHAR2,
        p_note        IN VARCHAR2
    ) IS
        l_permit   roadwork_permits%ROWTYPE;
        l_overlap  roadwork_permits.permit_id%TYPE;
    BEGIN
        BEGIN
            SELECT * INTO l_permit
            FROM   roadwork_permits
            WHERE  permit_id = p_permit_id
            FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20024, 'Permit #' || p_permit_id || ' does not exist.');
        END;

        IF l_permit.status <> 'REQUESTED' THEN
            RAISE_APPLICATION_ERROR(-20024,
                'Permit #' || p_permit_id || ' is already ' || l_permit.status
                || '. Only REQUESTED permits can be decided.');
        END IF;

        -- Rule R2: nobody decides their own request
        IF l_permit.requested_by = p_user_id THEN
            RAISE_APPLICATION_ERROR(-20020,
                'You requested permit #' || p_permit_id
                || ', so another planner must decide it (rule R2).');
        END IF;

        -- Rule R3, checked again at decision time: another permit at the
        -- same place may have been approved since this one was requested.
        IF p_new_status = 'APPROVED' THEN
            l_overlap := fn_overlapping_permit(l_permit.location_id, l_permit.start_ts,
                                               l_permit.end_ts, p_permit_id);
            IF l_overlap IS NOT NULL THEN
                RAISE_APPLICATION_ERROR(-20022,
                    'Permit #' || p_permit_id || ' overlaps approved permit #' || l_overlap
                    || ' at the same location (rule R3).');
            END IF;
        END IF;

        -- Rule R1 (no approval in a forecast jam hour) is enforced by
        -- trigger trg_permit_block when this UPDATE runs.
        UPDATE roadwork_permits
        SET    status        = p_new_status,
               decided_by    = p_user_id,
               decided_at    = SYSDATE,
               decision_note = p_note
        WHERE  permit_id = p_permit_id;
    END decide;


    PROCEDURE approve_permit (
        p_user_id    IN app_users.user_id%TYPE,
        p_permit_id  IN roadwork_permits.permit_id%TYPE,
        p_note       IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'APPROVE_PERMIT');
        decide(p_user_id, p_permit_id, 'APPROVED', p_note);
    END approve_permit;


    PROCEDURE reject_permit (
        p_user_id    IN app_users.user_id%TYPE,
        p_permit_id  IN roadwork_permits.permit_id%TYPE,
        p_note       IN VARCHAR2
    ) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'REJECT_PERMIT');
        IF TRIM(p_note) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20025, 'A rejected permit must say why. Add a note.');
        END IF;
        decide(p_user_id, p_permit_id, 'REJECTED', TRIM(p_note));
    END reject_permit;

END pkg_planner;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

    PROCEDURE set_status (
        p_admin_id    IN app_users.user_id%TYPE,
        p_user_id     IN app_users.user_id%TYPE,
        p_new_status  IN VARCHAR2
    ) IS
        l_status    app_users.status%TYPE;
        l_username  app_users.username%TYPE;
    BEGIN
        pkg_security.check_access(p_admin_id, 'MANAGE_USERS');

        IF p_user_id = p_admin_id AND p_new_status = 'INACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20041, 'You cannot deactivate your own account.');
        END IF;

        BEGIN
            SELECT status, username INTO l_status, l_username
            FROM   app_users
            WHERE  user_id = p_user_id
            FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20042, 'User ' || p_user_id || ' does not exist.');
        END;

        IF l_status = p_new_status THEN
            RAISE_APPLICATION_ERROR(-20042,
                'User ' || l_username || ' is already ' || p_new_status || '.');
        END IF;

        UPDATE app_users SET status = p_new_status WHERE user_id = p_user_id;
    END set_status;


    PROCEDURE create_user (
        p_admin_id   IN  app_users.user_id%TYPE,
        p_username   IN  VARCHAR2,
        p_full_name  IN  VARCHAR2,
        p_role_name  IN  VARCHAR2,
        p_email      IN  VARCHAR2,
        p_user_id    OUT app_users.user_id%TYPE
    ) IS
        l_role_id   roles.role_id%TYPE;
        l_count     NUMBER;
        l_username  VARCHAR2(50) := LOWER(TRIM(p_username));
    BEGIN
        pkg_security.check_access(p_admin_id, 'MANAGE_USERS');

        IF l_username IS NULL OR TRIM(p_full_name) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20042, 'Username and full name are required.');
        END IF;

        BEGIN
            SELECT role_id INTO l_role_id FROM roles WHERE role_name = UPPER(TRIM(p_role_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20042,
                    'Role ' || p_role_name || ' does not exist. Use ROAD_USER, '
                    || 'TRAFFIC_OFFICER, CITY_PLANNER or ADMIN.');
        END;

        SELECT COUNT(*) INTO l_count FROM app_users WHERE username = l_username;
        IF l_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20042, 'Username ' || l_username || ' is already taken.');
        END IF;

        INSERT INTO app_users (username, full_name, email, role_id)
        VALUES (l_username, TRIM(p_full_name), LOWER(TRIM(p_email)), l_role_id)
        RETURNING user_id INTO p_user_id;
    END create_user;


    PROCEDURE deactivate_user (
        p_admin_id  IN app_users.user_id%TYPE,
        p_user_id   IN app_users.user_id%TYPE
    ) IS
    BEGIN
        set_status(p_admin_id, p_user_id, 'INACTIVE');
    END deactivate_user;


    PROCEDURE activate_user (
        p_admin_id  IN app_users.user_id%TYPE,
        p_user_id   IN app_users.user_id%TYPE
    ) IS
    BEGIN
        set_status(p_admin_id, p_user_id, 'ACTIVE');
    END activate_user;

END pkg_admin;
/


CREATE OR REPLACE PACKAGE BODY pkg_alerts AS

    PROCEDURE escalate_overdue (
        p_user_id  IN app_users.user_id%TYPE,
        p_as_of    IN DATE DEFAULT SYSDATE
    ) IS
        TYPE t_id_tab IS TABLE OF jam_alerts.alert_id%TYPE;
        l_ids    t_id_tab;
        l_limit  DATE;
    BEGIN
        pkg_security.check_access(p_user_id, 'ESCALATE_ALERTS');

        -- Rule R5: NEW alerts older than c_escalate_hours are escalated
        l_limit := NVL(p_as_of, SYSDATE) - pkg_rules.c_escalate_hours / 24;

        UPDATE jam_alerts
        SET    status = 'ESCALATED',
               escalated_at = NVL(p_as_of, SYSDATE)
        WHERE  status = 'NEW'
        AND    created_at <= l_limit
        RETURNING alert_id BULK COLLECT INTO l_ids;

        DBMS_OUTPUT.PUT_LINE(l_ids.COUNT || ' alert(s) not acknowledged within '
                             || pkg_rules.c_escalate_hours || ' hours were escalated (rule R5).');
        FOR i IN 1 .. l_ids.COUNT LOOP
            DBMS_OUTPUT.PUT_LINE('  alert #' || l_ids(i));
        END LOOP;
    END escalate_overdue;

END pkg_alerts;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

    -- Private: the method name must be one of the two we compare.
    PROCEDURE check_method (p_method IN VARCHAR2) IS
    BEGIN
        IF p_method IS NULL OR p_method NOT IN ('LAST_WEEK', 'REGRESSION') THEN
            RAISE_APPLICATION_ERROR(-20043,
                'Unknown forecast method ' || p_method || '. Use LAST_WEEK or REGRESSION.');
        END IF;
    END check_method;


    -- Private: the road must exist.
    PROCEDURE check_road (p_road_id IN roads.road_id%TYPE) IS
        l_count  NUMBER;
    BEGIN
        SELECT COUNT(*) INTO l_count FROM roads WHERE road_id = p_road_id;
        IF l_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20043, 'Road ' || p_road_id || ' does not exist.');
        END IF;
    END check_road;


    FUNCTION traffic_level (p_volume IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_volume IS NULL THEN
            RETURN NULL;
        ELSIF p_volume >= pkg_rules.c_jam_threshold THEN
            RETURN 'JAM';
        ELSIF p_volume >= pkg_rules.c_heavy_threshold THEN
            RETURN 'HEAVY';
        ELSIF p_volume >= pkg_rules.c_moderate_threshold THEN
            RETURN 'MODERATE';
        END IF;
        RETURN 'LIGHT';
    END traffic_level;


    FUNCTION active_method (p_road_id IN roads.road_id%TYPE) RETURN VARCHAR2 IS
        -- Latest evaluation of each method, best (lowest error) first
        CURSOR c_best IS
            SELECT method
            FROM  (SELECT method, mae,
                          ROW_NUMBER() OVER (PARTITION BY method
                                             ORDER BY evaluated_at DESC, evaluation_id DESC) AS rn
                   FROM   forecast_evaluations
                   WHERE  road_id = p_road_id)
            WHERE  rn = 1
            ORDER  BY mae;
        l_method  VARCHAR2(20);
    BEGIN
        OPEN c_best;
        FETCH c_best INTO l_method;
        CLOSE c_best;
        RETURN NVL(l_method, 'LAST_WEEK');
    END active_method;


    FUNCTION first_jam_hour (
        p_road_id  IN roads.road_id%TYPE,
        p_from     IN DATE,
        p_to       IN DATE
    ) RETURN DATE IS
        l_method     VARCHAR2(20) := active_method(p_road_id);
        l_threshold  NUMBER       := pkg_rules.c_jam_threshold;
        l_hour       DATE;
    BEGIN
        -- Compares the VOLUME with the current threshold (not the stored
        -- level), so changing c_jam_threshold takes effect at once.
        SELECT MIN(forecast_hour)
        INTO   l_hour
        FROM   traffic_forecasts
        WHERE  road_id = p_road_id
        AND    method  = l_method
        AND    predicted_volume >= l_threshold
        AND    forecast_hour >= p_from
        AND    forecast_hour <  p_to;
        RETURN l_hour;
    END first_jam_hour;


    FUNCTION alert_message (
        p_road_id  IN roads.road_id%TYPE,
        p_hour     IN DATE,
        p_volume   IN NUMBER,
        p_method   IN VARCHAR2
    ) RETURN VARCHAR2 IS
        l_road  VARCHAR2(80);
    BEGIN
        SELECT road_name || ' ' || direction INTO l_road FROM roads WHERE road_id = p_road_id;
        RETURN 'Jam expected on ' || l_road || ' at '
               || TO_CHAR(p_hour, 'DY DD-MON-YYYY HH24:MI', 'NLS_DATE_LANGUAGE=ENGLISH')
               || ': ' || p_volume || ' vehicles/hour (' || p_method || ').';
    END alert_message;


    PROCEDURE evaluate_last_week (
        p_user_id    IN app_users.user_id%TYPE,
        p_road_id    IN roads.road_id%TYPE,
        p_test_from  IN DATE,
        p_test_to    IN DATE
    ) IS
        l_hours  NUMBER;
        l_mae    NUMBER;
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        check_road(p_road_id);

        -- Prediction for each test hour = the volume 7 days earlier.
        -- Error = average distance between prediction and real volume.
        SELECT COUNT(*), ROUND(AVG(ABS(t.traffic_volume - p.traffic_volume)), 2)
        INTO   l_hours, l_mae
        FROM   traffic_hours t
               JOIN traffic_hours p
                 ON  p.road_id = t.road_id
                 AND p.hour_ts = t.hour_ts - 7
        WHERE  t.road_id = p_road_id
        AND    t.hour_ts >= TRUNC(p_test_from)
        AND    t.hour_ts <  TRUNC(p_test_to) + 1;

        IF l_hours = 0 THEN
            RAISE_APPLICATION_ERROR(-20043,
                'No traffic data in the test period, so LAST_WEEK cannot be evaluated.');
        END IF;

        save_evaluation(p_user_id, p_road_id, 'LAST_WEEK', TRUNC(p_test_from),
                        TRUNC(p_test_to), l_hours, l_mae);

        DBMS_OUTPUT.PUT_LINE('LAST_WEEK error on ' || l_hours || ' test hours: '
                             || l_mae || ' vehicles/hour on average.');
    END evaluate_last_week;


    PROCEDURE generate_last_week (
        p_user_id  IN app_users.user_id%TYPE,
        p_road_id  IN roads.road_id%TYPE,
        p_from     IN DATE,
        p_days     IN NUMBER DEFAULT 7
    ) IS
        TYPE t_num_tab  IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
        TYPE t_date_tab IS TABLE OF DATE   INDEX BY PLS_INTEGER;
        l_hours    t_date_tab;
        l_volumes  t_num_tab;
        l_from     DATE := TRUNC(p_from, 'HH');
        l_hour     DATE;
        l_volume   NUMBER;
        l_skipped  NUMBER := 0;
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        check_road(p_road_id);

        IF p_days IS NULL OR p_days < 1 OR p_days > pkg_rules.c_max_forecast_days THEN
            RAISE_APPLICATION_ERROR(-20043,
                'Days must be between 1 and ' || pkg_rules.c_max_forecast_days || '.');
        END IF;

        clear_forecasts(p_user_id, p_road_id, 'LAST_WEEK', l_from, l_from + p_days);

        FOR i IN 0 .. p_days * 24 - 1 LOOP
            l_hour := l_from + i / 24;

            -- Same hour last week; if that hour is missing, the average
            -- of the same weekday and hour over the 4 weeks before.
            SELECT AVG(traffic_volume) INTO l_volume
            FROM   traffic_hours
            WHERE  road_id = p_road_id
            AND    hour_ts = l_hour - 7;

            IF l_volume IS NULL THEN
                SELECT ROUND(AVG(traffic_volume)) INTO l_volume
                FROM   traffic_hours
                WHERE  road_id = p_road_id
                AND    hour_ts IN (l_hour - 7, l_hour - 14, l_hour - 21, l_hour - 28);
            END IF;

            IF l_volume IS NULL THEN
                l_skipped := l_skipped + 1;
            ELSE
                l_hours(l_hours.COUNT + 1)     := l_hour;
                l_volumes(l_volumes.COUNT + 1) := l_volume;
            END IF;
        END LOOP;

        -- One bulk insert; triggers fill the level and create jam alerts
        FORALL j IN 1 .. l_hours.COUNT
            INSERT INTO traffic_forecasts (road_id, forecast_hour, method, predicted_volume, created_by)
            VALUES (p_road_id, l_hours(j), 'LAST_WEEK', l_volumes(j), p_user_id);

        DBMS_OUTPUT.PUT_LINE('LAST_WEEK: ' || l_hours.COUNT || ' hourly forecasts saved from '
                             || TO_CHAR(l_from, 'DD-MON-YYYY') || ' (' || l_skipped
                             || ' hours skipped: no history).');
    END generate_last_week;


    PROCEDURE clear_forecasts (
        p_user_id  IN app_users.user_id%TYPE,
        p_road_id  IN roads.road_id%TYPE,
        p_method   IN VARCHAR2,
        p_from     IN DATE,
        p_to       IN DATE
    ) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        check_method(p_method);

        -- Alerts point to forecasts, so they go first
        DELETE FROM jam_alerts
        WHERE  forecast_id IN (SELECT forecast_id FROM traffic_forecasts
                               WHERE  road_id = p_road_id AND method = p_method
                               AND    forecast_hour >= p_from AND forecast_hour < p_to);

        DELETE FROM traffic_forecasts
        WHERE  road_id = p_road_id AND method = p_method
        AND    forecast_hour >= p_from AND forecast_hour < p_to;
    END clear_forecasts;


    PROCEDURE save_forecast (
        p_user_id  IN app_users.user_id%TYPE,
        p_road_id  IN roads.road_id%TYPE,
        p_hour     IN DATE,
        p_method   IN VARCHAR2,
        p_volume   IN NUMBER
    ) IS
        l_hour  DATE := TRUNC(p_hour, 'HH');
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        check_method(p_method);
        check_road(p_road_id);

        IF p_volume IS NULL OR p_volume < 0 THEN
            RAISE_APPLICATION_ERROR(-20043, 'A forecast volume cannot be empty or negative.');
        END IF;

        clear_forecasts(p_user_id, p_road_id, p_method, l_hour, l_hour + 1/24);

        INSERT INTO traffic_forecasts (road_id, forecast_hour, method, predicted_volume, created_by)
        VALUES (p_road_id, l_hour, p_method, ROUND(p_volume), p_user_id);
    END save_forecast;


    PROCEDURE save_evaluation (
        p_user_id     IN app_users.user_id%TYPE,
        p_road_id     IN roads.road_id%TYPE,
        p_method      IN VARCHAR2,
        p_test_from   IN DATE,
        p_test_to     IN DATE,
        p_test_hours  IN NUMBER,
        p_mae         IN NUMBER
    ) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        check_method(p_method);
        check_road(p_road_id);

        INSERT INTO forecast_evaluations (road_id, method, test_from, test_to, test_hours, mae)
        VALUES (p_road_id, p_method, p_test_from, p_test_to, p_test_hours, ROUND(p_mae, 2));
    END save_evaluation;


    PROCEDURE rebuild_alerts (
        p_user_id  IN app_users.user_id%TYPE,
        p_road_id  IN roads.road_id%TYPE
    ) IS
        l_method     VARCHAR2(20);
        l_threshold  NUMBER := pkg_rules.c_jam_threshold;
        l_removed    NUMBER;
        l_added      NUMBER;
    BEGIN
        pkg_security.check_access(p_user_id, 'GENERATE_FORECAST');
        l_method := active_method(p_road_id);

        DELETE FROM jam_alerts
        WHERE  status = 'NEW'
        AND    forecast_id IN (SELECT forecast_id FROM traffic_forecasts
                               WHERE  road_id = p_road_id AND method <> l_method);
        l_removed := SQL%ROWCOUNT;

        INSERT INTO jam_alerts (forecast_id, message)
        SELECT f.forecast_id,
               pkg_forecast.alert_message(f.road_id, f.forecast_hour, f.predicted_volume, f.method)
        FROM   traffic_forecasts f
        WHERE  f.road_id = p_road_id
        AND    f.method  = l_method
        AND    f.predicted_volume >= l_threshold
        AND    NOT EXISTS (SELECT 1 FROM jam_alerts a WHERE a.forecast_id = f.forecast_id);
        l_added := SQL%ROWCOUNT;

        DBMS_OUTPUT.PUT_LINE('Alerts now follow ' || l_method || ': ' || l_added
                             || ' added, ' || l_removed || ' removed.');
    END rebuild_alerts;


    PROCEDURE print_comparison (
        p_user_id  IN app_users.user_id%TYPE,
        p_road_id  IN roads.road_id%TYPE
    ) IS
        CURSOR c_latest IS
            SELECT method, test_from, test_to, test_hours, mae
            FROM  (SELECT e.*, ROW_NUMBER() OVER (PARTITION BY method
                                                  ORDER BY evaluated_at DESC, evaluation_id DESC) AS rn
                   FROM   forecast_evaluations e
                   WHERE  road_id = p_road_id)
            WHERE  rn = 1
            ORDER  BY mae;
        l_used  VARCHAR2(20);
    BEGIN
        pkg_security.check_access(p_user_id, 'VIEW_TRAFFIC');
        l_used := active_method(p_road_id);

        DBMS_OUTPUT.PUT_LINE(RPAD('METHOD', 14) || RPAD('TEST PERIOD', 26)
                             || LPAD('HOURS', 7) || LPAD('AVG ERROR', 12) || '  USED');
        DBMS_OUTPUT.PUT_LINE(RPAD('-', 64, '-'));
        FOR r IN c_latest LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.method, 14)
                || RPAD(TO_CHAR(r.test_from, 'DD-MON-YYYY') || ' to ' || TO_CHAR(r.test_to, 'DD-MON-YYYY'), 26)
                || LPAD(r.test_hours, 7) || LPAD(TO_CHAR(r.mae, 'FM99990.0'), 12)
                || CASE WHEN r.method = l_used THEN '  <== used' END);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('Average error = vehicles/hour between forecast and real traffic.');
    END print_comparison;

END pkg_forecast;
/
