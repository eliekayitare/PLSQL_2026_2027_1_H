

SET SERVEROUTPUT ON SIZE UNLIMITED

-- TEST SETUP
BEGIN
    pkg_security.clear_user;
    DELETE FROM jam_alerts;
    DELETE FROM incidents;
    DELETE FROM roadwork_permits;
    UPDATE app_users SET status = 'ACTIVE'   WHERE username IN ('officer_jean', 'user_kevin');
    UPDATE app_users SET status = 'INACTIVE' WHERE username = 'officer_eric';
    pkg_forecast.rebuild_alerts(fn_user_id('admin_grace'), fn_road_id('I-94', 'WB'));
    COMMIT;
END;
/

-- DEMO STEP 4
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) AS fk,
       COUNT(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK%' THEN 1 END) AS named_checks
FROM   user_constraints
WHERE  table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;

-- DEMO STEP 5
EXEC pkg_ui.run_load(fn_user_id('admin_grace'), 'Y');

SELECT * FROM (
    SELECT reason_code, raw_date_time, raw_temp, raw_rain_1h, raw_traffic_volume, reason_detail
    FROM   load_rejects
    WHERE  load_run_id = (SELECT MAX(load_run_id) FROM load_runs)
    ORDER  BY reason_code, reject_id)
WHERE ROWNUM <= 12;

-- DEMO STEP 6
EXEC pkg_ui.show_locations(fn_user_id('officer_jean'));
EXEC pkg_ui.show_jam_hours(fn_user_id('officer_jean'));

-- R1
EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 1, '2018-10-02 15:00', '2018-10-02 17:00', 'Resurface lane 2');
EXEC pkg_ui.approve_permit(fn_user_id('planner_diane'), pkg_ui.g_last_id);

-- R3
EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 1, '2018-10-03 01:00', '2018-10-03 04:00', 'Resurface lane 2 at night');
EXEC pkg_ui.approve_permit(fn_user_id('planner_diane'), pkg_ui.g_last_id);

EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 1, '2018-10-03 02:00', '2018-10-03 05:00', 'Repaint lines');
EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 1, '2018-10-04 01:00', '2018-10-04 03:00', 'Repaint lines');

-- R2
EXEC pkg_ui.request_permit(fn_user_id('planner_patrick'), 2, '2018-10-04 01:00', '2018-10-04 03:00', 'Bridge joint repair');
EXEC pkg_ui.approve_permit(fn_user_id('planner_patrick'), pkg_ui.g_last_id);
EXEC pkg_ui.approve_permit(fn_user_id('planner_diane'), pkg_ui.g_last_id);

-- Rejection
EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 3, '2018-10-06 10:00', '2018-10-06 12:00', 'Sign replacement');
EXEC pkg_ui.reject_permit(fn_user_id('planner_diane'), pkg_ui.g_last_id);
EXEC pkg_ui.reject_permit(fn_user_id('planner_diane'), pkg_ui.g_last_id, 'Saturday shopping traffic');

-- R4
EXEC pkg_ui.log_incident(fn_user_id('officer_jean'), 2, 'CRASH', 'Two cars, right lane');
EXEC pkg_ui.log_incident(fn_user_id('officer_jean'), 2, 'DEBRIS', 'Tyre on the road');
EXEC pkg_ui.close_incident(fn_user_id('officer_jean'), pkg_ui.g_last_id);
EXEC pkg_ui.log_incident(fn_user_id('officer_jean'), 2, 'DEBRIS', 'Tyre on the road');

-- R5
EXEC pkg_ui.show_alerts(fn_user_id('officer_jean'));
EXEC pkg_ui.escalate_alerts(fn_user_id('admin_grace'));
EXEC pkg_ui.escalate_alerts(fn_user_id('admin_grace'), 3);
EXEC pkg_ui.show_alerts(fn_user_id('officer_jean'));

DECLARE
    l_alert  NUMBER;
