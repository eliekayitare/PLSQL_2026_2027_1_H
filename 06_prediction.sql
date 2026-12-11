-- =====================================================================
-- 06_prediction.sql  -- forecast of the yearly share of high-sugar products
-- Two methods (linear regression, 3-year moving average) compared by backtest.
-- Run as FOOD_ADMIN.
-- =====================================================================

-- Years with at least 400 products only (earlier years are too small/noisy).
-- Reads the sugar limit from nutrient_limits, so it follows the nutritionist.
CREATE OR REPLACE VIEW v_yearly_share AS
SELECT EXTRACT(YEAR FROM p.added_date) AS yr,
       COUNT(*) AS products,
       ROUND(100 * AVG(CASE WHEN n.sugar_g >
             (SELECT max_g_per_100g FROM nutrient_limits WHERE nutrient_code = 'SUGAR')
             THEN 1 ELSE 0 END), 2) AS share_pct
FROM products p JOIN nutrition_values n ON n.product_id = p.product_id
WHERE p.added_date IS NOT NULL
GROUP BY EXTRACT(YEAR FROM p.added_date)
HAVING COUNT(*) >= 400;

CREATE OR REPLACE PACKAGE prediction_pkg AS
  PROCEDURE run_prediction;
  PROCEDURE show_forecast (p_user IN VARCHAR2);
END prediction_pkg;
/

CREATE OR REPLACE PACKAGE BODY prediction_pkg AS

  -- Method 1: straight-line trend fitted on all earlier years
  FUNCTION linear_fc (p_year NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT REGR_INTERCEPT(share_pct, yr) + REGR_SLOPE(share_pct, yr) * p_year
      INTO v FROM v_yearly_share WHERE yr < p_year;
    RETURN ROUND(GREATEST(0, LEAST(100, v)), 2);
  END linear_fc;

  -- Method 2: average of the previous 3 years
  FUNCTION moving_fc (p_year NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT ROUND(AVG(share_pct), 2) INTO v
      FROM v_yearly_share WHERE yr BETWEEN p_year - 3 AND p_year - 1;
    RETURN v;
  END moving_fc;

  PROCEDURE save_row (p_year NUMBER, p_method VARCHAR2, p_pred NUMBER,
                      p_actual NUMBER, p_kind VARCHAR2) IS
  BEGIN
    INSERT INTO predictions (target_year, method_name, predicted_share,
                             actual_share, abs_error, kind)
    VALUES (p_year, p_method, p_pred, p_actual,
            CASE WHEN p_actual IS NULL THEN NULL ELSE ROUND(ABS(p_pred - p_actual), 2) END,
            p_kind);
  END save_row;

  PROCEDURE run_prediction IS
    v_next NUMBER;
  BEGIN
    DELETE FROM predictions;

    -- backtest: predict each past year using only earlier years
    FOR r IN (SELECT yr, share_pct FROM v_yearly_share WHERE yr >= 2021 ORDER BY yr) LOOP
      save_row(r.yr, 'LINEAR',     linear_fc(r.yr), r.share_pct, 'BACKTEST');
      save_row(r.yr, 'MOVING_AVG', moving_fc(r.yr), r.share_pct, 'BACKTEST');
    END LOOP;

    -- real forecast for the next year
    SELECT MAX(yr) + 1 INTO v_next FROM v_yearly_share;
    save_row(v_next, 'LINEAR',     linear_fc(v_next), NULL, 'FORECAST');
    save_row(v_next, 'MOVING_AVG', moving_fc(v_next), NULL, 'FORECAST');
    COMMIT;
  END run_prediction;

  -- Only a nutritionist reads predictions (from the proposal)
  PROCEDURE show_forecast (p_user IN VARCHAR2) IS
    v_role   roles.role_name%TYPE;
    v_active users.is_active%TYPE;
    v_best   predictions.method_name%TYPE;
    v_fc     NUMBER;
    v_year   NUMBER;
  BEGIN
    BEGIN
      SELECT r.role_name, u.is_active INTO v_role, v_active
      FROM users u JOIN roles r ON r.role_id = u.role_id WHERE u.username = p_user;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('ERROR: User not found.'); RETURN;
    END;
    IF v_active <> 'Y' THEN
      DBMS_OUTPUT.PUT_LINE('ERROR: Your account is inactive. No action is allowed.'); RETURN;
    END IF;
    IF v_role <> 'NUTRITIONIST' THEN
      DBMS_OUTPUT.PUT_LINE('ERROR: Your role is not allowed to do this action.'); RETURN;
    END IF;

    DBMS_OUTPUT.PUT_LINE('--- Backtest: average error (percentage points) ---');
    FOR r IN (SELECT method_name, ROUND(AVG(abs_error), 2) AS mae
              FROM predictions WHERE kind = 'BACKTEST'
              GROUP BY method_name ORDER BY 2) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.method_name, 12) || r.mae);
    END LOOP;

    SELECT method_name INTO v_best FROM (
      SELECT method_name FROM predictions WHERE kind = 'BACKTEST'
      GROUP BY method_name ORDER BY AVG(abs_error)) WHERE ROWNUM = 1;
    SELECT target_year, predicted_share INTO v_year, v_fc
      FROM predictions WHERE kind = 'FORECAST' AND method_name = v_best;

    DBMS_OUTPUT.PUT_LINE('Best method: ' || v_best);
    DBMS_OUTPUT.PUT_LINE('Forecast share of high-sugar products in ' || v_year
                         || ': ' || v_fc || '%');
    IF v_fc >= 20 THEN
      DBMS_OUTPUT.PUT_LINE('WARNING: about 1 in 5 new products is expected to exceed the sugar limit.');
    END IF;
  END show_forecast;

END prediction_pkg;
/

-- View used by Tableau (actual vs forecast)
CREATE OR REPLACE VIEW v_prediction_chart AS
SELECT target_year AS yr, method_name, kind, predicted_share, actual_share
FROM predictions;