-- These triggers are the database-side access checks and automatic actions.
-- Direct SQL Developer DML is subject to the same role checks as package calls.

CREATE OR REPLACE TRIGGER trg_app_user_guard
BEFORE INSERT OR UPDATE OR DELETE ON app_users
BEGIN
  IF NVL(SYS_CONTEXT('CYBER_CTX','BOOTSTRAP'),'N')<>'Y' THEN
    IF DELETING THEN
      cyber_security_pkg.require_role('SYSTEM_ADMIN');
      RAISE_APPLICATION_ERROR(-20052,'Application accounts cannot be deleted. Deactivate the account to preserve its history.');
    ELSIF UPDATING AND UPDATING('LAST_LOGIN_AT') AND NOT UPDATING('ACTIVE_FLAG')
       AND NOT UPDATING('PASSWORD_HASH') AND NOT UPDATING('PASSWORD_SALT')
       AND NOT UPDATING('USERNAME') THEN
      NULL; -- row trigger below limits this to the active user's own row
    ELSE
      cyber_security_pkg.require_role('SYSTEM_ADMIN');
      IF NVL(SYS_CONTEXT('CYBER_CTX','APP_USER_WRITE'),'N')<>'Y' THEN
        RAISE_APPLICATION_ERROR(-20053,'Create or update application accounts through CYBER_SECURITY_PKG.');
      END IF;
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_app_user_row_guard
BEFORE UPDATE ON app_users
FOR EACH ROW
DECLARE
  l_actor NUMBER;