BEGIN
    SELECT MIN(alert_id) INTO l_alert FROM jam_alerts;
    pkg_ui.acknowledge_alert(fn_user_id('officer_jean'), l_alert);
    pkg_ui.acknowledge_alert(fn_user_id('officer_jean'), l_alert);
END;
/

-- R7
BEGIN
    INSERT INTO traffic_hours (road_id, hour_ts, traffic_volume)
    VALUES (fn_road_id('I-94', 'WB'), DATE '2030-01-01', 9500);
    DBMS_OUTPUT.PUT_LINE('Inserted (should not happen)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('BLOCKED by constraint: ' || SQLERRM);
        ROLLBACK;
END;
/

-- DEMO STEP 7
EXEC pkg_ui.log_incident(fn_user_id('officer_eric'), 3, 'CRASH');
EXEC pkg_ui.approve_permit(fn_user_id('user_kevin'), 1);
EXEC pkg_ui.show_users(fn_user_id('officer_jean'));

BEGIN
    pkg_planner.approve_permit(fn_user_id('user_kevin'), 1);
EXCEPTION
    WHEN pkg_rules.e_access_denied THEN
        DBMS_OUTPUT.PUT_LINE('Caught pkg_rules.e_access_denied: ' || SQLERRM);
END;
/

EXEC pkg_ui.menu(fn_user_id('user_kevin'));
EXEC pkg_ui.menu(fn_user_id('planner_diane'));

EXEC pkg_ui.deactivate_user(fn_user_id('admin_grace'), fn_user_id('user_kevin'));
EXEC pkg_ui.show_expected_traffic(fn_user_id('user_kevin'), '2018-10-02');
EXEC pkg_ui.activate_user(fn_user_id('admin_grace'), fn_user_id('user_kevin'));
EXEC pkg_ui.deactivate_user(fn_user_id('admin_grace'), fn_user_id('admin_grace'));

-- DEMO STEP 8
SELECT forecast_hour, method, predicted_volume, traffic_level
FROM   traffic_forecasts
WHERE  forecast_hour BETWEEN TO_DATE('2018-10-02 14:00', 'YYYY-MM-DD HH24:MI')
                         AND TO_DATE('2018-10-02 18:00', 'YYYY-MM-DD HH24:MI')
ORDER  BY method, forecast_hour;

SELECT COUNT(*) AS jam_alerts_created FROM jam_alerts;

SELECT incident_id, status, opened_at, closed_at, duration_min FROM incidents ORDER BY incident_id;

SELECT trigger_name, trigger_type, triggering_event, table_name
FROM   user_triggers
WHERE  trigger_name NOT LIKE 'TRG_ID%'
ORDER  BY table_name, trigger_name;

-- DEMO STEP 9
SELECT * FROM (
    SELECT TO_CHAR(a.changed_at, 'DD-MON HH24:MI:SS') AS changed_at,
           NVL(u.username, '(setup)')                  AS app_user,
           a.db_user, a.action, a.table_name, a.record_id,
           SUBSTR(a.new_value, 1, 60)                  AS new_value
    FROM   audit_log a LEFT JOIN app_users u ON u.user_id = a.app_user_id
    ORDER  BY a.audit_id DESC)
WHERE ROWNUM <= 25;

SELECT action, COUNT(*) FROM audit_log
WHERE  action IN ('APPROVE', 'REJECT', 'CLOSE', 'ACKNOWLEDGE', 'ESCALATE', 'DEACTIVATE', 'LOAD')
GROUP  BY action ORDER BY action;

-- DEMO STEP 11
EXEC pkg_ui.show_method_comparison(fn_user_id('user_kevin'));
EXEC pkg_ui.show_expected_traffic(fn_user_id('user_kevin'), '2018-10-02');

-- DEMO STEP 14
EXEC pkg_ui.request_permit(fn_user_id('officer_jean'), 3, '2018-10-02 17:00', '2018-10-02 18:00', 'Live change test');
