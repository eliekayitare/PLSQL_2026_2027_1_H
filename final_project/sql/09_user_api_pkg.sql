-- Option B: SQL Developer / SQLcl interface. Every callable action delegates to
-- a package that checks the signed-in active user and required application role.
CREATE OR REPLACE PACKAGE cyber_ui_pkg AUTHID DEFINER AS
  PROCEDURE login(p_username VARCHAR2,p_password VARCHAR2);
  PROCEDURE logout;
  PROCEDURE show_menu;
  PROCEDURE dashboard;
  PROCEDURE answer_proposal_questions;
  PROCEDURE change_incident_status(p_incident_id NUMBER,p_new_status VARCHAR2,p_reason VARCHAR2);
  PROCEDURE add_investigation_note(p_incident_id NUMBER,p_note VARCHAR2);
  PROCEDURE acknowledge_alert(p_alert_id NUMBER);
  PROCEDURE list_open_incidents(p_rows OUT SYS_REFCURSOR);
  PROCEDURE list_open_alerts(p_rows OUT SYS_REFCURSOR);
  PROCEDURE import_kaggle_file(p_source_file VARCHAR2,p_batch_id OUT NUMBER);
  PROCEDURE show_import_report(p_batch_id NUMBER);
  PROCEDURE register_user(p_username VARCHAR2,p_password VARCHAR2,p_role_code VARCHAR2);
  PROCEDURE assign_role(p_user_id NUMBER,p_role_code VARCHAR2);
  PROCEDURE revoke_role(p_user_id NUMBER,p_role_code VARCHAR2);
  PROCEDURE set_user_active(p_user_id NUMBER,p_active_flag CHAR);
  PROCEDURE save_forecast(p_forecast_date DATE,p_predicted NUMBER,p_baseline NUMBER,
                          p_warning_threshold NUMBER,p_method VARCHAR2,p_test_mae NUMBER,
                          p_model_notes VARCHAR2 DEFAULT NULL);
END cyber_ui_pkg;
/