BEGIN
  IF UPDATING('LAST_LOGIN_AT') AND NOT UPDATING('ACTIVE_FLAG')
     AND NOT UPDATING('PASSWORD_HASH') AND NOT UPDATING('PASSWORD_SALT')
     AND NOT UPDATING('USERNAME') THEN
    IF SYS_CONTEXT('CYBER_CTX','ACTOR_ID') IS NULL THEN
      RAISE_APPLICATION_ERROR(-20041,'Please log in before updating account activity.');
    END IF;
    l_actor := TO_NUMBER(SYS_CONTEXT('CYBER_CTX','ACTOR_ID'));
    IF :NEW.user_id<>l_actor OR :NEW.active_flag<>'Y' THEN
      RAISE_APPLICATION_ERROR(-20042,'Only the active signed-in account may update its own last-login time.');
    END IF;
  END IF;
  IF UPDATING('ACTIVE_FLAG') AND :NEW.active_flag='N' AND
     SYS_CONTEXT('CYBER_CTX','ACTOR_ID')=TO_CHAR(:OLD.user_id) THEN
    RAISE_APPLICATION_ERROR(-20051,'You cannot deactivate your own signed-in account. Ask another System Administrator.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_app_roles_guard
BEFORE INSERT OR UPDATE OR DELETE ON app_roles
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
END;
/

CREATE OR REPLACE TRIGGER trg_app_roles_audit
AFTER INSERT OR UPDATE OR DELETE ON app_roles
FOR EACH ROW
DECLARE
  l_role_code VARCHAR2(30);
  l_action VARCHAR2(60);
BEGIN
  IF DELETING THEN l_role_code := :OLD.role_code; l_action := 'DELETE_ROLE_CATALOG';
  ELSIF INSERTING THEN l_role_code := :NEW.role_code; l_action := 'CREATE_ROLE_CATALOG';
  ELSE l_role_code := :NEW.role_code; l_action := 'UPDATE_ROLE_CATALOG';
  END IF;
  INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
  VALUES (cyber_security_pkg.current_user_id,l_action,'APP_ROLE',l_role_code,'Application role catalog changed.');
END;
/

CREATE OR REPLACE TRIGGER trg_user_role_guard
BEFORE INSERT OR UPDATE OR DELETE ON user_role_assignments
BEGIN
  IF NVL(SYS_CONTEXT('CYBER_CTX','BOOTSTRAP'),'N')<>'Y' THEN
    cyber_security_pkg.require_role('SYSTEM_ADMIN');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_user_role_audit
AFTER INSERT OR UPDATE OR DELETE ON user_role_assignments
FOR EACH ROW
DECLARE
  l_actor NUMBER;
  l_user_id NUMBER;
  l_role_id NUMBER;
  l_action VARCHAR2(60);
BEGIN
  IF SYS_CONTEXT('CYBER_CTX','BOOTSTRAP')='Y' THEN
    l_actor := NVL(:NEW.granted_by,:NEW.user_id);
  ELSE
    l_actor := cyber_security_pkg.current_user_id;
  END IF;
  IF DELETING THEN
    l_user_id := :OLD.user_id; l_role_id := :OLD.role_id; l_action := 'REVOKE_ROLE';
  ELSE
    l_user_id := :NEW.user_id; l_role_id := :NEW.role_id;
    l_action := CASE WHEN INSERTING THEN 'ASSIGN_ROLE' ELSE 'UPDATE_ROLE_ASSIGNMENT' END;
  END IF;
  INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
  VALUES (l_actor,l_action,'USER_ROLE',TO_CHAR(l_user_id),'role_id='||l_role_id||'; user_id='||l_user_id);
END;
/

CREATE OR REPLACE TRIGGER trg_hosts_guard
BEFORE INSERT OR UPDATE OR DELETE ON monitored_hosts
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','IT_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_countries_guard
BEFORE INSERT OR UPDATE OR DELETE ON countries
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_source_ip_guard
BEFORE INSERT OR UPDATE OR DELETE ON source_ips
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_status_reference_guard
BEFORE INSERT OR UPDATE OR DELETE ON incident_statuses
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
END;
/

CREATE OR REPLACE TRIGGER trg_protocol_reference_guard
BEFORE INSERT OR UPDATE OR DELETE ON network_protocols
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
END;
/

CREATE OR REPLACE TRIGGER trg_type_reference_guard
BEFORE INSERT OR UPDATE OR DELETE ON attack_types
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_severity_reference_guard
BEFORE INSERT OR UPDATE OR DELETE ON severity_levels
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
END;
/

CREATE OR REPLACE TRIGGER trg_incident_biu
BEFORE INSERT OR UPDATE ON incidents
FOR EACH ROW
DECLARE
  l_protocol network_protocols.protocol_code%TYPE;
  l_status incident_statuses.status_code%TYPE;
  l_severity_id severity_levels.severity_id%TYPE;
  l_default_status_id incident_statuses.status_id%TYPE;
  l_old_status incident_statuses.status_code%TYPE;
  l_new_status incident_statuses.status_code%TYPE;
BEGIN
  IF INSERTING THEN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DATA_IMPORTER');
    IF :NEW.event_time IS NULL OR :NEW.host_id IS NULL OR :NEW.protocol_id IS NULL OR :NEW.attack_type_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20071,'Event time, monitored host, protocol, and event type are required.');
    END IF;
    SELECT protocol_code INTO l_protocol FROM network_protocols WHERE protocol_id=:NEW.protocol_id;
    SELECT severity_id INTO l_severity_id FROM severity_levels
     WHERE severity_code=cyber_incident_pkg.severity_for_event(l_protocol,:NEW.destination_port);
    :NEW.severity_id := l_severity_id;
    IF :NEW.status_id IS NULL THEN
      SELECT status_id INTO l_default_status_id FROM incident_statuses WHERE status_code='NEW';
      :NEW.status_id := l_default_status_id;
    END IF;
    :NEW.created_by := cyber_security_pkg.current_user_id;
    :NEW.imported_at := COALESCE(:NEW.imported_at,SYSTIMESTAMP);
    :NEW.resolved_at := NULL;
  ELSE
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    IF NVL(:NEW.event_time,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD'))<>NVL(:OLD.event_time,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD')) OR
       NVL(:NEW.batch_id,-1)<>NVL(:OLD.batch_id,-1) OR NVL(:NEW.source_stg_row_id,-1)<>NVL(:OLD.source_stg_row_id,-1) OR
       NVL(:NEW.host_id,-1)<>NVL(:OLD.host_id,-1) OR NVL(:NEW.source_ip_id,-1)<>NVL(:OLD.source_ip_id,-1) OR
       NVL(:NEW.source_ip_numeric,-1)<>NVL(:OLD.source_ip_numeric,-1) OR
       NVL(:NEW.protocol_id,-1)<>NVL(:OLD.protocol_id,-1) OR NVL(:NEW.attack_type_id,-1)<>NVL(:OLD.attack_type_id,-1) OR
       NVL(:NEW.source_port,-1)<>NVL(:OLD.source_port,-1) OR NVL(:NEW.destination_port,-1)<>NVL(:OLD.destination_port,-1) OR
       NVL(:NEW.country_id,-1)<>NVL(:OLD.country_id,-1) OR NVL(:NEW.event_fingerprint,'-')<>NVL(:OLD.event_fingerprint,'-') OR
       NVL(:NEW.severity_id,-1)<>NVL(:OLD.severity_id,-1) OR
       NVL(:NEW.source_locale,'-')<>NVL(:OLD.source_locale,'-') OR NVL(:NEW.locale_code,'-')<>NVL(:OLD.locale_code,'-') OR
       NVL(:NEW.postal_code,'-')<>NVL(:OLD.postal_code,'-') OR
       NVL(:NEW.source_latitude,-999)<>NVL(:OLD.source_latitude,-999) OR
       NVL(:NEW.source_longitude,-999)<>NVL(:OLD.source_longitude,-999) OR
       NVL(:NEW.potential_duplicate_flag,'-')<>NVL(:OLD.potential_duplicate_flag,'-') OR
       NVL(:NEW.cleaning_note,'-')<>NVL(:OLD.cleaning_note,'-') OR
       NVL(:NEW.imported_at,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD'))<>NVL(:OLD.imported_at,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD')) OR
       NVL(:NEW.created_by,-1)<>NVL(:OLD.created_by,-1) THEN
      RAISE_APPLICATION_ERROR(-20077,'Source event fields and calculated severity are immutable. Add an investigation note for corrections.');
    END IF;
    IF UPDATING('STATUS_ID') AND NVL(:NEW.status_id,-1) <> NVL(:OLD.status_id,-1) THEN
      IF SYS_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON') IS NULL THEN
        RAISE_APPLICATION_ERROR(-20072,'Change incident status through CYBER_INCIDENT_PKG.CHANGE_STATUS and provide a reason.');
      END IF;
      SELECT status_code INTO l_old_status FROM incident_statuses WHERE status_id=:OLD.status_id;
      SELECT status_code INTO l_new_status FROM incident_statuses WHERE status_id=:NEW.status_id;
      IF (l_old_status='NEW' AND l_new_status<>'INVESTIGATING') OR
         (l_old_status='INVESTIGATING' AND l_new_status<>'RESOLVED') OR
         (l_old_status='RESOLVED' AND l_new_status NOT IN ('CLOSED','INVESTIGATING')) OR
         l_old_status='CLOSED' THEN
        RAISE_APPLICATION_ERROR(-20063,'Status transition '||l_old_status||' -> '||l_new_status||' is not allowed.');
      END IF;
      IF l_old_status='RESOLVED' AND l_new_status='INVESTIGATING' THEN
        cyber_security_pkg.require_any_role('SYSTEM_ADMIN','IT_ADMIN');
      END IF;
      IF l_new_status IN ('RESOLVED','CLOSED') THEN
        :NEW.resolved_at := SYSTIMESTAMP;
      ELSE
        :NEW.resolved_at := NULL;
      END IF;
    ELSIF NVL(:NEW.resolved_at,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD')) <>
          NVL(:OLD.resolved_at,TO_TIMESTAMP('1900-01-01','YYYY-MM-DD')) THEN
      RAISE_APPLICATION_ERROR(-20077,'Resolution time is set automatically when status changes.');
    END IF;
    :NEW.created_by := :OLD.created_by;
    :NEW.imported_at := :OLD.imported_at;
  END IF;
END;
/

-- Automatic action 1: classify severity from the destination service/port rule.
-- Implemented in TRG_INCIDENT_BIU so it also applies to direct SQL inserts.

-- Automatic action 2: maintain per-host daily totals as events arrive.
CREATE OR REPLACE TRIGGER trg_incident_daily_total
AFTER INSERT ON incidents
FOR EACH ROW
DECLARE
  l_day DATE := TRUNC(CAST(:NEW.event_time AS DATE));
  l_critical NUMBER := 0;
BEGIN
  SELECT CASE WHEN rank_value=4 THEN 1 ELSE 0 END INTO l_critical
    FROM severity_levels WHERE severity_id=:NEW.severity_id;
  UPDATE daily_host_summary
     SET event_count=event_count+1, critical_count=critical_count+l_critical, refreshed_at=SYSTIMESTAMP
   WHERE host_id=:NEW.host_id AND event_day=l_day;
  IF SQL%ROWCOUNT=0 THEN
    BEGIN
      INSERT INTO daily_host_summary(host_id,event_day,event_count,critical_count)
      VALUES (:NEW.host_id,l_day,1,l_critical);
    EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
      UPDATE daily_host_summary
         SET event_count=event_count+1, critical_count=critical_count+l_critical, refreshed_at=SYSTIMESTAMP
       WHERE host_id=:NEW.host_id AND event_day=l_day;
    END;
  END IF;
END;
/

-- Automatic action 3: open a review alert for high and critical service targets.
CREATE OR REPLACE TRIGGER trg_incident_alert
AFTER INSERT ON incidents
FOR EACH ROW
DECLARE
  l_severity severity_levels.severity_code%TYPE;
  l_host monitored_hosts.host_code%TYPE;
  l_port NUMBER := :NEW.destination_port;
BEGIN
  SELECT severity_code INTO l_severity FROM severity_levels WHERE severity_id=:NEW.severity_id;
  IF l_severity IN ('HIGH','CRITICAL') THEN
    SELECT host_code INTO l_host FROM monitored_hosts WHERE host_id=:NEW.host_id;
    INSERT INTO alerts(incident_id,alert_code,severity_code,message_text)
    VALUES (:NEW.incident_id,'HIGH_RISK_TARGET',l_severity,
            l_severity||' event targeted '||l_host||' on destination port '||NVL(TO_CHAR(l_port),'unknown')||'.');
  END IF;
END;
/

-- Automatic action 4: set/clear resolved_at in TRG_INCIDENT_BIU when status changes.

-- History is separate from the four automatic business actions above.
CREATE OR REPLACE TRIGGER trg_incident_audit
AFTER INSERT OR UPDATE ON incidents
FOR EACH ROW
DECLARE
  l_actor NUMBER := cyber_security_pkg.current_user_id;
  l_summary VARCHAR2(1000);
BEGIN
  IF INSERTING THEN
    l_summary := 'Created: host_id='||:NEW.host_id||'; protocol_id='||:NEW.protocol_id||
                 '; destination_port='||NVL(TO_CHAR(:NEW.destination_port),'NULL')||
                 '; severity_id='||:NEW.severity_id||'; fingerprint='||SUBSTR(:NEW.event_fingerprint,1,16);
    INSERT INTO incident_audit(incident_id,actor_user_id,action_code,new_status_id,new_severity_id,change_summary)
    VALUES (:NEW.incident_id,l_actor,'INCIDENT_CREATED',:NEW.status_id,:NEW.severity_id,l_summary);
  ELSE
    l_summary := 'Updated incident fields.';
    IF NVL(:OLD.status_id,-1)<>NVL(:NEW.status_id,-1) THEN
      l_summary := 'Status changed; reason='||SUBSTR(SYS_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON'),1,600);
      INSERT INTO investigation_notes(incident_id,author_id,note_text)
      VALUES (:NEW.incident_id,l_actor,'Status changed; reason: '||
              SUBSTR(SYS_CONTEXT('CYBER_CTX','STATUS_CHANGE_REASON'),1,1900));
    ELSIF NVL(:OLD.severity_id,-1)<>NVL(:NEW.severity_id,-1) THEN
      l_summary := 'Severity changed by authorized analyst.';
    END IF;
    INSERT INTO incident_audit(incident_id,actor_user_id,action_code,old_status_id,new_status_id,
                               old_severity_id,new_severity_id,change_summary)
    VALUES (:NEW.incident_id,l_actor,'INCIDENT_UPDATED',:OLD.status_id,:NEW.status_id,
            :OLD.severity_id,:NEW.severity_id,l_summary);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_incident_delete_guard
BEFORE DELETE ON incidents
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
  RAISE_APPLICATION_ERROR(-20073,'Incident observations are append-only and cannot be deleted.');
END;
/

CREATE OR REPLACE TRIGGER trg_note_guard
BEFORE INSERT OR UPDATE OR DELETE ON investigation_notes
FOR EACH ROW
BEGIN
  IF UPDATING OR DELETING THEN
    cyber_security_pkg.require_role('SYSTEM_ADMIN');
    RAISE_APPLICATION_ERROR(-20074,'Investigation notes are immutable; add a correction as a new note.');
  END IF;
  cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
  :NEW.author_id := cyber_security_pkg.current_user_id;
  :NEW.created_at := SYSTIMESTAMP;
END;
/

CREATE OR REPLACE TRIGGER trg_forecast_guard
BEFORE INSERT OR UPDATE OR DELETE ON forecasts
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','SYSTEM_ADMIN');
    :NEW.created_by := cyber_security_pkg.current_user_id;
    :NEW.created_at := SYSTIMESTAMP;
  ELSE
    cyber_security_pkg.require_role('SYSTEM_ADMIN');
    RAISE_APPLICATION_ERROR(-20075,'Saved forecasts are immutable; record a new model run instead.');
  END IF;
END;
/

-- Automatic action 5: turn a forecast that crosses its warning line into an alert.
CREATE OR REPLACE TRIGGER trg_forecast_warning
AFTER INSERT ON forecasts
FOR EACH ROW
WHEN (NEW.predicted_value > NEW.warning_threshold)
BEGIN
  INSERT INTO alerts(forecast_id,alert_code,severity_code,message_text)
  VALUES (:NEW.forecast_id,'FORECAST_ABOVE_THRESHOLD','HIGH',
          'Predicted daily incident count '||TO_CHAR(:NEW.predicted_value)||
          ' exceeds warning threshold '||TO_CHAR(:NEW.warning_threshold)||'.');
END;
/

CREATE OR REPLACE TRIGGER trg_alert_guard
BEFORE INSERT OR UPDATE OR DELETE ON alerts
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DATA_IMPORTER');
    :NEW.created_at := SYSTIMESTAMP;
    :NEW.created_by := cyber_security_pkg.current_user_id;
  ELSE
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    IF DELETING THEN
      RAISE_APPLICATION_ERROR(-20078,'Alerts cannot be deleted; acknowledge an open alert instead.');
    END IF;
    IF NVL(:NEW.incident_id,-1)<>NVL(:OLD.incident_id,-1) OR NVL(:NEW.forecast_id,-1)<>NVL(:OLD.forecast_id,-1) OR
       NVL(:NEW.alert_code,'-')<>NVL(:OLD.alert_code,'-') OR NVL(:NEW.severity_code,'-')<>NVL(:OLD.severity_code,'-') OR
        NVL(:NEW.message_text,'-')<>NVL(:OLD.message_text,'-') OR :NEW.created_at<>:OLD.created_at OR
        NVL(:NEW.created_by,-1)<>NVL(:OLD.created_by,-1) THEN
      RAISE_APPLICATION_ERROR(-20079,'Alert details are immutable.');
    END IF;
    IF NVL(:NEW.alert_status,'-')<>NVL(:OLD.alert_status,'-') THEN
      IF :OLD.alert_status<>'OPEN' OR :NEW.alert_status<>'ACKNOWLEDGED' THEN
        RAISE_APPLICATION_ERROR(-20079,'Open alerts can only be acknowledged through CYBER_INCIDENT_PKG.ACKNOWLEDGE_ALERT.');
      END IF;
      :NEW.acknowledged_by := cyber_security_pkg.current_user_id;
      :NEW.acknowledged_at := SYSTIMESTAMP;
    ELSE
      RAISE_APPLICATION_ERROR(-20079,'Only alert status may be changed.');
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_reject_delete_guard
BEFORE DELETE ON rejected_attack_rows
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
  RAISE_APPLICATION_ERROR(-20080,'Rejected source rows must be retained and cannot be deleted.');
END;
/

CREATE OR REPLACE TRIGGER trg_stage_delete_guard
BEFORE DELETE ON stg_attack_raw
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
  RAISE_APPLICATION_ERROR(-20080,'Raw staging records must be retained for audit and cannot be deleted.');
END;
/

CREATE OR REPLACE TRIGGER trg_batch_delete_guard
BEFORE DELETE ON import_batches
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
  RAISE_APPLICATION_ERROR(-20080,'Import batch history cannot be deleted.');
END;
/

CREATE OR REPLACE TRIGGER trg_incident_audit_immutable
BEFORE UPDATE OR DELETE ON incident_audit
BEGIN
  cyber_security_pkg.require_role('SYSTEM_ADMIN');
  RAISE_APPLICATION_ERROR(-20080,'Incident audit history is append-only.');
END;
/

CREATE OR REPLACE TRIGGER trg_incident_audit_insert_guard
BEFORE INSERT ON incident_audit
BEGIN
  cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_action_history_guard
BEFORE INSERT OR UPDATE OR DELETE ON user_action_history
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    -- The parent package or table trigger has already checked the business role.
    -- This trigger validates the active actor and prevents actor spoofing.
    IF NVL(SYS_CONTEXT('CYBER_CTX','BOOTSTRAP'),'N')<>'Y' THEN
      :NEW.actor_user_id := cyber_security_pkg.current_user_id;
    END IF;
  ELSE
    cyber_security_pkg.require_role('SYSTEM_ADMIN');
    RAISE_APPLICATION_ERROR(-20076,'User action history is append-only.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_import_batch_guard
BEFORE INSERT OR UPDATE OR DELETE ON import_batches
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_staging_guard
BEFORE INSERT OR UPDATE OR DELETE ON stg_attack_raw
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_reject_guard
BEFORE INSERT OR UPDATE OR DELETE ON rejected_attack_rows
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
END;
/

CREATE OR REPLACE TRIGGER trg_summary_guard
BEFORE INSERT OR UPDATE OR DELETE ON daily_host_summary
BEGIN
  cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER','SECURITY_ANALYST','IT_ADMIN');
END;
/
