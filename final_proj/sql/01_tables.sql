

-- roles
CREATE TABLE roles (
    role_id      NUMBER       ,
    role_name    VARCHAR2(30)  NOT NULL,
    description  VARCHAR2(200),
    CONSTRAINT pk_roles      PRIMARY KEY (role_id),
    CONSTRAINT uq_roles_name UNIQUE (role_name),
    CONSTRAINT ck_roles_name CHECK (role_name IN
        ('ROAD_USER', 'TRAFFIC_OFFICER', 'CITY_PLANNER', 'ADMIN'))
);

-- app_users
CREATE TABLE app_users (
    user_id      NUMBER       ,
    username     VARCHAR2(50)  NOT NULL,
    full_name    VARCHAR2(100) NOT NULL,
    email        VARCHAR2(100),
    role_id      NUMBER        NOT NULL,
    status       VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL,
    created_at   DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_app_users          PRIMARY KEY (user_id),
    CONSTRAINT uq_app_users_username UNIQUE (username),
    CONSTRAINT uq_app_users_email    UNIQUE (email),
    CONSTRAINT fk_app_users_role     FOREIGN KEY (role_id) REFERENCES roles (role_id),
    CONSTRAINT ck_app_users_status   CHECK (status IN ('ACTIVE', 'INACTIVE')),
    CONSTRAINT ck_app_users_email    CHECK (email IS NULL OR email LIKE '%_@_%._%')
);

-- role_permissions
CREATE TABLE role_permissions (
    role_id      NUMBER        NOT NULL,
    action_code  VARCHAR2(40)  NOT NULL,
    CONSTRAINT pk_role_permissions      PRIMARY KEY (role_id, action_code),
    CONSTRAINT fk_role_permissions_role FOREIGN KEY (role_id) REFERENCES roles (role_id),
    CONSTRAINT ck_role_permissions_code CHECK (action_code = UPPER(action_code))
);

-- roads
CREATE TABLE roads (
    road_id      NUMBER       ,
    road_name    VARCHAR2(60)  NOT NULL,
    direction    VARCHAR2(2)   NOT NULL,
    city         VARCHAR2(60),
    CONSTRAINT pk_roads           PRIMARY KEY (road_id),
    CONSTRAINT uq_roads_name_dir  UNIQUE (road_name, direction),
    CONSTRAINT ck_roads_direction CHECK (direction IN ('NB', 'SB', 'EB', 'WB'))
);

-- locations
CREATE TABLE locations (
    location_id    NUMBER       ,
    road_id        NUMBER        NOT NULL,
    location_name  VARCHAR2(100) NOT NULL,
    CONSTRAINT pk_locations      PRIMARY KEY (location_id),
    CONSTRAINT fk_locations_road FOREIGN KEY (road_id) REFERENCES roads (road_id),
    CONSTRAINT uq_locations_name UNIQUE (road_id, location_name)
);

-- holidays
CREATE TABLE holidays (
    holiday_date  DATE          NOT NULL,
    holiday_name  VARCHAR2(60)  NOT NULL,
    CONSTRAINT pk_holidays      PRIMARY KEY (holiday_date),
    CONSTRAINT ck_holidays_date CHECK (holiday_date = TRUNC(holiday_date))
);

