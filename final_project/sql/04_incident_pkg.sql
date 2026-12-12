CREATE OR REPLACE PACKAGE cyber_incident_pkg AUTHID DEFINER AS
  FUNCTION severity_for_event(p_protocol_code VARCHAR2, p_destination_port NUMBER) RETURN VARCHAR2;
  PROCEDURE change_status(p_incident_id NUMBER, p_new_status VARCHAR2, p_reason VARCHAR2);
  PROCEDURE add_note(p_incident_id NUMBER, p_note VARCHAR2);
  PROCEDURE acknowledge_alert(p_alert_id NUMBER);
  PROCEDURE save_forecast(p_forecast_date DATE, p_predicted NUMBER, p_baseline NUMBER,
                          p_warning_threshold NUMBER, p_method VARCHAR2, p_test_mae NUMBER,
                          p_model_notes VARCHAR2 DEFAULT NULL);
  PROCEDURE print_project_summary;
  PROCEDURE print_proposal_answers;
  PROCEDURE print_import_report(p_batch_id NUMBER);
END cyber_incident_pkg;
/

CREATE OR REPLACE PACKAGE BODY cyber_incident_pkg AS
  FUNCTION severity_for_event(p_protocol_code VARCHAR2, p_destination_port NUMBER) RETURN VARCHAR2 IS
    l_proto VARCHAR2(12) := UPPER(TRIM(p_protocol_code));
  BEGIN
    IF p_destination_port IN (22,23,3389) THEN
      RETURN 'CRITICAL';
    ELSIF p_destination_port IN (21,445,1433,3306,5432,5900) THEN
      RETURN 'HIGH';
    ELSIF p_destination_port IS NOT NULL OR l_proto IN ('UDP','ICMP') THEN
      RETURN 'MEDIUM';
    ELSE
      RETURN 'LOW';
    END IF;
  END;

  PROCEDURE change_status(p_incident_id NUMBER, p_new_status VARCHAR2, p_reason VARCHAR2) IS
    l_old_code incident_statuses.status_code%TYPE;
    l_new_code incident_statuses.status_code%TYPE := UPPER(TRIM(p_new_status));
    l_old_id NUMBER;
    l_new_id NUMBER;
  BEGIN
    SAVEPOINT sp_change_incident_status;
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20061, 'A reason is required when changing incident status.');
    END IF;
    SELECT s.status_code, s.status_id INTO l_old_code,l_old_id
      FROM incidents i JOIN incident_statuses s ON s.status_id=i.status_id
     WHERE i.incident_id=p_incident_id FOR UPDATE OF i.status_id;
    SELECT status_id INTO l_new_id FROM incident_statuses WHERE status_code=l_new_code;
    IF l_old_code=l_new_code THEN
      RAISE_APPLICATION_ERROR(-20062, 'Incident is already in status '||l_new_code||'.');
    END IF;
    IF (l_old_code='NEW' AND l_new_code<>'INVESTIGATING') OR
       (l_old_code='INVESTIGATING' AND l_new_code<>'RESOLVED') OR
       (l_old_code='RESOLVED' AND l_new_code NOT IN ('CLOSED','INVESTIGATING')) OR
       l_old_code='CLOSED' THEN
      RAISE_APPLICATION_ERROR(-20063, 'Status transition '||l_old_code||' -> '||l_new_code||' is not allowed.');
    END IF;
    IF l_old_code='RESOLVED' AND l_new_code='INVESTIGATING' THEN
      cyber_security_pkg.require_any_role('SYSTEM_ADMIN','IT_ADMIN');
    END IF;
    cyber_security_pkg.set_status_change_reason(p_reason);
    BEGIN
      UPDATE incidents SET status_id=l_new_id WHERE incident_id=p_incident_id;
    EXCEPTION WHEN OTHERS THEN
      cyber_security_pkg.clear_status_change_reason;
      RAISE;
    END;
    cyber_security_pkg.clear_status_change_reason;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'CHANGE_INCIDENT_STATUS','INCIDENT',TO_CHAR(p_incident_id),
            l_old_code||' -> '||l_new_code||'; reason='||SUBSTR(TRIM(p_reason),1,500));
    DBMS_OUTPUT.PUT_LINE('Incident '||p_incident_id||' moved from '||l_old_code||' to '||l_new_code||'.');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      cyber_security_pkg.clear_status_change_reason;
      ROLLBACK TO sp_change_incident_status;
      RAISE_APPLICATION_ERROR(-20064, 'Incident or requested status was not found.');
    WHEN OTHERS THEN
      cyber_security_pkg.clear_status_change_reason;
      ROLLBACK TO sp_change_incident_status;
      RAISE;
  END;

  PROCEDURE add_note(p_incident_id NUMBER, p_note VARCHAR2) IS
    l_count PLS_INTEGER;
  BEGIN
    SAVEPOINT sp_add_investigation_note;
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    IF TRIM(p_note) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20065, 'Investigation note cannot be blank.');
    END IF;
    SELECT COUNT(*) INTO l_count FROM incidents WHERE incident_id=p_incident_id;
    IF l_count=0 THEN
      RAISE_APPLICATION_ERROR(-20064, 'Incident was not found.');
    END IF;
    INSERT INTO investigation_notes(incident_id,author_id,note_text)
    VALUES (p_incident_id,cyber_security_pkg.current_user_id,TRIM(p_note));
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'ADD_INVESTIGATION_NOTE','INCIDENT',TO_CHAR(p_incident_id),
            SUBSTR(TRIM(p_note),1,900));
    DBMS_OUTPUT.PUT_LINE('Investigation note added to incident '||p_incident_id||'.');
  EXCEPTION WHEN OTHERS THEN
    ROLLBACK TO sp_add_investigation_note;
    RAISE;
  END;

  PROCEDURE acknowledge_alert(p_alert_id NUMBER) IS
    l_count PLS_INTEGER;
  BEGIN
    SAVEPOINT sp_acknowledge_alert;
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    UPDATE alerts SET alert_status='ACKNOWLEDGED', acknowledged_by=cyber_security_pkg.current_user_id,
                      acknowledged_at=SYSTIMESTAMP
     WHERE alert_id=p_alert_id AND alert_status='OPEN';
    l_count := SQL%ROWCOUNT;
    IF l_count=0 THEN
      RAISE_APPLICATION_ERROR(-20066, 'Open alert was not found; it may already be acknowledged or closed.');
    END IF;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'ACKNOWLEDGE_ALERT','ALERT',TO_CHAR(p_alert_id),'Alert acknowledged');
    DBMS_OUTPUT.PUT_LINE('Alert '||p_alert_id||' acknowledged.');
  EXCEPTION WHEN OTHERS THEN
    ROLLBACK TO sp_acknowledge_alert;
    RAISE;
  END;

  PROCEDURE save_forecast(p_forecast_date DATE, p_predicted NUMBER, p_baseline NUMBER,
                          p_warning_threshold NUMBER, p_method VARCHAR2, p_test_mae NUMBER,
                          p_model_notes VARCHAR2 DEFAULT NULL) IS
    l_id NUMBER;
  BEGIN
    SAVEPOINT sp_save_forecast;
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','SYSTEM_ADMIN');
    IF p_forecast_date IS NULL OR p_predicted IS NULL OR p_baseline IS NULL OR
       p_warning_threshold IS NULL OR TRIM(p_method) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20067, 'Forecast date, prediction, baseline, threshold, and method are required.');
    END IF;
    IF p_predicted<0 OR p_baseline<0 OR p_warning_threshold<0 OR (p_test_mae IS NOT NULL AND p_test_mae<0) THEN
      RAISE_APPLICATION_ERROR(-20068, 'Forecast values and error measures cannot be negative.');
    END IF;
    INSERT INTO forecasts(forecast_date,metric_code,predicted_value,baseline_value,warning_threshold,
                          method_name,test_mae,created_by,model_notes)
    VALUES (TRUNC(p_forecast_date),'DAILY_INCIDENT_COUNT',p_predicted,p_baseline,p_warning_threshold,
            SUBSTR(TRIM(p_method),1,80),p_test_mae,cyber_security_pkg.current_user_id,p_model_notes)
    RETURNING forecast_id INTO l_id;
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'SAVE_FORECAST','FORECAST',TO_CHAR(l_id),
            'date='||TO_CHAR(TRUNC(p_forecast_date),'YYYY-MM-DD')||'; predicted='||TO_CHAR(p_predicted));
    DBMS_OUTPUT.PUT_LINE('Forecast '||l_id||' saved for '||TO_CHAR(TRUNC(p_forecast_date),'YYYY-MM-DD')||'.');
  EXCEPTION WHEN OTHERS THEN
    ROLLBACK TO sp_save_forecast;
    RAISE;
  END;

  PROCEDURE print_project_summary IS
    l_count NUMBER;
    l_rejected NUMBER;
    l_alerts NUMBER;
    l_first DATE;
    l_last DATE;
  BEGIN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DECISION_MAKER');
    SELECT COUNT(*) INTO l_count FROM incidents;
    SELECT COUNT(*) INTO l_rejected FROM rejected_attack_rows;
    SELECT COUNT(*) INTO l_alerts FROM alerts WHERE alert_status='OPEN';
    SELECT TRUNC(MIN(event_time)),TRUNC(MAX(event_time)) INTO l_first,l_last FROM incidents;
    DBMS_OUTPUT.PUT_LINE('CYBER INCIDENT TRACKER - CURRENT SUMMARY');
    DBMS_OUTPUT.PUT_LINE(RPAD('-',54,'-'));
    DBMS_OUTPUT.PUT_LINE('Loaded incident observations : '||TO_CHAR(l_count,'FM999G999G999G990'));
    DBMS_OUTPUT.PUT_LINE('Rejected source rows         : '||TO_CHAR(l_rejected,'FM999G999G999G990'));
    DBMS_OUTPUT.PUT_LINE('Open alerts                  : '||TO_CHAR(l_alerts,'FM999G999G999G990'));
    DBMS_OUTPUT.PUT_LINE('Data period                  : '||NVL(TO_CHAR(l_first,'YYYY-MM-DD'),'no events yet')||' to '||
                                     NVL(TO_CHAR(l_last,'YYYY-MM-DD'),'no events yet'));
  END;

  PROCEDURE print_proposal_answers IS
    CURSOR c_country IS
      SELECT NVL(c.country_name,'Unknown country') label, COUNT(*) event_count
        FROM incidents i LEFT JOIN countries c ON c.country_id=i.country_id
       GROUP BY NVL(c.country_name,'Unknown country') ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    CURSOR c_ip IS
      SELECT NVL(s.ip_address,'IP not recorded') label, COUNT(*) event_count
        FROM incidents i LEFT JOIN source_ips s ON s.source_ip_id=i.source_ip_id
       GROUP BY NVL(s.ip_address,'IP not recorded') ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    CURSOR c_type IS
      SELECT a.type_label label, COUNT(*) event_count FROM incidents i
      JOIN attack_types a ON a.attack_type_id=i.attack_type_id
      GROUP BY a.type_label ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    CURSOR c_target IS
      SELECT p.protocol_code||' / port '||NVL(TO_CHAR(i.destination_port),'unknown') label, COUNT(*) event_count
        FROM incidents i JOIN network_protocols p ON p.protocol_id=i.protocol_id
       GROUP BY p.protocol_code,i.destination_port ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    CURSOR c_host IS
      SELECT h.host_code label, COUNT(*) event_count FROM incidents i
      JOIN monitored_hosts h ON h.host_id=i.host_id GROUP BY h.host_code
      ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    CURSOR c_hour IS
      SELECT TO_CHAR(event_time,'DY HH24:00','NLS_DATE_LANGUAGE=ENGLISH') label, COUNT(*) event_count
        FROM incidents GROUP BY TO_CHAR(event_time,'DY HH24:00','NLS_DATE_LANGUAGE=ENGLISH')
       ORDER BY COUNT(*) DESC FETCH FIRST 10 ROWS ONLY;
    l_num NUMBER;
  BEGIN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN','DECISION_MAKER');
    DBMS_OUTPUT.PUT_LINE('ANSWERS TO THE PROPOSAL QUESTIONS');
    DBMS_OUTPUT.PUT_LINE('Counts below reflect the currently loaded database.');
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'1) Countries with the most recorded events');
    FOR r IN c_country LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,30)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'2) Source IP addresses with the most events');
    FOR r IN c_ip LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,30)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'3) Most frequent event types');
    FOR r IN c_type LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,30)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'4) Protocol and destination port combinations');
    FOR r IN c_target LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,35)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'5) Hosts receiving the most events');
    FOR r IN c_host LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,30)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'6) Busiest recorded weekday/hour bins');
    FOR r IN c_hour LOOP DBMS_OUTPUT.PUT_LINE('   '||RPAD(r.label,30)||TO_CHAR(r.event_count,'FM999G999G999')); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'7) Investigation priority: begin with open CRITICAL/HIGH incidents, then review repeated fingerprints and source IP clusters in the same time window.');
    INSERT INTO user_action_history(actor_user_id,action_code,object_type,object_key,details)
    VALUES (cyber_security_pkg.current_user_id,'RUN_PROPOSAL_REPORT','REPORT',NULL,'Printed proposal question summaries');
  END;

  PROCEDURE print_import_report(p_batch_id NUMBER) IS
    l_status import_batches.batch_status%TYPE;
    l_raw NUMBER;
    l_loaded NUMBER;
    l_rejected NUMBER;
    l_duplicates NUMBER;
    l_badfile VARCHAR2(260);
  BEGIN
    cyber_security_pkg.require_any_role('SYSTEM_ADMIN','DATA_IMPORTER');
    SELECT batch_status,raw_row_count,loaded_row_count,rejected_row_count,
           retained_duplicate_count,external_badfile
      INTO l_status,l_raw,l_loaded,l_rejected,l_duplicates,l_badfile
      FROM import_batches WHERE batch_id=p_batch_id;
    DBMS_OUTPUT.PUT_LINE('IMPORT BATCH '||p_batch_id||' ['||l_status||']');
    DBMS_OUTPUT.PUT_LINE('Rows staged: '||l_raw||' | Loaded: '||l_loaded||' | Rejected: '||l_rejected||
                         ' | Exact repeats retained: '||l_duplicates);
    DBMS_OUTPUT.PUT_LINE('External table bad file: '||NVL(l_badfile,'not recorded'));
    FOR r IN (SELECT reject_code,COUNT(*) row_count FROM rejected_attack_rows
               WHERE batch_id=p_batch_id GROUP BY reject_code ORDER BY reject_code) LOOP
      DBMS_OUTPUT.PUT_LINE('  '||RPAD(r.reject_code,28)||r.row_count);
    END LOOP;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20069, 'Import batch was not found.');
  END;
END cyber_incident_pkg;
/
