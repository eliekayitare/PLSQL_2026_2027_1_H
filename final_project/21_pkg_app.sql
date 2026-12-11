
CREATE OR REPLACE PACKAGE pkg_app AS
  PROCEDURE show_menu;
  PROCEDURE submit_request(p_username IN VARCHAR2, p_service_name IN VARCHAR2, p_agency_name IN VARCHAR2,
                           p_address IN VARCHAR2, p_zip IN VARCHAR2, p_notes IN VARCHAR2);
  PROCEDURE my_open_requests(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10);
  PROCEDURE close_request(p_username IN VARCHAR2, p_request_id IN NUMBER, p_note IN VARCHAR2);
  PROCEDURE late_alerts(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10);
  PROCEDURE agency_summary(p_username IN VARCHAR2, p_top IN NUMBER DEFAULT 5);
  PROCEDURE monthly_trend(p_username IN VARCHAR2);
  PROCEDURE estimate(p_username IN VARCHAR2, p_service_name IN VARCHAR2, p_agency_name IN VARCHAR2);
  PROCEDURE list_users(p_admin IN VARCHAR2);
  PROCEDURE set_user_active(p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN VARCHAR2);
  PROCEDURE reopen_request(p_admin IN VARCHAR2, p_request_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE recent_history(p_admin IN VARCHAR2, p_limit IN NUMBER DEFAULT 10);
  PROCEDURE rebuild_predictions(p_admin IN VARCHAR2);
END pkg_app;
/
CREATE OR REPLACE PACKAGE BODY pkg_app AS
  PROCEDURE say(p_text IN VARCHAR2) IS
  BEGIN DBMS_OUTPUT.PUT_LINE(p_text); END say;

  PROCEDURE rule_line IS
  BEGIN DBMS_OUTPUT.PUT_LINE(RPAD('-', 78, '-')); END rule_line;

  FUNCTION u(p_username IN VARCHAR2) RETURN NUMBER IS
  BEGIN RETURN pkg_access.user_id_of(p_username); END u;

  PROCEDURE show_menu IS
  BEGIN
    rule_line;
    say('CIVIC SERVICE REQUEST SYSTEM - available actions');
    rule_line;
    say('Officer : submit_request, my_open_requests, close_request, late_alerts');
    say('Analyst : agency_summary, monthly_trend, estimate');
    say('Admin   : list_users, set_user_active, reopen_request, recent_history, rebuild_predictions');
    say('Call as : EXEC pkg_app.<action>(''username'', ...);');
    rule_line;
  END show_menu;

  PROCEDURE submit_request(p_username IN VARCHAR2, p_service_name IN VARCHAR2, p_agency_name IN VARCHAR2,
                           p_address IN VARCHAR2, p_zip IN VARCHAR2, p_notes IN VARCHAR2) IS
  BEGIN
    pkg_officer.submit_request(u(p_username), p_service_name, p_agency_name, p_address, p_zip, p_notes);
    pkg_predict.estimate_resolution(u(p_username), p_service_name, p_agency_name);
  END submit_request;

  PROCEDURE my_open_requests(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10) IS
    v_id NUMBER := u(p_username);
    v_role VARCHAR2(30); v_agency NUMBER; v_n PLS_INTEGER := 0;
  BEGIN
    pkg_access.check_access(v_id, 'CLOSE_REQUEST');
    v_role := pkg_access.get_role;
    v_agency := pkg_access.get_agency;
    rule_line;
    say(RPAD('Request', 12) || RPAD('Service type', 42) || RPAD('Requested', 12) || 'Address');
    rule_line;
    FOR r IN (SELECT q.request_id, t.service_name, q.requested_at, NVL(q.address, '-') AS address
                FROM service_requests q
                JOIN service_types t ON t.service_type_id = q.service_type_id
                JOIN request_statuses s ON s.status_id = q.status_id
               WHERE s.status_name = 'Open' AND (v_role = 'ADMIN' OR q.agency_id = v_agency)
               ORDER BY q.requested_at DESC
               FETCH FIRST p_limit ROWS ONLY) LOOP
      v_n := v_n + 1;
      say(RPAD(r.request_id, 12) || RPAD(SUBSTR(r.service_name, 1, 40), 42) ||
          RPAD(TO_CHAR(r.requested_at, 'YYYY-MM-DD'), 12) || SUBSTR(r.address, 1, 30));
    END LOOP;
    IF v_n = 0 THEN say('No open requests found.'); END IF;
    rule_line;
  END my_open_requests;

  PROCEDURE close_request(p_username IN VARCHAR2, p_request_id IN NUMBER, p_note IN VARCHAR2) IS
  BEGIN
    pkg_officer.close_request(u(p_username), p_request_id, p_note);
  END close_request;

  PROCEDURE late_alerts(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10) IS
    v_id NUMBER := u(p_username);
    v_role VARCHAR2(30); v_agency NUMBER; v_n PLS_INTEGER := 0;
  BEGIN
    pkg_access.check_access(v_id, 'CLOSE_REQUEST');
    v_role := pkg_access.get_role;
    v_agency := pkg_access.get_agency;
    rule_line;
    say(RPAD('Alert', 8) || RPAD('Request', 12) || RPAD('Agency', 36) || 'Raised');
    rule_line;
    FOR r IN (SELECT a.alert_id, a.request_id, ag.agency_name, a.created_at
                FROM alerts a
                JOIN service_requests q ON q.request_id = a.request_id
                JOIN agencies ag ON ag.agency_id = q.agency_id
               WHERE a.is_resolved = 'N' AND (v_role = 'ADMIN' OR q.agency_id = v_agency)
               ORDER BY a.alert_id DESC
               FETCH FIRST p_limit ROWS ONLY) LOOP
      v_n := v_n + 1;
      say(RPAD(r.alert_id, 8) || RPAD(r.request_id, 12) || RPAD(SUBSTR(r.agency_name, 1, 34), 36) ||
          TO_CHAR(r.created_at, 'YYYY-MM-DD HH24:MI'));
    END LOOP;
    IF v_n = 0 THEN say('No unresolved late alerts.'); END IF;
    rule_line;
  END late_alerts;

  PROCEDURE agency_summary(p_username IN VARCHAR2, p_top IN NUMBER DEFAULT 5) IS
  BEGIN
    pkg_analyst.agency_summary(u(p_username), p_top);
  END agency_summary;

  PROCEDURE monthly_trend(p_username IN VARCHAR2) IS
  BEGIN
    pkg_access.check_access(u(p_username), 'VIEW_REPORTS');
    rule_line;
    say(RPAD('Month', 10) || LPAD('Requests', 10) || '  Chart (1 # = 2000 requests)');
    rule_line;
    FOR r IN (SELECT TO_CHAR(month_start, 'YYYY-MM') m, total_requests
                FROM v_q5_monthly_trend ORDER BY month_start) LOOP
      say(RPAD(r.m, 10) || LPAD(r.total_requests, 10) || '  ' ||
          RPAD('#', ROUND(r.total_requests / 2000), '#'));
    END LOOP;
    rule_line;
  END monthly_trend;

  PROCEDURE estimate(p_username IN VARCHAR2, p_service_name IN VARCHAR2, p_agency_name IN VARCHAR2) IS
  BEGIN
    pkg_predict.estimate_resolution(u(p_username), p_service_name, p_agency_name);
  END estimate;

  PROCEDURE list_users(p_admin IN VARCHAR2) IS
  BEGIN
    pkg_access.check_access(u(p_admin), 'MANAGE_USERS');
    rule_line;
    say(RPAD('Username', 20) || RPAD('Role', 18) || RPAD('Agency', 34) || 'Active');
    rule_line;
    FOR r IN (SELECT us.username, ro.role_name, NVL(ag.agency_name, '-') AS agency_name, us.is_active
                FROM users us JOIN roles ro ON ro.role_id = us.role_id
                LEFT JOIN agencies ag ON ag.agency_id = us.agency_id
               ORDER BY us.user_id) LOOP
      say(RPAD(r.username, 20) || RPAD(r.role_name, 18) || RPAD(SUBSTR(r.agency_name, 1, 32), 34) || r.is_active);
    END LOOP;
    rule_line;
  END list_users;

  PROCEDURE set_user_active(p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN VARCHAR2) IS
  BEGIN
    pkg_admin.set_user_active(u(p_admin), p_username, p_active);
  END set_user_active;

  PROCEDURE reopen_request(p_admin IN VARCHAR2, p_request_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    pkg_admin.reopen_request(u(p_admin), p_request_id, p_reason);
  END reopen_request;

  PROCEDURE recent_history(p_admin IN VARCHAR2, p_limit IN NUMBER DEFAULT 10) IS
  BEGIN
    pkg_access.check_access(u(p_admin), 'MANAGE_USERS');
    rule_line;
    say(RPAD('When', 18) || RPAD('Who', 18) || RPAD('Action', 12) || RPAD('Table', 18) || 'Record');
    rule_line;
    FOR r IN (SELECT TO_CHAR(a.changed_at, 'YYYY-MM-DD HH24:MI') AS changed_at,
                     NVL(us.username, '(system)') AS who, a.action, a.table_name, a.record_id
                FROM audit_log a LEFT JOIN users us ON us.user_id = a.app_user_id
               ORDER BY a.audit_id DESC
               FETCH FIRST p_limit ROWS ONLY) LOOP
      say(RPAD(r.changed_at, 18) || RPAD(r.who, 18) || RPAD(r.action, 12) ||
          RPAD(r.table_name, 18) || r.record_id);
    END LOOP;
    rule_line;
  END recent_history;

  PROCEDURE rebuild_predictions(p_admin IN VARCHAR2) IS
  BEGIN
    pkg_predict.build_predictions(u(p_admin));
  END rebuild_predictions;
END pkg_app;
/
CREATE INDEX ix_req_status_agency_date ON service_requests (status_id, agency_id, requested_at);


SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'PKG_APP';