CREATE OR REPLACE PACKAGE BODY cyber_ui_pkg AS
  PROCEDURE login(p_username VARCHAR2,p_password VARCHAR2) IS
  BEGIN
    cyber_security_pkg.login(p_username,p_password);
    DBMS_OUTPUT.PUT_LINE('Signed in as '||cyber_security_pkg.current_username||'.');
    DBMS_OUTPUT.PUT_LINE('Your account status and role are checked again for every action.');
  END;

  PROCEDURE logout IS
  BEGIN
    cyber_security_pkg.logout;
    DBMS_OUTPUT.PUT_LINE('Signed out.');
  END;

  PROCEDURE show_menu IS
  BEGIN
    IF cyber_security_pkg.current_user_id IS NULL THEN NULL; END IF;
    DBMS_OUTPUT.PUT_LINE('CYBER INCIDENT TRACKER - AVAILABLE ACTIONS');
    DBMS_OUTPUT.PUT_LINE('1. CYBER_UI_PKG.DASHBOARD');
    DBMS_OUTPUT.PUT_LINE('2. CYBER_UI_PKG.ANSWER_PROPOSAL_QUESTIONS');
    DBMS_OUTPUT.PUT_LINE('3. CYBER_UI_PKG.CHANGE_INCIDENT_STATUS(id, status, reason)');
    DBMS_OUTPUT.PUT_LINE('4. CYBER_UI_PKG.ADD_INVESTIGATION_NOTE(id, note)');
    DBMS_OUTPUT.PUT_LINE('5. CYBER_UI_PKG.ACKNOWLEDGE_ALERT(id)');
    DBMS_OUTPUT.PUT_LINE('6. CYBER_UI_PKG.IMPORT_KAGGLE_FILE(filename, :batch_id) - importer/admin only');
    DBMS_OUTPUT.PUT_LINE('7. CYBER_UI_PKG.SHOW_IMPORT_REPORT(batch_id) - importer/admin only');
    DBMS_OUTPUT.PUT_LINE('8. CYBER_UI_PKG.REGISTER_USER(name, password, role) - system admin only');
    DBMS_OUTPUT.PUT_LINE('9. CYBER_UI_PKG.ASSIGN_ROLE(user_id, role) - system admin only');
    DBMS_OUTPUT.PUT_LINE('10. CYBER_UI_PKG.REVOKE_ROLE(user_id, role) - system admin only');
    DBMS_OUTPUT.PUT_LINE('11. CYBER_UI_PKG.SET_USER_ACTIVE(user_id, Y/N) - system admin only');
    DBMS_OUTPUT.PUT_LINE('12. CYBER_UI_PKG.SAVE_FORECAST(date, estimate, baseline, threshold, method, MAE)');
    DBMS_OUTPUT.PUT_LINE('13. CYBER_UI_PKG.LOGOUT');
  END;

  PROCEDURE dashboard IS
  BEGIN
    cyber_incident_pkg.print_project_summary;
    FOR r IN (
      SELECT severity_code,COUNT(*) event_count
        FROM incidents i JOIN severity_levels s ON s.severity_id=i.severity_id
       GROUP BY severity_code ORDER BY MIN(rank_value) DESC
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('  '||RPAD(r.severity_code,12)||TO_CHAR(r.event_count,'FM999G999G999'));
    END LOOP;
    FOR r IN (SELECT alert_id,alert_code,severity_code,message_text,created_at
                FROM alerts WHERE alert_status='OPEN' ORDER BY created_at DESC FETCH FIRST 10 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('ALERT '||r.alert_id||' ['||r.severity_code||'] '||r.message_text);
    END LOOP;
  END;

  PROCEDURE answer_proposal_questions IS
  BEGIN
    cyber_incident_pkg.print_proposal_answers;
  END;

  PROCEDURE change_incident_status(p_incident_id NUMBER,p_new_status VARCHAR2,p_reason VARCHAR2) IS
  BEGIN
    cyber_incident_pkg.change_status(p_incident_id,p_new_status,p_reason);
  END;

  PROCEDURE add_investigation_note(p_incident_id NUMBER,p_note VARCHAR2) IS
  BEGIN
    cyber_incident_pkg.add_note(p_incident_id,p_note);
  END;

  PROCEDURE acknowledge_alert(p_alert_id NUMBER) IS
  BEGIN
    cyber_incident_pkg.acknowledge_alert(p_alert_id);
  END;

  PROCEDURE list_open_incidents(p_rows OUT SYS_REFCURSOR) IS
  BEGIN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    OPEN p_rows FOR
      SELECT incident_id,event_time,host_code,protocol_code,destination_port,
             country_name,severity_code,status_code
        FROM vw_open_incident_queue
       ORDER BY CASE severity_code WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2
                                   WHEN 'MEDIUM' THEN 3 ELSE 4 END,event_time DESC
       FETCH FIRST 100 ROWS ONLY;
  END;

  PROCEDURE list_open_alerts(p_rows OUT SYS_REFCURSOR) IS
  BEGIN
    cyber_security_pkg.require_any_role('SECURITY_ANALYST','IT_ADMIN','SYSTEM_ADMIN');
    OPEN p_rows FOR
      SELECT alert_id,alert_code,severity_code,message_text,created_at,incident_id,forecast_id
        FROM alerts WHERE alert_status='OPEN'
       ORDER BY created_at DESC FETCH FIRST 100 ROWS ONLY;
  END;

  PROCEDURE import_kaggle_file(p_source_file VARCHAR2,p_batch_id OUT NUMBER) IS
  BEGIN
    cyber_etl_pkg.load_external(p_source_file,p_batch_id);
    DBMS_OUTPUT.PUT_LINE('Import completed as batch '||p_batch_id||'.');
  END;

  PROCEDURE show_import_report(p_batch_id NUMBER) IS
  BEGIN
    cyber_incident_pkg.print_import_report(p_batch_id);
  END;

  PROCEDURE register_user(p_username VARCHAR2,p_password VARCHAR2,p_role_code VARCHAR2) IS
  BEGIN
    cyber_security_pkg.register_user(p_username,p_password,p_role_code);
    DBMS_OUTPUT.PUT_LINE('Account '||UPPER(TRIM(p_username))||' created with role '||UPPER(TRIM(p_role_code))||'.');
  END;

  PROCEDURE assign_role(p_user_id NUMBER,p_role_code VARCHAR2) IS
  BEGIN
    cyber_security_pkg.assign_role(p_user_id,p_role_code);
    DBMS_OUTPUT.PUT_LINE('Role '||UPPER(TRIM(p_role_code))||' assigned to user '||p_user_id||'.');
  END;

  PROCEDURE set_user_active(p_user_id NUMBER,p_active_flag CHAR) IS
  BEGIN
    cyber_security_pkg.set_user_active(p_user_id,p_active_flag);
    DBMS_OUTPUT.PUT_LINE('User '||p_user_id||' active flag set to '||p_active_flag||'.');
  END;

  PROCEDURE revoke_role(p_user_id NUMBER,p_role_code VARCHAR2) IS
  BEGIN
    cyber_security_pkg.revoke_role(p_user_id,p_role_code);
    DBMS_OUTPUT.PUT_LINE('Role '||UPPER(TRIM(p_role_code))||' revoked from user '||p_user_id||'.');
  END;

  PROCEDURE save_forecast(p_forecast_date DATE,p_predicted NUMBER,p_baseline NUMBER,
                          p_warning_threshold NUMBER,p_method VARCHAR2,p_test_mae NUMBER,
                          p_model_notes VARCHAR2 DEFAULT NULL) IS
  BEGIN
    cyber_incident_pkg.save_forecast(p_forecast_date,p_predicted,p_baseline,p_warning_threshold,
                                     p_method,p_test_mae,p_model_notes);
  END;
END cyber_ui_pkg;
/
