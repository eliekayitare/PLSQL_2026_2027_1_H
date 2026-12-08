-- 08_interface.sql  - Option B: PL/SQL interface run in SQL Developer
-- Run as PHARMA with F5. Open View > DBMS Output first.
-- One procedure per user action, every one checks the role first and
-- prints a clear, formatted result with DBMS_OUTPUT.
-- READ actions (PKG_APP):   help, show_shipments, show_vendor_delays,
--   show_freight, show_price_growth, show_price_vs_inflation,
--   show_forecast, show_alerts, show_data_quality
-- WRITE actions (already built):
--   pkg_supply.add_shipment / record_delivery / set_status / resolve_alert
--   pkg_users.add_user / set_active / list_users
--   pkg_forecast.run_forecast

CREATE OR REPLACE PACKAGE pkg_app AS
  PROCEDURE help(p_username IN VARCHAR2);
  PROCEDURE show_shipments(p_username IN VARCHAR2, p_country IN VARCHAR2,
                           p_rows IN NUMBER DEFAULT 10);
  PROCEDURE show_vendor_delays(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5);
  PROCEDURE show_freight(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5);
  PROCEDURE show_price_growth(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5);
  PROCEDURE show_price_vs_inflation(p_username IN VARCHAR2);
  PROCEDURE show_forecast(p_username IN VARCHAR2);
  PROCEDURE show_alerts(p_username IN VARCHAR2);
  PROCEDURE show_data_quality(p_username IN VARCHAR2);
END pkg_app;
/

