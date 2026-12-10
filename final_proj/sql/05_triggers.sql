

-- trg_id_roles
CREATE OR REPLACE TRIGGER trg_id_roles
BEFORE INSERT ON roles
FOR EACH ROW
WHEN (NEW.role_id IS NULL)
BEGIN
    :NEW.role_id := seq_roles.NEXTVAL;
END;
/

-- trg_id_app_users
CREATE OR REPLACE TRIGGER trg_id_app_users
BEFORE INSERT ON app_users
FOR EACH ROW
WHEN (NEW.user_id IS NULL)
BEGIN
    :NEW.user_id := seq_app_users.NEXTVAL;
END;
/

-- trg_id_roads
CREATE OR REPLACE TRIGGER trg_id_roads
BEFORE INSERT ON roads
FOR EACH ROW
WHEN (NEW.road_id IS NULL)
BEGIN
    :NEW.road_id := seq_roads.NEXTVAL;
END;
/

-- trg_id_locations
CREATE OR REPLACE TRIGGER trg_id_locations
BEFORE INSERT ON locations
FOR EACH ROW
WHEN (NEW.location_id IS NULL)
BEGIN
    :NEW.location_id := seq_locations.NEXTVAL;
END;
/

-- trg_id_load_runs
CREATE OR REPLACE TRIGGER trg_id_load_runs
BEFORE INSERT ON load_runs
FOR EACH ROW
WHEN (NEW.load_run_id IS NULL)
BEGIN
    :NEW.load_run_id := seq_load_runs.NEXTVAL;
END;
/

-- trg_id_stg_traffic_raw
CREATE OR REPLACE TRIGGER trg_id_stg_traffic_raw
BEFORE INSERT ON stg_traffic_raw
FOR EACH ROW
WHEN (NEW.stg_id IS NULL)
BEGIN
    :NEW.stg_id := seq_stg_traffic_raw.NEXTVAL;
END;
/

-- trg_id_load_rejects
CREATE OR REPLACE TRIGGER trg_id_load_rejects
BEFORE INSERT ON load_rejects
FOR EACH ROW
WHEN (NEW.reject_id IS NULL)
BEGIN
    :NEW.reject_id := seq_load_rejects.NEXTVAL;
END;
/

-- trg_id_traffic_hours
CREATE OR REPLACE TRIGGER trg_id_traffic_hours
BEFORE INSERT ON traffic_hours
FOR EACH ROW
WHEN (NEW.hour_id IS NULL)
BEGIN
    :NEW.hour_id := seq_traffic_hours.NEXTVAL;
END;
/

-- trg_id_weather_conditions
CREATE OR REPLACE TRIGGER trg_id_weather_conditions
BEFORE INSERT ON weather_conditions
FOR EACH ROW
WHEN (NEW.condition_id IS NULL)
BEGIN
    :NEW.condition_id := seq_weather_conditions.NEXTVAL;
END;
/

-- trg_id_traffic_forecasts
CREATE OR REPLACE TRIGGER trg_id_traffic_forecasts
BEFORE INSERT ON traffic_forecasts
FOR EACH ROW
WHEN (NEW.forecast_id IS NULL)
BEGIN
    :NEW.forecast_id := seq_traffic_forecasts.NEXTVAL;
END;
/

-- trg_id_forecast_evaluations
CREATE OR REPLACE TRIGGER trg_id_forecast_evaluations
BEFORE INSERT ON forecast_evaluations
FOR EACH ROW
WHEN (NEW.evaluation_id IS NULL)
BEGIN
    :NEW.evaluation_id := seq_forecast_evaluations.NEXTVAL;
END;
/

-- trg_id_jam_alerts
CREATE OR REPLACE TRIGGER trg_id_jam_alerts
BEFORE INSERT ON jam_alerts
FOR EACH ROW
WHEN (NEW.alert_id IS NULL)
BEGIN
    :NEW.alert_id := seq_jam_alerts.NEXTVAL;
END;
/

-- trg_id_roadwork_permits
CREATE OR REPLACE TRIGGER trg_id_roadwork_permits
BEFORE INSERT ON roadwork_permits
FOR EACH ROW
WHEN (NEW.permit_id IS NULL)
BEGIN
    :NEW.permit_id := seq_roadwork_permits.NEXTVAL;
END;
/

-- trg_id_incidents
CREATE OR REPLACE TRIGGER trg_id_incidents
BEFORE INSERT ON incidents
FOR EACH ROW
WHEN (NEW.incident_id IS NULL)
BEGIN
    :NEW.incident_id := seq_incidents.NEXTVAL;
END;
/

-- trg_id_audit_log
CREATE OR REPLACE TRIGGER trg_id_audit_log
BEFORE INSERT ON audit_log
FOR EACH ROW
WHEN (NEW.audit_id IS NULL)
BEGIN
    :NEW.audit_id := seq_audit_log.NEXTVAL;
END;
/

