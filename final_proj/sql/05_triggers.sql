CREATE OR REPLACE TRIGGER trg_id_roles
BEFORE INSERT ON roles
FOR EACH ROW
WHEN (NEW.role_id IS NULL)
BEGIN
    :NEW.role_id := seq_roles.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_app_users
BEFORE INSERT ON app_users
FOR EACH ROW
WHEN (NEW.user_id IS NULL)
BEGIN
    :NEW.user_id := seq_app_users.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_roads
BEFORE INSERT ON roads
FOR EACH ROW
WHEN (NEW.road_id IS NULL)
BEGIN
    :NEW.road_id := seq_roads.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_locations
BEFORE INSERT ON locations
FOR EACH ROW
WHEN (NEW.location_id IS NULL)
BEGIN
    :NEW.location_id := seq_locations.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_load_runs
BEFORE INSERT ON load_runs
FOR EACH ROW
WHEN (NEW.load_run_id IS NULL)
BEGIN
    :NEW.load_run_id := seq_load_runs.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_stg_traffic_raw
BEFORE INSERT ON stg_traffic_raw
FOR EACH ROW
WHEN (NEW.stg_id IS NULL)
BEGIN
    :NEW.stg_id := seq_stg_traffic_raw.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_load_rejects
BEFORE INSERT ON load_rejects
FOR EACH ROW
WHEN (NEW.reject_id IS NULL)
BEGIN
    :NEW.reject_id := seq_load_rejects.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_traffic_hours
BEFORE INSERT ON traffic_hours
FOR EACH ROW
WHEN (NEW.hour_id IS NULL)
BEGIN
    :NEW.hour_id := seq_traffic_hours.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_weather_conditions
BEFORE INSERT ON weather_conditions
FOR EACH ROW
WHEN (NEW.condition_id IS NULL)
BEGIN
    :NEW.condition_id := seq_weather_conditions.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_traffic_forecasts
BEFORE INSERT ON traffic_forecasts
FOR EACH ROW
WHEN (NEW.forecast_id IS NULL)
BEGIN
    :NEW.forecast_id := seq_traffic_forecasts.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_forecast_evaluations
BEFORE INSERT ON forecast_evaluations
FOR EACH ROW
WHEN (NEW.evaluation_id IS NULL)
BEGIN
    :NEW.evaluation_id := seq_forecast_evaluations.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_jam_alerts
BEFORE INSERT ON jam_alerts
FOR EACH ROW
WHEN (NEW.alert_id IS NULL)
BEGIN
    :NEW.alert_id := seq_jam_alerts.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_roadwork_permits
BEFORE INSERT ON roadwork_permits
FOR EACH ROW
WHEN (NEW.permit_id IS NULL)
BEGIN
    :NEW.permit_id := seq_roadwork_permits.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_incidents
BEFORE INSERT ON incidents
FOR EACH ROW
WHEN (NEW.incident_id IS NULL)
BEGIN
    :NEW.incident_id := seq_incidents.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_id_audit_log
BEFORE INSERT ON audit_log
FOR EACH ROW
WHEN (NEW.audit_id IS NULL)
BEGIN
    :NEW.audit_id := seq_audit_log.NEXTVAL;
END;
/

CREATE OR REPLACE TRIGGER trg_forecast_level
BEFORE INSERT OR UPDATE OF predicted_volume ON traffic_forecasts
FOR EACH ROW
BEGIN
    :NEW.traffic_level := pkg_forecast.traffic_level(:NEW.predicted_volume);
END;
/


CREATE OR REPLACE TRIGGER trg_jam_alert
AFTER INSERT ON traffic_forecasts
FOR EACH ROW
BEGIN
    IF :NEW.predicted_volume >= pkg_rules.c_jam_threshold
       AND :NEW.method = pkg_forecast.active_method(:NEW.road_id) THEN
        INSERT INTO jam_alerts (forecast_id, message)
        VALUES (:NEW.forecast_id,
                pkg_forecast.alert_message(:NEW.road_id, :NEW.forecast_hour,
                                           :NEW.predicted_volume, :NEW.method));
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_permit_block
BEFORE UPDATE OF status ON roadwork_permits
FOR EACH ROW
WHEN (NEW.status = 'APPROVED' AND OLD.status <> 'APPROVED')
DECLARE
    l_road_id   roads.road_id%TYPE;
    l_jam_hour  DATE;
BEGIN
    SELECT road_id INTO l_road_id
    FROM   locations
    WHERE  location_id = :NEW.location_id;

    l_jam_hour := pkg_forecast.first_jam_hour(l_road_id, :NEW.start_ts, :NEW.end_ts);

    IF l_jam_hour IS NOT NULL THEN
        RAISE_APPLICATION_ERROR(-20021,
            'Permit #' || :NEW.permit_id || ' cannot be approved: '
            || TO_CHAR(l_jam_hour, 'DY DD-MON-YYYY HH24:MI', 'NLS_DATE_LANGUAGE=ENGLISH')
            || ' is a forecast jam hour (rule R1).');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_incident_times
BEFORE INSERT OR UPDATE OF status ON incidents
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        :NEW.status       := 'OPEN';
        :NEW.opened_at    := NVL(:NEW.opened_at, SYSDATE);
        :NEW.closed_by    := NULL;
        :NEW.closed_at    := NULL;
        :NEW.duration_min := NULL;
    ELSIF :OLD.status = 'OPEN' AND :NEW.status = 'CLOSED' THEN
        :NEW.closed_at    := NVL(:NEW.closed_at, SYSDATE);
        :NEW.duration_min := ROUND((:NEW.closed_at - :NEW.opened_at) * 24 * 60);
    ELSIF :OLD.status = 'CLOSED' AND :NEW.status = 'OPEN' THEN
        RAISE_APPLICATION_ERROR(-20031,
            'Incident #' || :OLD.incident_id || ' is closed and cannot be reopened. Log a new one.');
    END IF;