CREATE OR REPLACE PACKAGE BODY pkg_app AS

  c_all   CONSTANT VARCHAR2(40) := 'ADMIN,ANALYST,PHARMACIST';
  c_staff CONSTANT VARCHAR2(40) := 'ADMIN,ANALYST';

  PROCEDURE title(p_text IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '===== ' || p_text || ' =====');
  END title;

  PROCEDURE help(p_username IN VARCHAR2) IS
    l_role VARCHAR2(30);
  BEGIN
    pkg_security.check_access(p_username, c_all);
    SELECT r.role_name INTO l_role
      FROM app_users u JOIN roles r ON r.role_id = u.role_id
     WHERE UPPER(u.username) = UPPER(TRIM(p_username));

    title('PHARMA PREDICT - actions for ' || UPPER(TRIM(p_username)) || ' (' || l_role || ')');
    DBMS_OUTPUT.PUT_LINE('Everyone:');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_shipments('user', 'Rwanda', 10);]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_vendor_delays('user');]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_freight('user');]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_price_growth('user');]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_price_vs_inflation('user');]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_forecast('user');]');
    DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_alerts('user');]');

    IF l_role IN ('ADMIN', 'ANALYST') THEN
      DBMS_OUTPUT.PUT_LINE('Analyst and admin:');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_supply.add_shipment('user', country_id, vendor_id, product_id, 'Air', DATE '2015-12-01', 100, 0.5);]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_supply.record_delivery('user', shipment_id, DATE '2015-12-20');]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_supply.set_status('user', shipment_id, 'DELAYED');]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_supply.resolve_alert('user', alert_id);]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_forecast.run_forecast('user');]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_app.show_data_quality('user');]');
    END IF;
    IF l_role = 'ADMIN' THEN
      DBMS_OUTPUT.PUT_LINE('Admin only:');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_users.list_users('user');]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_users.add_user('user', 'newname', 'Full Name', 'ANALYST');]');
      DBMS_OUTPUT.PUT_LINE(q'[  EXEC pkg_users.set_active('user', 'newname', 'N');]');
    END IF;
  END help;

  PROCEDURE show_shipments(p_username IN VARCHAR2, p_country IN VARCHAR2,
                           p_rows IN NUMBER DEFAULT 10) IS
    l_n NUMBER := 0;
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('SHIPMENTS for ' || p_country || ' (latest ' || p_rows || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('ID', 7) || RPAD('VENDOR', 26) || RPAD('MEDICINE', 32) ||
                         RPAD('MODE', 12) || RPAD('SCHEDULED', 12) ||
                         RPAD('STATUS', 11) || 'PRICE');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 108, '-'));
    FOR x IN (SELECT shipment_id, vendor_name, item_description, shipment_mode,
                     scheduled_date, status, unit_price
                FROM v_shipment_details
               WHERE UPPER(country_name) LIKE UPPER(TRIM(p_country)) || '%'
               ORDER BY scheduled_date DESC, shipment_id DESC
               FETCH FIRST p_rows ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(x.shipment_id, 7) ||
                           RPAD(SUBSTR(x.vendor_name, 1, 24), 26) ||
                           RPAD(SUBSTR(x.item_description, 1, 30), 32) ||
                           RPAD(NVL(x.shipment_mode, '-'), 12) ||
                           RPAD(TO_CHAR(x.scheduled_date, 'YYYY-MM-DD'), 12) ||
                           RPAD(x.status, 11) ||
                           TO_CHAR(x.unit_price, 'FM9990.0000'));
      l_n := l_n + 1;
    END LOOP;
    IF l_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No shipments found for country starting with ''' || p_country || '''.');
    END IF;
  END show_shipments;

  PROCEDURE show_vendor_delays(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('Q2: VENDORS WITH THE HIGHEST DELAY RATE');
    DBMS_OUTPUT.PUT_LINE(RPAD('VENDOR', 48) || RPAD('DELIVERED', 11) ||
                         RPAD('DELAYED', 9) || RPAD('RATE %', 9) || 'AVG DELAY (days)');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 94, '-'));
    FOR x IN (SELECT vendor_name, delivered_shipments, delayed_shipments,
                     delay_rate_pct, avg_delay_days
                FROM v_q2_vendor_delays
               ORDER BY delay_rate_pct DESC
               FETCH FIRST p_rows ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(x.vendor_name, 1, 46), 48) ||
                           RPAD(x.delivered_shipments, 11) || RPAD(x.delayed_shipments, 9) ||
                           RPAD(x.delay_rate_pct, 9) || x.avg_delay_days);
    END LOOP;
  END show_vendor_delays;

  PROCEDURE show_freight(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('Q4: COUNTRIES WITH THE HIGHEST FREIGHT COST (USD)');
    DBMS_OUTPUT.PUT_LINE(RPAD('COUNTRY', 28) || RPAD('SHIPMENTS', 11) ||
                         RPAD('TOTAL FREIGHT', 16) || 'AVERAGE');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 66, '-'));
    FOR x IN (SELECT country_name, shipments_with_freight, total_freight_usd, avg_freight_usd
                FROM v_q4_freight_by_country
               ORDER BY total_freight_usd DESC
               FETCH FIRST p_rows ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(x.country_name, 1, 26), 28) ||
                           RPAD(x.shipments_with_freight, 11) ||
                           RPAD(TO_CHAR(x.total_freight_usd, 'FM999,999,990'), 16) ||
                           TO_CHAR(x.avg_freight_usd, 'FM999,999,990'));
    END LOOP;
  END show_freight;

  PROCEDURE show_price_growth(p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 5) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('Q1: MEDICINES WITH THE BIGGEST PRICE GROWTH');
    DBMS_OUTPUT.PUT_LINE(RPAD('MEDICINE', 52) || RPAD('FIRST', 7) || RPAD('LAST', 7) ||
                         RPAD('FIRST PRICE', 13) || RPAD('LAST PRICE', 12) || 'GROWTH %');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 100, '-'));
    FOR x IN (SELECT item_description, first_year, last_year, first_price, last_price, growth_pct
                FROM v_q1_price_growth
               ORDER BY growth_pct DESC
               FETCH FIRST p_rows ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(x.item_description, 1, 50), 52) ||
                           RPAD(x.first_year, 7) || RPAD(x.last_year, 7) ||
                           RPAD(TO_CHAR(x.first_price, 'FM9990.0000'), 13) ||
                           RPAD(TO_CHAR(x.last_price, 'FM9990.0000'), 12) || x.growth_pct);
    END LOOP;
  END show_price_growth;

  PROCEDURE show_price_vs_inflation(p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('Q5: CORRELATION BETWEEN AVERAGE PRICE AND INFLATION');
    DBMS_OUTPUT.PUT_LINE(RPAD('GROUP', 10) || RPAD('YEARS', 8) || 'CORRELATION');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 30, '-'));
    FOR x IN (SELECT group_code, COUNT(*) AS yrs,
                     ROUND(CORR(avg_price, avg_inflation_pct), 3) AS corr_val
                FROM v_q5_price_vs_inflation
               GROUP BY group_code
              HAVING COUNT(*) >= 5
               ORDER BY group_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(x.group_code, 10) || RPAD(x.yrs, 8) ||
                           NVL(TO_CHAR(x.corr_val, 'FM0.000'), 'n/a'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('(close to 1 = prices rise with inflation, close to 0 = no link)');
  END show_price_vs_inflation;

  PROCEDURE show_forecast(p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    title('Q3: PRICE FORECAST FOR THE NEXT 5 YEARS');
    pkg_forecast.show_forecast(p_username);
  END show_forecast;

  PROCEDURE show_alerts(p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_username, c_all);
    pkg_supply.view_alerts(p_username);
  END show_alerts;

  PROCEDURE show_data_quality(p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_username, c_staff);
    pkg_data_clean.print_report;
  END show_data_quality;

END pkg_app;
/

SHOW ERRORS PACKAGE BODY pkg_app

-- TRY IT (run these one by one, with DBMS Output open):
--   SET SERVEROUTPUT ON
--   EXEC pkg_app.help('pharm1');
--   EXEC pkg_app.show_shipments('pharm1', 'Rwanda', 10);
--   EXEC pkg_app.show_vendor_delays('pharm1');
--   EXEC pkg_app.show_freight('pharm1');
--   EXEC pkg_app.show_price_growth('pharm1');
--   EXEC pkg_app.show_price_vs_inflation('pharm1');
--   EXEC pkg_app.show_forecast('pharm1');
--   EXEC pkg_app.show_alerts('pharm1');
--   EXEC pkg_app.show_data_quality('pharm1');     -- must be refused
--   EXEC pkg_app.show_data_quality('analyst1');   -- allowed
--   EXEC pkg_app.help('old_pharm');               -- inactive: refused
