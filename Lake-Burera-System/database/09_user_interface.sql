-- ============================================================
-- File: 09_user_interface.sql
-- Purpose: SQL Developer actions for the Option B interface
-- ============================================================

SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

CREATE OR REPLACE PACKAGE PKG_USER_INTERFACE AS
    PROCEDURE sign_in (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2
    );

    PROCEDURE sign_out;
    PROCEDURE show_menu;
    PROCEDURE show_dashboard;
    PROCEDURE show_monthly_trend (
        p_station_code IN VARCHAR2,
        p_year IN NUMBER
    );
    PROCEDURE show_import_quality;
    PROCEDURE show_open_alerts;
    PROCEDURE show_forecast_comparison;
    PROCEDURE initialize_forecast_methods;
    PROCEDURE configure_alert_bands (
        p_telemetry_batch_id IN NUMBER
    );
    PROCEDURE process_pending_batches;
    PROCEDURE reprocess_batch (
        p_batch_id IN NUMBER
    );
    PROCEDURE run_forecast (
        p_station_code IN VARCHAR2,
        p_horizon_months IN PLS_INTEGER DEFAULT 6
    );
    PROCEDURE acknowledge_alert (
        p_alert_id IN NUMBER
    );
    PROCEDURE resolve_alert (
        p_alert_id IN NUMBER
    );
    PROCEDURE create_user (
        p_username IN VARCHAR2,
        p_email IN VARCHAR2,
        p_role_name IN VARCHAR2,
        p_password IN VARCHAR2
    );
    PROCEDURE set_user_status (
        p_user_id IN NUMBER,
        p_status IN VARCHAR2
    );
END PKG_USER_INTERFACE;
/