END;
/


CREATE OR REPLACE TRIGGER trg_alert_status
BEFORE UPDATE OF status ON jam_alerts
FOR EACH ROW
BEGIN
    IF :OLD.status = 'ACKNOWLEDGED' AND :NEW.status <> 'ACKNOWLEDGED' THEN
        RAISE_APPLICATION_ERROR(-20033,
            'Alert #' || :OLD.alert_id || ' was already acknowledged and cannot change status.');
    ELSIF :NEW.status = 'ACKNOWLEDGED' THEN
        :NEW.acknowledged_at := NVL(:NEW.acknowledged_at, SYSDATE);
    ELSIF :NEW.status = 'ESCALATED' THEN
        :NEW.escalated_at := NVL(:NEW.escalated_at, SYSDATE);
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_app_users
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
DECLARE
    l_action  VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        l_action := 'INSERT';
    ELSIF DELETING THEN
        l_action := 'DELETE';
    ELSIF :OLD.status = 'ACTIVE' AND :NEW.status = 'INACTIVE' THEN
        l_action := 'DEACTIVATE';
    ELSE
        l_action := 'UPDATE';
    END IF;

    pkg_audit.log_change(l_action, 'APP_USERS', NVL(:NEW.user_id, :OLD.user_id),
        CASE WHEN NOT INSERTING THEN
             'username=' || :OLD.username || '; role_id=' || :OLD.role_id || '; status=' || :OLD.status END,
        CASE WHEN NOT DELETING THEN
             'username=' || :NEW.username || '; role_id=' || :NEW.role_id || '; status=' || :NEW.status END);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_role_permissions
AFTER INSERT OR DELETE ON role_permissions
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        pkg_audit.log_change('INSERT', 'ROLE_PERMISSIONS', :NEW.role_id, NULL,
                             'role_id=' || :NEW.role_id || '; action=' || :NEW.action_code);
    ELSE
        pkg_audit.log_change('DELETE', 'ROLE_PERMISSIONS', :OLD.role_id,
                             'role_id=' || :OLD.role_id || '; action=' || :OLD.action_code, NULL);
    END IF;
END;
/


CREATE OR REPLACE TRIGGER trg_audit_permits
AFTER INSERT OR UPDATE OR DELETE ON roadwork_permits
FOR EACH ROW
DECLARE
    l_action  VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        l_action := 'INSERT';
    ELSIF DELETING THEN
        l_action := 'DELETE';
    ELSIF :NEW.status = 'APPROVED' AND :OLD.status <> 'APPROVED' THEN
        l_action := 'APPROVE';
    ELSIF :NEW.status = 'REJECTED' AND :OLD.status <> 'REJECTED' THEN
        l_action := 'REJECT';
    ELSE
        l_action := 'UPDATE';
    END IF;

    pkg_audit.log_change(l_action, 'ROADWORK_PERMITS', NVL(:NEW.permit_id, :OLD.permit_id),
        CASE WHEN NOT INSERTING THEN 'status=' || :OLD.status END,
        CASE WHEN NOT DELETING THEN
             'status=' || :NEW.status || '; location_id=' || :NEW.location_id
             || '; from=' || TO_CHAR(:NEW.start_ts, 'YYYY-MM-DD HH24:MI')
             || '; to=' || TO_CHAR(:NEW.end_ts, 'YYYY-MM-DD HH24:MI')
             || CASE WHEN :NEW.decision_note IS NOT NULL THEN '; note=' || :NEW.decision_note END END);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_incidents
AFTER INSERT OR UPDATE OR DELETE ON incidents
FOR EACH ROW
DECLARE
    l_action  VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        l_action := 'INSERT';
    ELSIF DELETING THEN
        l_action := 'DELETE';
    ELSIF :NEW.status = 'CLOSED' AND :OLD.status = 'OPEN' THEN
        l_action := 'CLOSE';
    ELSE
        l_action := 'UPDATE';
    END IF;

    pkg_audit.log_change(l_action, 'INCIDENTS', NVL(:NEW.incident_id, :OLD.incident_id),
        CASE WHEN NOT INSERTING THEN 'status=' || :OLD.status END,
        CASE WHEN NOT DELETING THEN
             'status=' || :NEW.status || '; type=' || :NEW.incident_type
             || '; location_id=' || :NEW.location_id
             || CASE WHEN :NEW.duration_min IS NOT NULL THEN '; minutes=' || :NEW.duration_min END END);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_jam_alerts
AFTER INSERT OR UPDATE OR DELETE ON jam_alerts
FOR EACH ROW
DECLARE
    l_action  VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        l_action := 'INSERT';
    ELSIF DELETING THEN
        l_action := 'DELETE';
    ELSIF :NEW.status = 'ACKNOWLEDGED' AND :OLD.status <> 'ACKNOWLEDGED' THEN
        l_action := 'ACKNOWLEDGE';
    ELSIF :NEW.status = 'ESCALATED' AND :OLD.status <> 'ESCALATED' THEN
        l_action := 'ESCALATE';
    ELSE
        l_action := 'UPDATE';
    END IF;

    pkg_audit.log_change(l_action, 'JAM_ALERTS', NVL(:NEW.alert_id, :OLD.alert_id),
        CASE WHEN NOT INSERTING THEN 'status=' || :OLD.status END,
        CASE WHEN NOT DELETING THEN
             'status=' || :NEW.status || '; forecast_id=' || :NEW.forecast_id END);
END;
/