-- load_runs
CREATE TABLE load_runs (
    load_run_id    NUMBER       ,
    started_by     NUMBER        NOT NULL,
    started_at     DATE          DEFAULT SYSDATE NOT NULL,
    finished_at    DATE,
    rows_read      NUMBER        DEFAULT 0 NOT NULL,
    rows_loaded    NUMBER        DEFAULT 0 NOT NULL,
    rows_rejected  NUMBER        DEFAULT 0 NOT NULL,
    CONSTRAINT pk_load_runs          PRIMARY KEY (load_run_id),
    CONSTRAINT fk_load_runs_user     FOREIGN KEY (started_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_load_runs_counts   CHECK (rows_read >= 0 AND rows_loaded >= 0 AND rows_rejected >= 0),
    CONSTRAINT ck_load_runs_finished CHECK (finished_at IS NULL OR finished_at >= started_at)
);

-- stg_traffic_raw
CREATE TABLE stg_traffic_raw (
    stg_id               NUMBER       ,
    load_run_id          NUMBER,
    holiday              VARCHAR2(100),
    temp                 VARCHAR2(50),
    rain_1h              VARCHAR2(50),
    snow_1h              VARCHAR2(50),
    clouds_all           VARCHAR2(50),
    weather_main         VARCHAR2(100),
    weather_description  VARCHAR2(200),
    date_time            VARCHAR2(50),
    traffic_volume       VARCHAR2(50),
    CONSTRAINT pk_stg_traffic_raw PRIMARY KEY (stg_id),
    CONSTRAINT fk_stg_traffic_run FOREIGN KEY (load_run_id) REFERENCES load_runs (load_run_id)
);

-- load_rejects
CREATE TABLE load_rejects (
    reject_id            NUMBER       ,
    load_run_id          NUMBER        NOT NULL,
    stg_id               NUMBER        NOT NULL,
    reason_code          VARCHAR2(30)  NOT NULL,
    reason_detail        VARCHAR2(400),
    raw_date_time        VARCHAR2(50),
    raw_temp             VARCHAR2(50),
    raw_rain_1h          VARCHAR2(50),
    raw_traffic_volume   VARCHAR2(50),
    rejected_at          DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_load_rejects        PRIMARY KEY (reject_id),
    CONSTRAINT fk_load_rejects_run    FOREIGN KEY (load_run_id) REFERENCES load_runs (load_run_id),

    CONSTRAINT ck_load_rejects_reason CHECK (reason_code IN
        ('BAD_FORMAT', 'MISSING_VALUE', 'DUPLICATE_ROW',
         'IMPOSSIBLE_TEMP', 'IMPOSSIBLE_RAIN', 'OUTLIER_VOLUME'))
);

-- traffic_hours
CREATE TABLE traffic_hours (
    hour_id         NUMBER       ,
    road_id         NUMBER        NOT NULL,
    hour_ts         DATE          NOT NULL,
    traffic_volume  NUMBER(5)     NOT NULL,
    temp_c          NUMBER(5,2),
    rain_mm         NUMBER(7,2)   DEFAULT 0 NOT NULL,
    snow_mm         NUMBER(6,2)   DEFAULT 0 NOT NULL,
    cloud_pct       NUMBER(3),
    load_run_id     NUMBER,
    CONSTRAINT pk_traffic_hours        PRIMARY KEY (hour_id),
    CONSTRAINT fk_traffic_hours_road   FOREIGN KEY (road_id) REFERENCES roads (road_id),
    CONSTRAINT fk_traffic_hours_run    FOREIGN KEY (load_run_id) REFERENCES load_runs (load_run_id),
    CONSTRAINT uq_traffic_hours_hour   UNIQUE (road_id, hour_ts),
    CONSTRAINT ck_traffic_hours_ts     CHECK (hour_ts = TRUNC(hour_ts, 'HH')),
    CONSTRAINT ck_traffic_hours_volume CHECK (traffic_volume BETWEEN 1 AND 8000),
    CONSTRAINT ck_traffic_hours_temp   CHECK (temp_c IS NULL OR temp_c BETWEEN -60 AND 60),
    CONSTRAINT ck_traffic_hours_rain   CHECK (rain_mm BETWEEN 0 AND 1000),
    CONSTRAINT ck_traffic_hours_snow   CHECK (snow_mm >= 0),
    CONSTRAINT ck_traffic_hours_cloud  CHECK (cloud_pct IS NULL OR cloud_pct BETWEEN 0 AND 100)
);

-- weather_conditions
CREATE TABLE weather_conditions (
    condition_id         NUMBER       ,
    hour_id              NUMBER        NOT NULL,
    weather_main         VARCHAR2(30)  NOT NULL,
    weather_description  VARCHAR2(60)  NOT NULL,
    CONSTRAINT pk_weather_conditions      PRIMARY KEY (condition_id),
    CONSTRAINT fk_weather_conditions_hour FOREIGN KEY (hour_id) REFERENCES traffic_hours (hour_id),
    CONSTRAINT uq_weather_conditions      UNIQUE (hour_id, weather_description)
);

-- traffic_forecasts
CREATE TABLE traffic_forecasts (
    forecast_id       NUMBER       ,
    road_id           NUMBER        NOT NULL,
    forecast_hour     DATE          NOT NULL,
    method            VARCHAR2(20)  NOT NULL,
    predicted_volume  NUMBER(5)     NOT NULL,
    traffic_level     VARCHAR2(10),
    created_by        NUMBER        NOT NULL,
    created_at        DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_traffic_forecasts        PRIMARY KEY (forecast_id),
    CONSTRAINT fk_traffic_forecasts_road   FOREIGN KEY (road_id) REFERENCES roads (road_id),
    CONSTRAINT fk_traffic_forecasts_user   FOREIGN KEY (created_by) REFERENCES app_users (user_id),
    CONSTRAINT uq_traffic_forecasts        UNIQUE (road_id, forecast_hour, method),
    CONSTRAINT ck_traffic_forecasts_method CHECK (method IN ('LAST_WEEK', 'REGRESSION')),
    CONSTRAINT ck_traffic_forecasts_volume CHECK (predicted_volume >= 0),
    CONSTRAINT ck_traffic_forecasts_level  CHECK (traffic_level IS NULL OR traffic_level IN
        ('LIGHT', 'MODERATE', 'HEAVY', 'JAM')),
    CONSTRAINT ck_traffic_forecasts_hour   CHECK (forecast_hour = TRUNC(forecast_hour, 'HH'))
);

-- forecast_evaluations
CREATE TABLE forecast_evaluations (
    evaluation_id   NUMBER       ,
    road_id         NUMBER        NOT NULL,
    method          VARCHAR2(20)  NOT NULL,
    test_from       DATE          NOT NULL,
    test_to         DATE          NOT NULL,
    test_hours      NUMBER        NOT NULL,
    mae             NUMBER(8,2)   NOT NULL,
    evaluated_at    DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_forecast_evaluations      PRIMARY KEY (evaluation_id),
    CONSTRAINT fk_forecast_eval_road        FOREIGN KEY (road_id) REFERENCES roads (road_id),
    CONSTRAINT ck_forecast_eval_method      CHECK (method IN ('LAST_WEEK', 'REGRESSION')),
    CONSTRAINT ck_forecast_eval_dates       CHECK (test_to > test_from),
    CONSTRAINT ck_forecast_eval_values      CHECK (test_hours > 0 AND mae >= 0)
);

-- jam_alerts
CREATE TABLE jam_alerts (
    alert_id          NUMBER       ,
    forecast_id       NUMBER        NOT NULL,
    status            VARCHAR2(15)  DEFAULT 'NEW' NOT NULL,
    message           VARCHAR2(300) NOT NULL,
    created_at        DATE          DEFAULT SYSDATE NOT NULL,
    acknowledged_by   NUMBER,
    acknowledged_at   DATE,
    escalated_at      DATE,
    CONSTRAINT pk_jam_alerts          PRIMARY KEY (alert_id),
    CONSTRAINT fk_jam_alerts_forecast FOREIGN KEY (forecast_id) REFERENCES traffic_forecasts (forecast_id),
    CONSTRAINT fk_jam_alerts_ack_user FOREIGN KEY (acknowledged_by) REFERENCES app_users (user_id),
    CONSTRAINT uq_jam_alerts_forecast UNIQUE (forecast_id),
    CONSTRAINT ck_jam_alerts_status   CHECK (status IN ('NEW', 'ACKNOWLEDGED', 'ESCALATED')),

    CONSTRAINT ck_jam_alerts_ack      CHECK (
        (status = 'ACKNOWLEDGED' AND acknowledged_by IS NOT NULL AND acknowledged_at IS NOT NULL)
        OR status <> 'ACKNOWLEDGED')
);

-- roadwork_permits
CREATE TABLE roadwork_permits (
    permit_id       NUMBER       ,
    location_id     NUMBER        NOT NULL,
    requested_by    NUMBER        NOT NULL,
    start_ts        DATE          NOT NULL,
    end_ts          DATE          NOT NULL,
    reason          VARCHAR2(300) NOT NULL,
    status          VARCHAR2(12)  DEFAULT 'REQUESTED' NOT NULL,
    requested_at    DATE          DEFAULT SYSDATE NOT NULL,
    decided_by      NUMBER,
    decided_at      DATE,
    decision_note   VARCHAR2(300),
    CONSTRAINT pk_roadwork_permits          PRIMARY KEY (permit_id),
    CONSTRAINT fk_roadwork_permits_location FOREIGN KEY (location_id) REFERENCES locations (location_id),
    CONSTRAINT fk_roadwork_permits_req_user FOREIGN KEY (requested_by) REFERENCES app_users (user_id),
    CONSTRAINT fk_roadwork_permits_dec_user FOREIGN KEY (decided_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_roadwork_permits_status   CHECK (status IN ('REQUESTED', 'APPROVED', 'REJECTED', 'CANCELLED')),
    CONSTRAINT ck_roadwork_permits_period   CHECK (end_ts > start_ts),
    CONSTRAINT ck_roadwork_permits_hours    CHECK (start_ts = TRUNC(start_ts, 'HH') AND end_ts = TRUNC(end_ts, 'HH')),
    CONSTRAINT ck_roadwork_permits_self     CHECK (decided_by IS NULL OR decided_by <> requested_by),

    CONSTRAINT ck_roadwork_permits_decision CHECK (
        (status IN ('APPROVED', 'REJECTED') AND decided_by IS NOT NULL AND decided_at IS NOT NULL)
        OR status IN ('REQUESTED', 'CANCELLED'))
);

-- incidents
CREATE TABLE incidents (
    incident_id     NUMBER       ,
    location_id     NUMBER        NOT NULL,
    incident_type   VARCHAR2(20)  NOT NULL,
    description     VARCHAR2(300),
    status          VARCHAR2(10)  DEFAULT 'OPEN' NOT NULL,
    opened_by       NUMBER        NOT NULL,
    opened_at       DATE          DEFAULT SYSDATE NOT NULL,
    closed_by       NUMBER,
    closed_at       DATE,
    duration_min    NUMBER,
    CONSTRAINT pk_incidents           PRIMARY KEY (incident_id),
    CONSTRAINT fk_incidents_location  FOREIGN KEY (location_id) REFERENCES locations (location_id),
    CONSTRAINT fk_incidents_opened_by FOREIGN KEY (opened_by) REFERENCES app_users (user_id),
    CONSTRAINT fk_incidents_closed_by FOREIGN KEY (closed_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_incidents_type      CHECK (incident_type IN
        ('CRASH', 'BREAKDOWN', 'DEBRIS', 'FLOODING', 'OTHER')),
    CONSTRAINT ck_incidents_status    CHECK (status IN ('OPEN', 'CLOSED')),
    CONSTRAINT ck_incidents_closed    CHECK (
        (status = 'CLOSED' AND closed_by IS NOT NULL AND closed_at IS NOT NULL AND closed_at >= opened_at)
        OR (status = 'OPEN' AND closed_at IS NULL))
);

-- audit_log
CREATE TABLE audit_log (
    audit_id      NUMBER       ,
    app_user_id   NUMBER,
    db_user       VARCHAR2(128) DEFAULT USER NOT NULL,
    action        VARCHAR2(20)  NOT NULL,
    table_name    VARCHAR2(40)  NOT NULL,
    record_id     NUMBER,
    old_value     VARCHAR2(4000),
    new_value     VARCHAR2(4000),
    changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_audit_log        PRIMARY KEY (audit_id),
    CONSTRAINT ck_audit_log_action CHECK (action IN
        ('INSERT', 'UPDATE', 'DELETE', 'APPROVE', 'REJECT', 'DEACTIVATE',
         'ACKNOWLEDGE', 'ESCALATE', 'CLOSE', 'LOAD'))
);

-- ix_app_users_role
CREATE INDEX ix_app_users_role        ON app_users (role_id);
-- ix_locations_road
CREATE INDEX ix_locations_road        ON locations (road_id);
-- ix_weather_hour
CREATE INDEX ix_weather_hour          ON weather_conditions (hour_id);
-- ix_forecasts_hour
CREATE INDEX ix_forecasts_hour        ON traffic_forecasts (forecast_hour);
-- ix_permits_location
CREATE INDEX ix_permits_location      ON roadwork_permits (location_id, start_ts);
-- ix_incidents_location
CREATE INDEX ix_incidents_location    ON incidents (location_id, status);
-- ix_load_rejects_run
CREATE INDEX ix_load_rejects_run      ON load_rejects (load_run_id, reason_code);
-- ix_audit_log_table
CREATE INDEX ix_audit_log_table       ON audit_log (table_name, record_id);