CREATE OR REPLACE PACKAGE BODY PKG_USER_INTERFACE AS
    PROCEDURE sign_in (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2
    ) IS
        l_user_id NUMBER;
    BEGIN
        l_user_id := PKG_SECURITY.login(p_username, p_password);
        DBMS_OUTPUT.PUT_LINE(
            'Signed in successfully. Application user ID: ' || l_user_id
        );
    END sign_in;

    PROCEDURE sign_out IS
    BEGIN
        PKG_SECURITY.logout;
        DBMS_OUTPUT.PUT_LINE('Signed out.');
    END sign_out;

    PROCEDURE show_menu IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST', 'OPERATOR', 'VIEWER');

        DBMS_OUTPUT.PUT_LINE('LAKE BURERA PL/SQL USER ACTIONS');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.show_dashboard');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.show_monthly_trend(''294702'', 2026)');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.show_import_quality');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.show_open_alerts');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.show_forecast_comparison');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.process_pending_batches');
        DBMS_OUTPUT.PUT_LINE('PKG_USER_INTERFACE.run_forecast(''294702'', 6)');
        DBMS_OUTPUT.PUT_LINE('Use COMMIT after reviewing a successful data change.');
    END show_menu;

    PROCEDURE show_dashboard IS
    BEGIN
        PKG_REPORTING.print_dashboard;
    END show_dashboard;

    PROCEDURE show_monthly_trend (
        p_station_code IN VARCHAR2,
        p_year IN NUMBER
    ) IS
    BEGIN
        PKG_REPORTING.print_monthly_trend(p_station_code, p_year);
    END show_monthly_trend;

    PROCEDURE show_import_quality IS
    BEGIN
        PKG_REPORTING.print_import_quality;
    END show_import_quality;

    PROCEDURE show_open_alerts IS
    BEGIN
        PKG_REPORTING.print_open_alerts;
    END show_open_alerts;

    PROCEDURE show_forecast_comparison IS
    BEGIN
        PKG_REPORTING.print_forecast_comparison;
    END show_forecast_comparison;

    PROCEDURE initialize_forecast_methods IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        PKG_FORECASTING.initialize_methods;
        DBMS_OUTPUT.PUT_LINE('Forecast methods are initialized.');
    END initialize_forecast_methods;

    PROCEDURE configure_alert_bands (
        p_telemetry_batch_id IN NUMBER
    ) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        PKG_MONITORING.configure_thresholds_from_batch(p_telemetry_batch_id);
    END configure_alert_bands;

    PROCEDURE process_pending_batches IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');
        PKG_DATA_VALIDATION.process_all_batches;
        DBMS_OUTPUT.PUT_LINE(
            'Pending completed batches were processed. Review import quality, then COMMIT.'
        );
    END process_pending_batches;

    PROCEDURE reprocess_batch(p_batch_id IN NUMBER) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        PKG_DATA_VALIDATION.reprocess_batch(p_batch_id);
        DBMS_OUTPUT.PUT_LINE(
            'Batch ' || p_batch_id
            || ' was reprocessed. Review import quality, then COMMIT.'
        );
    END reprocess_batch;

    PROCEDURE run_forecast (
        p_station_code IN VARCHAR2,
        p_horizon_months IN PLS_INTEGER DEFAULT 6
    ) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'ANALYST');
        PKG_FORECASTING.run_comparison(p_station_code, p_horizon_months);
        DBMS_OUTPUT.PUT_LINE('Forecast rows are ready. COMMIT to save the run.');
    END run_forecast;

    PROCEDURE acknowledge_alert(p_alert_id IN NUMBER) IS
        l_status RISK_ALERTS.alert_status%TYPE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SELECT alert_status
        INTO l_status
        FROM RISK_ALERTS
        WHERE alert_id = p_alert_id
        FOR UPDATE;

        IF l_status <> 'OPEN' THEN
            RAISE_APPLICATION_ERROR(
                -20080,
                'Only an OPEN alert can be acknowledged.'
            );
        END IF;

        UPDATE RISK_ALERTS
        SET alert_status = 'ACKNOWLEDGED'
        WHERE alert_id = p_alert_id;

        DBMS_OUTPUT.PUT_LINE(
            'Alert ' || p_alert_id || ' acknowledged. COMMIT to save.'
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20081, 'Risk alert not found: ' || p_alert_id);
    END acknowledge_alert;

    PROCEDURE resolve_alert(p_alert_id IN NUMBER) IS
        l_status RISK_ALERTS.alert_status%TYPE;
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN', 'OPERATOR');

        SELECT alert_status
        INTO l_status
        FROM RISK_ALERTS
        WHERE alert_id = p_alert_id
        FOR UPDATE;

        IF l_status = 'RESOLVED' THEN
            RAISE_APPLICATION_ERROR(-20082, 'Risk alert is already resolved.');
        END IF;

        UPDATE RISK_ALERTS
        SET alert_status = 'RESOLVED'
        WHERE alert_id = p_alert_id;

        DBMS_OUTPUT.PUT_LINE(
            'Alert ' || p_alert_id
            || ' resolved. Resolver and time were recorded automatically. COMMIT to save.'
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20081, 'Risk alert not found: ' || p_alert_id);
    END resolve_alert;

    PROCEDURE create_user (
        p_username IN VARCHAR2,
        p_email IN VARCHAR2,
        p_role_name IN VARCHAR2,
        p_password IN VARCHAR2
    ) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        PKG_SECURITY.create_app_user(
            p_username,
            p_email,
            p_role_name,
            p_password
        );
        DBMS_OUTPUT.PUT_LINE(
            'Application user created. Commit to save the account.'
        );
    END create_user;

    PROCEDURE set_user_status (
        p_user_id IN NUMBER,
        p_status IN VARCHAR2
    ) IS
    BEGIN
        PKG_SECURITY.require_any_role('ADMIN');
        PKG_SECURITY.set_account_status(p_user_id, p_status);
        DBMS_OUTPUT.PUT_LINE(
            'Application account status updated. Commit to save the change.'
        );
    END set_user_status;
END PKG_USER_INTERFACE;
/
