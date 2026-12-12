-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 07: monthly trend (question 4) and officer risk summary
-- Run as QUAKE

SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE pkg_insights AS
    PROCEDURE monthly_trend(p_user VARCHAR2, p_region VARCHAR2,
                            p_year NUMBER);
    PROCEDURE risk_summary(p_officer VARCHAR2,
                           p_as_of DATE DEFAULT DATE '2025-12-31');
END pkg_insights;
/

CREATE OR REPLACE PACKAGE BODY pkg_insights AS

    PROCEDURE monthly_trend(p_user VARCHAR2, p_region VARCHAR2,
                            p_year NUMBER) IS
        v_active NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_active FROM app_users
         WHERE username = UPPER(p_user) AND is_active = 'Y';
        IF v_active = 0 THEN
            RAISE_APPLICATION_ERROR(-20060, 'Unknown or inactive user.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('Earthquakes per month in ' || p_region
            || ', ' || p_year);
        FOR x IN (SELECT m.mon, COUNT(q.event_time) AS total
                    FROM (SELECT LEVEL AS mon FROM dual
                          CONNECT BY LEVEL <= 12) m
                    LEFT JOIN (SELECT e.event_time
                                 FROM earthquakes e
                                 JOIN regions r ON r.region_id = e.region_id
                                WHERE e.is_active = 'Y'
                                  AND LOWER(r.region_name)
                                      LIKE '%' || LOWER(p_region) || '%'
                                  AND EXTRACT(YEAR FROM e.event_time) = p_year) q
                      ON EXTRACT(MONTH FROM q.event_time) = m.mon
                   GROUP BY m.mon
                   ORDER BY m.mon) LOOP
            DBMS_OUTPUT.PUT_LINE(
                TO_CHAR(TO_DATE(x.mon, 'MM'), 'Mon') || LPAD(x.total, 6)
                || '  ' || RPAD('#', LEAST(x.total, 60), '#'));
        END LOOP;
    END monthly_trend;

    PROCEDURE risk_summary(p_officer VARCHAR2,
                           p_as_of DATE DEFAULT DATE '2025-12-31') IS
        v_open NUMBER;
    BEGIN
        pkg_security.require_role(p_officer, 'OFFICER');

        SELECT COUNT(*) INTO v_open FROM alerts WHERE status = 'OPEN';

        DBMS_OUTPUT.PUT_LINE('RISK SUMMARY up to '
            || TO_CHAR(p_as_of, 'YYYY-MM-DD'));
        DBMS_OUTPUT.PUT_LINE('Alerts still open: ' || v_open);
        DBMS_OUTPUT.PUT_LINE('Clusters (10 or more events in 30 days):');

        FOR x IN (SELECT r.region_name, COUNT(*) AS total,
                         MAX(e.magnitude) AS strongest
                    FROM earthquakes e
                    JOIN regions r ON r.region_id = e.region_id
                   WHERE e.is_active = 'Y'
                     AND e.event_time >= p_as_of - 29
                     AND e.event_time < p_as_of + 1
                   GROUP BY r.region_name
                  HAVING COUNT(*) >= 10
                   ORDER BY total DESC) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || RPAD(x.region_name, 30) ||
                LPAD(x.total, 4) || ' events, strongest M' || x.strongest);
        END LOOP;
    END risk_summary;

END pkg_insights;
/

BEGIN
    pkg_insights.monthly_trend('PUBLIC1', 'Japan', 2011);
    DBMS_OUTPUT.NEW_LINE;
    pkg_insights.risk_summary('OFFICER1');
END;
/

SELECT name, type, line, text FROM user_errors;
