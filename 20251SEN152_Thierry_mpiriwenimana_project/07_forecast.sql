-- =====================================================================
-- 07_forecast.sql  - run as PHARMA with F5 (Run Script)
-- Price forecast for the next 5 years, following the course guideline:
--   * split by DATE: older years train, the 3 newest years test
--   * two methods on the same train and test years:
--       LINEAR_REG  straight line through the yearly average prices
--       MOVING_AVG  average of the last 3 training years (flat line)
--   * three measures on the test years: MAE, RMSE, R2 (and MAE on train)
--   * the better method (lower RMSE) is re-trained on ALL years and used
--   * the prediction is USED: a FORECAST_RISE alert when the price is
--     expected to rise more than a limit (default 10%)
-- Only product groups with 8+ years of 10+ shipments are forecast.
-- =====================================================================

-- ---------------------------------------------------------------------
-- PART 1: table upgrade. Run ONCE. If it says "already exists" or
-- "column ... already", ignore those messages (a fresh install of the
-- new 01_tables.sql already has them).
-- ---------------------------------------------------------------------
ALTER TABLE price_forecasts ADD (rmse NUMBER(12,4), r2 NUMBER(12,4),
                                 train_mae NUMBER(12,4),
                                 is_best CHAR(1) DEFAULT 'N' NOT NULL);
ALTER TABLE price_forecasts ADD CONSTRAINT ck_fc_best CHECK (is_best IN ('Y','N'));
ALTER TABLE price_forecasts ADD CONSTRAINT uq_forecast
  UNIQUE (group_code, forecast_year, method);

CREATE TABLE forecast_backtest (
  backtest_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  group_code      VARCHAR2(10) NOT NULL,
  yr              NUMBER(4)    NOT NULL,
  actual_price    NUMBER(12,4) NOT NULL,
  pred_linear     NUMBER(12,4),
  pred_moving_avg NUMBER(12,4),
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_backtest PRIMARY KEY (backtest_id),
  CONSTRAINT fk_bt_group FOREIGN KEY (group_code) REFERENCES product_groups(group_code)
);

-- ---------------------------------------------------------------------
-- PART 2: the package
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_forecast AS
  -- ANALYST or ADMIN. p_alert_pct: rise (%) over 5 years that raises an alert
  PROCEDURE run_forecast(p_username IN VARCHAR2, p_alert_pct IN NUMBER DEFAULT 10);
  -- everyone with an active account (ADMIN, ANALYST, PHARMACIST)
  PROCEDURE show_forecast(p_username IN VARCHAR2);
