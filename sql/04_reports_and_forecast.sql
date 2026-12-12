-- Global Earthquake Monitoring and Risk Alert System
-- Student ID: 29815
-- File 04: questions, text charts, findings and forecast (PL/SQL interface)
-- Run as QUAKE

SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE pkg_reports AS
    PROCEDURE search_events(p_user VARCHAR2, p_region VARCHAR2,
                            p_min_mag NUMBER, p_from DATE, p_to DATE);
    PROCEDURE count_events(p_user VARCHAR2, p_region VARCHAR2,
                           p_from DATE, p_to DATE);
    PROCEDURE top_regions(p_user VARCHAR2);
    PROCEDURE strongest(p_user VARCHAR2, p_from DATE, p_to DATE);
    PROCEDURE yearly_trend(p_user VARCHAR2, p_region VARCHAR2 DEFAULT NULL);
    PROCEDURE high_priority(p_user VARCHAR2);
    PROCEDURE distribution(p_user VARCHAR2, p_region VARCHAR2 DEFAULT NULL);
    PROCEDURE show_history(p_user VARCHAR2);
END pkg_reports;
/

CREATE OR REPLACE PACKAGE BODY pkg_reports AS

    -- Any active user may read
    PROCEDURE check_user(p_user VARCHAR2) IS
        v_active app_users.is_active%TYPE;
    BEGIN
        SELECT is_active INTO v_active
          FROM app_users WHERE username = UPPER(p_user);
        IF v_active = 'N' THEN
            RAISE_APPLICATION_ERROR(-20002, 'This account is inactive.');
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Unknown user: ' || p_user);
    END check_user;

    -- One line of a bar chart
    FUNCTION bar(p_value NUMBER, p_max NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_value = 0 OR p_max = 0 THEN
            RETURN '';
        END IF;
        RETURN RPAD('#', GREATEST(ROUND(p_value / p_max * 40), 1), '#');
    END bar;

    PROCEDURE search_events(p_user VARCHAR2, p_region VARCHAR2,
                            p_min_mag NUMBER, p_from DATE, p_to DATE) IS
    BEGIN
        check_user(p_user);
        IF p_from > p_to THEN
            RAISE_APPLICATION_ERROR(-20040,
                'The start date is after the end date.');
        END IF;
        DBMS_OUTPUT.PUT_LINE('SEARCH RESULTS (first 15)');
        FOR x IN (SELECT e.event_time, e.magnitude, e.place
                    FROM earthquakes e
                    JOIN regions r ON r.region_id = e.region_id
                   WHERE e.is_active = 'Y'
                     AND LOWER(r.region_name)
                         LIKE '%' || LOWER(p_region) || '%'
                     AND e.magnitude >= p_min_mag
                     AND e.event_time >= p_from
                     AND e.event_time < p_to + 1
                   ORDER BY e.event_time DESC
                   FETCH FIRST 15 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(TO_CHAR(x.event_time, 'YYYY-MM-DD HH24:MI')
                || '  M' || x.magnitude || '  ' || x.place);
        END LOOP;
    END search_events;

    -- Question 1
    PROCEDURE count_events(p_user VARCHAR2, p_region VARCHAR2,
                           p_from DATE, p_to DATE) IS
        v_total NUMBER;
    BEGIN
        check_user(p_user);
        SELECT COUNT(*) INTO v_total
          FROM earthquakes e
          JOIN regions r ON r.region_id = e.region_id
         WHERE e.is_active = 'Y'
           AND LOWER(r.region_name) LIKE '%' || LOWER(p_region) || '%'
           AND e.event_time >= p_from
           AND e.event_time < p_to + 1;
        DBMS_OUTPUT.PUT_LINE('Q1. Earthquakes in ' || p_region || ': '
            || v_total);
    END count_events;

    -- Question 2
    PROCEDURE top_regions(p_user VARCHAR2) IS
        v_max NUMBER := 0;
    BEGIN
        check_user(p_user);
        DBMS_OUTPUT.PUT_LINE('Q2. Regions with the most earthquakes');
        FOR x IN (SELECT r.region_name, COUNT(*) AS total
                    FROM earthquakes e
                    JOIN regions r ON r.region_id = e.region_id
                   WHERE e.is_active = 'Y'
                   GROUP BY r.region_name
                   ORDER BY total DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            IF v_max = 0 THEN
                v_max := x.total;
            END IF;
            DBMS_OUTPUT.PUT_LINE(RPAD(x.region_name, 32) ||
                LPAD(x.total, 6) || '  ' || bar(x.total, v_max));
        END LOOP;
    END top_regions;

    -- Question 3
    PROCEDURE strongest(p_user VARCHAR2, p_from DATE, p_to DATE) IS
    BEGIN
        check_user(p_user);
        DBMS_OUTPUT.PUT_LINE('Q3. Strongest earthquakes');
        FOR x IN (SELECT event_time, magnitude, place
                    FROM earthquakes
                   WHERE is_active = 'Y'
                     AND event_time >= p_from
                     AND event_time < p_to + 1
                   ORDER BY magnitude DESC NULLS LAST
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE('M' || x.magnitude || '  ' ||
                TO_CHAR(x.event_time, 'YYYY-MM-DD') || '  ' || x.place);
        END LOOP;
    END strongest;

    -- Question 4
    PROCEDURE yearly_trend(p_user VARCHAR2, p_region VARCHAR2 DEFAULT NULL) IS
        v_max NUMBER;
    BEGIN
        check_user(p_user);
        DBMS_OUTPUT.PUT_LINE('Q4. Earthquakes per year: '
            || NVL(p_region, 'whole world'));
        FOR x IN (SELECT yr, total, MAX(total) OVER () AS top_total
                    FROM (SELECT EXTRACT(YEAR FROM e.event_time) AS yr,
                                 COUNT(*) AS total
                            FROM earthquakes e
                            JOIN regions r ON r.region_id = e.region_id
                           WHERE e.is_active = 'Y'
                             AND e.event_time < DATE '2026-01-01'
                             AND (p_region IS NULL OR LOWER(r.region_name)
                                  LIKE '%' || LOWER(p_region) || '%')
                           GROUP BY EXTRACT(YEAR FROM e.event_time))
                   ORDER BY yr) LOOP
            v_max := x.top_total;
            DBMS_OUTPUT.PUT_LINE(x.yr || LPAD(x.total, 7) || '  ' ||
                bar(x.total, v_max));
        END LOOP;
    END yearly_trend;

    -- Question 5
    PROCEDURE high_priority(p_user VARCHAR2) IS
        v_total NUMBER;
    BEGIN
        check_user(p_user);
        SELECT COUNT(*) INTO v_total FROM alerts;
        DBMS_OUTPUT.PUT_LINE('Q5. High priority events: ' || v_total
            || ' (latest 10 below)');
        FOR x IN (SELECT a.alert_id, a.status, e.event_time,
                         e.magnitude, e.place
                    FROM alerts a
                    JOIN earthquakes e ON e.quake_id = a.quake_id
                   ORDER BY e.event_time DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE('#' || x.alert_id || '  ' ||
                TO_CHAR(x.event_time, 'YYYY-MM-DD') || '  M' ||
                x.magnitude || '  ' || RPAD(x.status, 10) || x.place);
        END LOOP;
    END high_priority;

    -- Question 6
    PROCEDURE distribution(p_user VARCHAR2, p_region VARCHAR2 DEFAULT NULL) IS
        TYPE t_label IS TABLE OF VARCHAR2(30);
        TYPE t_total IS TABLE OF NUMBER;
        v_label t_label;
        v_total t_total;

        PROCEDURE print_chart IS
            v_max NUMBER := 0;
        BEGIN
            FOR i IN 1 .. v_total.COUNT LOOP
                v_max := GREATEST(v_max, v_total(i));
            END LOOP;
            FOR i IN 1 .. v_total.COUNT LOOP
                DBMS_OUTPUT.PUT_LINE(RPAD(v_label(i), 26) ||
                    LPAD(v_total(i), 7) || '  ' || bar(v_total(i), v_max));
            END LOOP;
        END print_chart;
    BEGIN
        check_user(p_user);
        DBMS_OUTPUT.PUT_LINE('Q6. Magnitudes: ' || NVL(p_region, 'world'));
        SELECT band, COUNT(*) BULK COLLECT INTO v_label, v_total
          FROM (SELECT CASE WHEN e.magnitude < 5.5 THEN '1) 5.0 to 5.4'
                            WHEN e.magnitude < 6.0 THEN '2) 5.5 to 5.9'
                            WHEN e.magnitude < 7.0 THEN '3) 6.0 to 6.9'
                            ELSE '4) 7.0 and above' END AS band
                  FROM earthquakes e
                  JOIN regions r ON r.region_id = e.region_id
                 WHERE e.is_active = 'Y' AND e.magnitude IS NOT NULL
                   AND (p_region IS NULL OR LOWER(r.region_name)
                        LIKE '%' || LOWER(p_region) || '%'))
         GROUP BY band ORDER BY band;
        print_chart;

        DBMS_OUTPUT.PUT_LINE('Depths');
        SELECT band, COUNT(*) BULK COLLECT INTO v_label, v_total
          FROM (SELECT CASE WHEN e.depth_km < 70 THEN '1) Shallow (under 70 km)'
                            WHEN e.depth_km < 300 THEN '2) Middle (70 to 299 km)'
                            ELSE '3) Deep (300 km or more)' END AS band
                  FROM earthquakes e
                  JOIN regions r ON r.region_id = e.region_id
                 WHERE e.is_active = 'Y' AND e.depth_km IS NOT NULL
                   AND (p_region IS NULL OR LOWER(r.region_name)
                        LIKE '%' || LOWER(p_region) || '%'))
         GROUP BY band ORDER BY band;
        print_chart;
    END distribution;

    PROCEDURE show_history(p_user VARCHAR2) IS
    BEGIN
        pkg_security.require_role(p_user, 'ADMIN');
        DBMS_OUTPUT.PUT_LINE('LATEST CHANGES');
        FOR x IN (SELECT changed_at, changed_by, table_name, action,
                         record_key, new_value
                    FROM audit_log
                   ORDER BY audit_id DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(TO_CHAR(x.changed_at, 'HH24:MI:SS') || '  ' ||
                x.changed_by || '  ' || x.action || ' ' || x.table_name ||
                '  ' || x.record_key || '  ' || SUBSTR(x.new_value, 1, 40));
        END LOOP;
    END show_history;

END pkg_reports;
/

-- Forecast of how many earthquakes (M5+) will be recorded next month.
-- It estimates a count. It does not say when or where one will happen.
CREATE OR REPLACE PACKAGE pkg_forecast AS
    PROCEDURE run_forecast(p_user VARCHAR2);
END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

    TYPE t_series IS TABLE OF NUMBER;

    -- Method 1: average of the previous 12 months
    FUNCTION moving_average(p_data t_series, p_at PLS_INTEGER) RETURN NUMBER IS
        v_sum NUMBER := 0;
    BEGIN
        FOR i IN p_at - 12 .. p_at - 1 LOOP
            v_sum := v_sum + p_data(i);
        END LOOP;
        RETURN v_sum / 12;
    END moving_average;

    -- Method 2: straight line through the previous 36 months
    FUNCTION linear_trend(p_data t_series, p_at PLS_INTEGER) RETURN NUMBER IS
        c_n     CONSTANT PLS_INTEGER := 36;
        v_x     NUMBER;
        v_y     NUMBER;
        v_sx    NUMBER := 0;
        v_sy    NUMBER := 0;
        v_sxy   NUMBER := 0;
        v_sxx   NUMBER := 0;
        v_slope NUMBER;
    BEGIN
        FOR i IN 1 .. c_n LOOP
            v_x := i;
            v_y := p_data(p_at - c_n + i - 1);
            v_sx := v_sx + v_x;
            v_sy := v_sy + v_y;
            v_sxy := v_sxy + v_x * v_y;
            v_sxx := v_sxx + v_x * v_x;
        END LOOP;
        v_slope := (c_n * v_sxy - v_sx * v_sy) / (c_n * v_sxx - v_sx * v_sx);
        RETURN (v_sy - v_slope * v_sx) / c_n + v_slope * (c_n + 1);
    END linear_trend;

    PROCEDURE run_forecast(p_user VARCHAR2) IS
        v_data   t_series;
        v_err1   NUMBER := 0;
        v_err2   NUMBER := 0;
        v_next1  NUMBER;
        v_next2  NUMBER;
        v_best   NUMBER;
        v_usual  NUMBER := 0;
        v_method VARCHAR2(30);
    BEGIN
        pkg_security.require_role(p_user, 'OFFICER', 'ADMIN');

        -- Monthly totals from January 2010 to December 2025
        SELECT COUNT(e.quake_id)
          BULK COLLECT INTO v_data
          FROM (SELECT ADD_MONTHS(DATE '2010-01-01', LEVEL - 1) AS mon
                  FROM dual CONNECT BY LEVEL <= 192) m
          LEFT JOIN earthquakes e
            ON e.event_time >= m.mon
           AND e.event_time < ADD_MONTHS(m.mon, 1)
           AND e.is_active = 'Y'
         GROUP BY m.mon
         ORDER BY m.mon;

        -- Test both methods on the 12 months of 2025
        FOR i IN 181 .. 192 LOOP
            v_err1 := v_err1 + ABS(moving_average(v_data, i) - v_data(i));
            v_err2 := v_err2 + ABS(linear_trend(v_data, i) - v_data(i));
        END LOOP;
        v_err1 := v_err1 / 12;
        v_err2 := v_err2 / 12;

        v_next1 := moving_average(v_data, 193);
        v_next2 := linear_trend(v_data, 193);

        DELETE FROM predictions WHERE target_month = DATE '2026-01-01';
        INSERT INTO predictions (target_month, method, predicted_count)
        VALUES (DATE '2026-01-01', 'MOVING AVERAGE', v_next1);
        INSERT INTO predictions (target_month, method, predicted_count)
        VALUES (DATE '2026-01-01', 'LINEAR TREND', v_next2);
        COMMIT;

        IF v_err1 <= v_err2 THEN
            v_method := 'Moving average';
            v_best := v_next1;
        ELSE
            v_method := 'Linear trend';
            v_best := v_next2;
        END IF;

        FOR i IN 1 .. v_data.COUNT LOOP
            v_usual := v_usual + v_data(i);
        END LOOP;
        v_usual := v_usual / v_data.COUNT;

        DBMS_OUTPUT.PUT_LINE('FORECAST FOR JANUARY 2026');
        DBMS_OUTPUT.PUT_LINE('Moving average: ' || ROUND(v_next1)
            || '  (average error in 2025: ' || ROUND(v_err1, 1) || ')');
        DBMS_OUTPUT.PUT_LINE('Linear trend:   ' || ROUND(v_next2)
            || '  (average error in 2025: ' || ROUND(v_err2, 1) || ')');
        DBMS_OUTPUT.PUT_LINE('Best method:    ' || v_method);
        DBMS_OUTPUT.PUT_LINE('Usual month:    ' || ROUND(v_usual));
        IF v_best > v_usual THEN
            DBMS_OUTPUT.PUT_LINE('WARNING: activity above usual is expected.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('NOTICE: activity at or below usual.');
        END IF;
    END run_forecast;

END pkg_forecast;
/

-- Answers to the proposal questions
BEGIN
    pkg_reports.count_events('PUBLIC1', 'Japan',
        DATE '2011-01-01', DATE '2011-12-31');
    DBMS_OUTPUT.NEW_LINE;
    pkg_reports.top_regions('PUBLIC1');
    DBMS_OUTPUT.NEW_LINE;
    pkg_reports.strongest('PUBLIC1', DATE '2010-01-01', DATE '2025-12-31');
    DBMS_OUTPUT.NEW_LINE;
    pkg_reports.yearly_trend('PUBLIC1');
    DBMS_OUTPUT.NEW_LINE;
    pkg_reports.high_priority('OFFICER1');
    DBMS_OUTPUT.NEW_LINE;
    pkg_reports.distribution('PUBLIC1');
    DBMS_OUTPUT.NEW_LINE;
    pkg_forecast.run_forecast('OFFICER1');
END;
/

SELECT name, type, line, text FROM user_errors;
