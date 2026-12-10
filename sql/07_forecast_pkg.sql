-- =====================================================================
-- File 07: prediction package (run after files 01-06 and after loading weather)
-- Predicts DAILY rain (mm) and average temperature (C) with two methods:
--   MOVING_AVERAGE     = mean of the previous 7 days
--   LINEAR_REGRESSION  = straight line fitted on the previous 30 days
-- backtest() predicts every past day using only earlier days, so the two
-- methods can be compared fairly (mean absolute error, MAE).
-- predict_next_day() forecasts the day after the last day of data with the
-- better method and warns users who have outdoor habits there.
-- NOTE: the data is historical, so "next day" means the day after the last
-- date in weather_hourly. Say this clearly in your report.
-- =====================================================================
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE forecast_pkg AS
  PROCEDURE backtest        (p_location IN VARCHAR2, p_min_history IN NUMBER DEFAULT 30);
  PROCEDURE compare_methods (p_location IN VARCHAR2);
  PROCEDURE predict_next_day(p_location IN VARCHAR2, p_method IN VARCHAR2 DEFAULT NULL);
END forecast_pkg;
/

CREATE OR REPLACE PACKAGE BODY forecast_pkg AS

  FUNCTION loc_id (p_location IN VARCHAR2) RETURN NUMBER IS
    v_id locations.location_id%TYPE;
  BEGIN
    SELECT location_id INTO v_id FROM locations WHERE UPPER(location_name) = UPPER(p_location);
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20401, 'Unknown location: ' || p_location);
  END loc_id;

  -- method with the lowest rain error (rain is what the warnings use)
  FUNCTION best_method (p_loc IN NUMBER) RETURN VARCHAR2 IS
    v_m forecast_results.method%TYPE;
  BEGIN
    SELECT method INTO v_m FROM (
      SELECT method, AVG(ABS(predicted_precip - actual_precip)) AS mae
        FROM forecast_results
       WHERE location_id = p_loc AND actual_precip IS NOT NULL AND predicted_precip IS NOT NULL
       GROUP BY method ORDER BY mae
    ) FETCH FIRST 1 ROW ONLY;
    RETURN v_m;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'MOVING_AVERAGE';
  END best_method;

  PROCEDURE backtest (p_location IN VARCHAR2, p_min_history IN NUMBER DEFAULT 30) IS
    v_loc NUMBER := loc_id(p_location);
    v_n   NUMBER;
  BEGIN
    DELETE FROM forecast_results WHERE location_id = v_loc AND actual_precip IS NOT NULL;

    INSERT INTO forecast_results
      (location_id, forecast_date, method, predicted_precip, predicted_temp, actual_precip, actual_temp)
    WITH d AS (
      SELECT obs_day, rain_mm, avg_temp_c,
             obs_day - DATE '2000-01-01' AS x,
             ROW_NUMBER() OVER (ORDER BY obs_day) AS rn
        FROM v_weather_daily WHERE location_id = v_loc
    ), p AS (
      SELECT obs_day, rn, x, rain_mm, avg_temp_c,
             AVG(rain_mm)    OVER (ORDER BY obs_day ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING)  AS ma_rain,
             AVG(avg_temp_c) OVER (ORDER BY obs_day ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING)  AS ma_temp,
             REGR_SLOPE(rain_mm, x)        OVER (ORDER BY obs_day ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING) AS s_r,
             REGR_INTERCEPT(rain_mm, x)    OVER (ORDER BY obs_day ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING) AS i_r,
             REGR_SLOPE(avg_temp_c, x)     OVER (ORDER BY obs_day ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING) AS s_t,
             REGR_INTERCEPT(avg_temp_c, x) OVER (ORDER BY obs_day ROWS BETWEEN 30 PRECEDING AND 1 PRECEDING) AS i_t
        FROM d
    )
    SELECT v_loc, obs_day, 'MOVING_AVERAGE', ROUND(ma_rain, 2), ROUND(ma_temp, 2), rain_mm, avg_temp_c
      FROM p WHERE rn > p_min_history
    UNION ALL
    SELECT v_loc, obs_day, 'LINEAR_REGRESSION',
           ROUND(GREATEST(0, i_r + s_r * x), 2), ROUND(i_t + s_t * x, 2), rain_mm, avg_temp_c
      FROM p WHERE rn > p_min_history;

    v_n := SQL%ROWCOUNT;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Backtest for ' || p_location || ': ' || v_n || ' predictions stored.');
    IF v_n = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No daily weather found. Load the weather data first.');
    END IF;
  END backtest;

  PROCEDURE compare_methods (p_location IN VARCHAR2) IS
    v_loc NUMBER := loc_id(p_location);
    v_best_rain VARCHAR2(30);
    v_best_temp VARCHAR2(30);
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Forecast accuracy for ' || p_location || ' (lower error is better)');
    DBMS_OUTPUT.PUT_LINE(RPAD('METHOD', 20) || RPAD('DAYS', 8) || RPAD('RAIN MAE (mm)', 16) || 'TEMP MAE (C)');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 58, '-'));
    FOR r IN (SELECT method, COUNT(*) AS n,
                     ROUND(AVG(ABS(predicted_precip - actual_precip)), 3) AS mae_r,
                     ROUND(AVG(ABS(predicted_temp - actual_temp)), 3)     AS mae_t
                FROM forecast_results
               WHERE location_id = v_loc AND actual_precip IS NOT NULL
               GROUP BY method ORDER BY method) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.method, 20) || RPAD(r.n, 8) || RPAD(r.mae_r, 16) || r.mae_t);
    END LOOP;
    v_best_rain := best_method(v_loc);
    DBMS_OUTPUT.PUT_LINE('Better method for rain: ' || v_best_rain);
  END compare_methods;

  PROCEDURE predict_next_day (p_location IN VARCHAR2, p_method IN VARCHAR2 DEFAULT NULL) IS
    v_loc    NUMBER := loc_id(p_location);
    v_method VARCHAR2(30) := UPPER(NVL(p_method, best_method(loc_id(p_location))));
    v_last   DATE;
    v_date   DATE;
    v_ma_r NUMBER; v_ma_t NUMBER;
    v_sr NUMBER; v_ir NUMBER; v_st NUMBER; v_it NUMBER;
    v_x    NUMBER;
    v_rain NUMBER; v_temp NUMBER;
    v_warn NUMBER := fn_setting_num('DAILY_RAIN_WARN_MM', 5);

    TYPE t_target IS RECORD (user_id NUMBER, habit_id NUMBER, msg VARCHAR2(400));
    TYPE t_targets IS TABLE OF t_target;
    v_targets t_targets;
  BEGIN
    IF v_method NOT IN ('MOVING_AVERAGE', 'LINEAR_REGRESSION') THEN
      RAISE_APPLICATION_ERROR(-20402, 'Method must be MOVING_AVERAGE or LINEAR_REGRESSION.');
    END IF;
    SELECT MAX(obs_day) INTO v_last FROM v_weather_daily WHERE location_id = v_loc;
    IF v_last IS NULL THEN
      RAISE_APPLICATION_ERROR(-20403, 'No weather data for ' || p_location || '. Load it first.');
    END IF;
    v_date := v_last + 1;
    v_x    := v_date - DATE '2000-01-01';

    SELECT AVG(rain_mm), AVG(avg_temp_c) INTO v_ma_r, v_ma_t FROM (
      SELECT rain_mm, avg_temp_c FROM v_weather_daily
       WHERE location_id = v_loc ORDER BY obs_day DESC FETCH FIRST 7 ROWS ONLY);

    SELECT REGR_SLOPE(rain_mm, x), REGR_INTERCEPT(rain_mm, x),
           REGR_SLOPE(avg_temp_c, x), REGR_INTERCEPT(avg_temp_c, x)
      INTO v_sr, v_ir, v_st, v_it
      FROM (SELECT rain_mm, avg_temp_c, obs_day - DATE '2000-01-01' AS x
              FROM v_weather_daily WHERE location_id = v_loc
             ORDER BY obs_day DESC FETCH FIRST 30 ROWS ONLY);

    IF v_method = 'MOVING_AVERAGE' THEN
      v_rain := ROUND(v_ma_r, 2);  v_temp := ROUND(v_ma_t, 2);
    ELSE
      v_rain := ROUND(GREATEST(0, v_ir + v_sr * v_x), 2);  v_temp := ROUND(v_it + v_st * v_x, 2);
    END IF;

    DELETE FROM forecast_results
     WHERE location_id = v_loc AND forecast_date = v_date AND method = v_method;
    INSERT INTO forecast_results (location_id, forecast_date, method, predicted_precip, predicted_temp)
    VALUES (v_loc, v_date, v_method, v_rain, v_temp);

    DBMS_OUTPUT.PUT_LINE('Forecast for ' || p_location || ' on ' || TO_CHAR(v_date, 'YYYY-MM-DD') ||
                         ' (' || v_method || '): rain ' || v_rain || ' mm, temperature ' || v_temp || ' C');
    DBMS_OUTPUT.PUT_LINE('(The data is historical: this is the day after the last day loaded.)');

    -- warn users with an active outdoor habit and alarm at this location
    IF v_rain >= v_warn THEN
      SELECT DISTINCT h.user_id, h.habit_id,
             SUBSTR('Rain expected on ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' in ' || p_location ||
                    ' (about ' || v_rain || ' mm). Your outdoor habit "' || h.title || '" may be affected.', 1, 400)
        BULK COLLECT INTO v_targets
        FROM habits h JOIN alarms a ON a.habit_id = h.habit_id AND a.is_active = 'Y'
       WHERE h.location_id = v_loc AND h.is_outdoor = 'Y' AND h.status = 'active';

      FORALL i IN 1 .. v_targets.COUNT
        INSERT INTO notifications (user_id, habit_id, notif_type, message)
        VALUES (v_targets(i).user_id, v_targets(i).habit_id, 'WEATHER_WARNING', v_targets(i).msg);
      DBMS_OUTPUT.PUT_LINE('Warnings created: ' || v_targets.COUNT);
    END IF;
    COMMIT;
  END predict_next_day;

END forecast_pkg;
/

-- Typical run (after the weather is loaded):
--   EXEC forecast_pkg.backtest('Kigali');
--   EXEC forecast_pkg.compare_methods('Kigali');
--   EXEC forecast_pkg.predict_next_day('Kigali');