END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

  c_test_years CONSTANT PLS_INTEGER := 3;
  c_min_price  CONSTANT NUMBER := 0.0001;

  PROCEDURE process_group(p_group IN VARCHAR2, p_uid IN NUMBER,
                          p_alert_pct IN NUMBER) IS
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    a_yr t_num;
    a_pr t_num;
    n        PLS_INTEGER := 0;
    n_train  PLS_INTEGER;

    -- model trained on the training years only
    a_l NUMBER;  b_l NUMBER;  flat_m NUMBER;
    -- scores
    l_tr_mae NUMBER;  m_tr_mae NUMBER;
    l_mae NUMBER;  l_rmse NUMBER;  l_r2 NUMBER;
    m_mae NUMBER;  m_rmse NUMBER;  m_r2 NUMBER;
    d1 NUMBER;  d2 NUMBER;
    -- model re-trained on all years
    a_all NUMBER;  b_all NUMBER;  flat_all NUMBER;

    l_best      VARCHAR2(20);
    l_year      NUMBER;
    l_pred_lin  NUMBER;
    l_final_lin NUMBER;
    l_final     NUMBER;
    l_last      NUMBER;
    l_rise      NUMBER;
    l_sum       NUMBER;

    -- least squares line through points p_from .. p_to
    PROCEDURE fit(p_from IN PLS_INTEGER, p_to IN PLS_INTEGER,
                  p_a OUT NUMBER, p_b OUT NUMBER) IS
      cnt NUMBER := 0;  sx NUMBER := 0;  sy NUMBER := 0;
      sxy NUMBER := 0;  sxx NUMBER := 0;  den NUMBER;
    BEGIN
      FOR i IN p_from .. p_to LOOP
        cnt := cnt + 1;
        sx  := sx + a_yr(i);
        sy  := sy + a_pr(i);
        sxy := sxy + a_yr(i) * a_pr(i);
        sxx := sxx + a_yr(i) * a_yr(i);
      END LOOP;
      den := cnt * sxx - sx * sx;
      IF den = 0 THEN
        p_b := 0;
      ELSE
        p_b := (cnt * sxy - sx * sy) / den;
      END IF;
      p_a := (sy - p_b * sx) / cnt;
    END fit;

    -- average of the last 3 points up to p_to
    FUNCTION avg_last3(p_to IN PLS_INTEGER) RETURN NUMBER IS
      s NUMBER := 0;
    BEGIN
      FOR i IN p_to - 2 .. p_to LOOP
        s := s + a_pr(i);
      END LOOP;
      RETURN s / 3;
    END avg_last3;

    -- MAE, RMSE and R2 of a model on points p_from .. p_to
    PROCEDURE score(p_line IN BOOLEAN, p_a IN NUMBER, p_b IN NUMBER, p_flat IN NUMBER,
                    p_from IN PLS_INTEGER, p_to IN PLS_INTEGER,
                    p_mae OUT NUMBER, p_rmse OUT NUMBER, p_r2 OUT NUMBER) IS
      e NUMBER;  sae NUMBER := 0;  sse NUMBER := 0;  sst NUMBER := 0;
      mean_y NUMBER := 0;  k NUMBER := 0;  pred NUMBER;
    BEGIN
      FOR i IN p_from .. p_to LOOP
        mean_y := mean_y + a_pr(i);
        k := k + 1;
      END LOOP;
      mean_y := mean_y / k;
      FOR i IN p_from .. p_to LOOP
        IF p_line THEN
          pred := p_a + p_b * a_yr(i);
        ELSE
          pred := p_flat;
        END IF;
        e   := a_pr(i) - pred;
        sae := sae + ABS(e);
        sse := sse + e * e;
        sst := sst + (a_pr(i) - mean_y) * (a_pr(i) - mean_y);
      END LOOP;
      p_mae  := sae / k;
      p_rmse := SQRT(sse / k);
      IF sst = 0 THEN
        p_r2 := NULL;
      ELSE
        p_r2 := 1 - sse / sst;
      END IF;
    END score;

  BEGIN
    FOR x IN (SELECT yr, avg_price FROM v_yearly_prices
               WHERE group_code = p_group AND n_shipments >= 10
               ORDER BY yr) LOOP
      n := n + 1;
      a_yr(n) := x.yr;
      a_pr(n) := x.avg_price;
    END LOOP;

    n_train := n - c_test_years;

    -- 1. train on the older years, test on the newest years
    fit(1, n_train, a_l, b_l);
    flat_m := avg_last3(n_train);

    score(TRUE,  a_l, b_l, NULL,   n_train + 1, n, l_mae, l_rmse, l_r2);
    score(FALSE, NULL, NULL, flat_m, n_train + 1, n, m_mae, m_rmse, m_r2);
    score(TRUE,  a_l, b_l, NULL,   1, n_train, l_tr_mae, d1, d2);
    score(FALSE, NULL, NULL, flat_m, 1, n_train, m_tr_mae, d1, d2);

    -- 2. the better method on the test years (lower RMSE) wins
    IF l_rmse <= m_rmse THEN
      l_best := 'LINEAR_REG';
    ELSE
      l_best := 'MOVING_AVG';
    END IF;

    -- save actual against predicted for the test years (for the chart)
    FOR i IN n_train + 1 .. n LOOP
      INSERT INTO forecast_backtest (group_code, yr, actual_price, pred_linear, pred_moving_avg)
      VALUES (p_group, a_yr(i), ROUND(a_pr(i), 4),
              ROUND(GREATEST(a_l + b_l * a_yr(i), c_min_price), 4),
              ROUND(flat_m, 4));
    END LOOP;

    -- 3. re-train on all years and forecast the next 5 years
    fit(1, n, a_all, b_all);
    flat_all := avg_last3(n);

    FOR fy IN 1 .. 5 LOOP
      l_year     := a_yr(n) + fy;
      l_pred_lin := GREATEST(a_all + b_all * l_year, c_min_price);

      INSERT INTO price_forecasts (group_code, forecast_year, method, predicted_price,
                                   mae, rmse, r2, train_mae, is_best, created_by)
      VALUES (p_group, l_year, 'LINEAR_REG', ROUND(l_pred_lin, 4),
              ROUND(l_mae, 4), ROUND(l_rmse, 4), ROUND(l_r2, 4), ROUND(l_tr_mae, 4),
              CASE WHEN l_best = 'LINEAR_REG' THEN 'Y' ELSE 'N' END, p_uid);

      INSERT INTO price_forecasts (group_code, forecast_year, method, predicted_price,
                                   mae, rmse, r2, train_mae, is_best, created_by)
      VALUES (p_group, l_year, 'MOVING_AVG', ROUND(GREATEST(flat_all, c_min_price), 4),
              ROUND(m_mae, 4), ROUND(m_rmse, 4), ROUND(m_r2, 4), ROUND(m_tr_mae, 4),
              CASE WHEN l_best = 'MOVING_AVG' THEN 'Y' ELSE 'N' END, p_uid);

      IF fy = 5 THEN
        l_final_lin := l_pred_lin;
      END IF;
    END LOOP;

    -- 4. USE the prediction: alert when the price is expected to rise too much
    IF l_best = 'LINEAR_REG' THEN
      l_final := l_final_lin;
    ELSE
      l_final := GREATEST(flat_all, c_min_price);
    END IF;
    l_last := a_pr(n);
    IF l_last > 0 THEN
      l_rise := (l_final - l_last) / l_last * 100;
      IF l_rise >= p_alert_pct THEN
        INSERT INTO alerts (alert_type, message, severity)
        VALUES ('FORECAST_RISE',
                SUBSTR('Forecast: the average unit price of ' || p_group ||
                       ' is expected to rise ' || ROUND(l_rise, 1) || '% by ' ||
                       (a_yr(n) + 5) || ' (model: ' || l_best || ').', 1, 400),
                'MEDIUM');
      END IF;
    END IF;

    DBMS_OUTPUT.PUT_LINE(RPAD(p_group, 6) ||
      ' LINEAR_REG: MAE=' || ROUND(l_mae, 4) || ' RMSE=' || ROUND(l_rmse, 4) ||
      ' R2=' || NVL(TO_CHAR(ROUND(l_r2, 3)), 'n/a') || ' | MOVING_AVG: MAE=' ||
      ROUND(m_mae, 4) || ' RMSE=' || ROUND(m_rmse, 4) ||
      ' R2=' || NVL(TO_CHAR(ROUND(m_r2, 3)), 'n/a') || '  -> best: ' || l_best);
  END process_group;

  PROCEDURE run_forecast(p_username IN VARCHAR2, p_alert_pct IN NUMBER DEFAULT 10) IS
    l_uid    NUMBER;
    l_groups PLS_INTEGER := 0;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST');
    l_uid := pkg_security.get_user_id(p_username);

    DELETE FROM forecast_backtest;
    DELETE FROM price_forecasts;
    DELETE FROM alerts WHERE alert_type = 'FORECAST_RISE' AND status = 'OPEN';

    DBMS_OUTPUT.PUT_LINE('===== FORECAST (train on older years, test on the newest 3) =====');
    FOR g IN (SELECT group_code FROM v_yearly_prices
               WHERE n_shipments >= 10
               GROUP BY group_code
              HAVING COUNT(*) >= 8
               ORDER BY group_code) LOOP
      process_group(g.group_code, l_uid, p_alert_pct);
      l_groups := l_groups + 1;
    END LOOP;

    IF l_groups = 0 THEN
      RAISE_APPLICATION_ERROR(-20111,
        'Not enough yearly data to forecast (need 8 years with 10 or more shipments).');
    END IF;

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      RAISE;
  END run_forecast;

  PROCEDURE show_forecast(p_username IN VARCHAR2) IS
    l_found BOOLEAN := FALSE;
  BEGIN
    pkg_security.check_access(p_username, 'ADMIN,ANALYST,PHARMACIST');
    FOR g IN (SELECT DISTINCT group_code FROM price_forecasts ORDER BY group_code) LOOP
      l_found := TRUE;
      DBMS_OUTPUT.PUT_LINE('--- ' || g.group_code || ' ---');
      FOR f IN (SELECT forecast_year, method, predicted_price, rmse
                  FROM price_forecasts
                 WHERE group_code = g.group_code AND is_best = 'Y'
                 ORDER BY forecast_year) LOOP
        DBMS_OUTPUT.PUT_LINE(f.forecast_year || '  predicted average price ' ||
                             TO_CHAR(f.predicted_price, 'FM990.0000') ||
                             '  (' || f.method || ', test RMSE ' ||
                             TO_CHAR(f.rmse, 'FM990.0000') || ')');
      END LOOP;
    END LOOP;
    IF NOT l_found THEN
      DBMS_OUTPUT.PUT_LINE('No forecast yet. Ask an ANALYST to run pkg_forecast.run_forecast.');
    END IF;
  END show_forecast;

END pkg_forecast;
/

-- ---------------------------------------------------------------------
-- PART 3: views (Q3 and the chart data)
-- ---------------------------------------------------------------------
-- Q3: projected 5-year price, best method only
CREATE OR REPLACE VIEW v_q3_forecast AS
SELECT group_code, forecast_year, method, predicted_price, mae, rmse, r2
  FROM price_forecasts
 WHERE is_best = 'Y';

-- Both methods side by side with their scores
CREATE OR REPLACE VIEW v_forecast_compare AS
SELECT DISTINCT group_code, method, train_mae, mae AS test_mae, rmse AS test_rmse,
       r2 AS test_r2, is_best
  FROM price_forecasts;

-- Actual against predicted on the test years
CREATE OR REPLACE VIEW v_forecast_backtest AS
SELECT group_code, yr, actual_price, pred_linear, pred_moving_avg
  FROM forecast_backtest;

SHOW ERRORS PACKAGE BODY pkg_forecast
