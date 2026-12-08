/* Task 24: 24_sales_forecast_alert.sql
   I use the forecast inside the system. First I add a new rule
   constant to pkg_rules: a month is flagged when its net sales are
   below 85% of the prediction. Then check_month takes a month,
   reads the actual net sales and the prediction from the method that
   had the lower error, and creates an alert when the actual value is
   below that limit. It stops with a clear message if the forecast
   has not been run or if there is no prediction for that month.
   Only users with the RUN_FORECAST permission can use it. */

CREATE OR REPLACE PACKAGE pkg_rules AS
  c_min_quantity         CONSTANT NUMBER := 1;
  c_min_price            CONSTANT NUMBER := 0.01;
  c_large_refund_amount  CONSTANT NUMBER := 500;
  c_high_return_rate_pct CONSTANT NUMBER := 30;
  c_below_forecast_pct   CONSTANT NUMBER := 85;
END pkg_rules;
/

CREATE OR REPLACE PACKAGE pkg_sales_alerts AS
  PROCEDURE check_month (p_user_id IN NUMBER, p_month IN DATE);
END pkg_sales_alerts;
/

CREATE OR REPLACE PACKAGE BODY pkg_sales_alerts AS

  PROCEDURE check_month (p_user_id IN NUMBER, p_month IN DATE) IS
    v_month  DATE := TRUNC(p_month, 'MM');
    v_method prediction_eval.method%TYPE;
    v_actual NUMBER;
    v_pred   NUMBER;
    v_pct    NUMBER;
    v_label  VARCHAR2(10) := TO_CHAR(v_month, 'MON-YYYY');
  BEGIN
    pkg_access.check_access(p_user_id, 'RUN_FORECAST');
    pkg_context.set_user(p_user_id);

    BEGIN
      SELECT method INTO v_method
        FROM prediction_eval ORDER BY mae FETCH FIRST 1 ROWS ONLY;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20022, 'Run the forecast first: no method comparison is stored');
    END;

    BEGIN
      SELECT actual,
             CASE v_method WHEN 'LINEAR_REGRESSION' THEN regression_pred
                           ELSE moving_avg_pred END
        INTO v_actual, v_pred
        FROM v_forecast_backtest
       WHERE sales_month = v_month;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20022, 'No sales data for ' || v_label);
    END;

    IF v_pred IS NULL THEN
      RAISE_APPLICATION_ERROR(-20022, 'No prediction is available for ' || v_label);
    END IF;

    v_pct := ROUND(100 * v_actual / v_pred, 1);

    IF v_pct < pkg_rules.c_below_forecast_pct THEN
      INSERT INTO alerts (alert_type, message)
      VALUES ('SALES_BELOW_FORECAST',
              v_label || ': net sales ' || ROUND(v_actual) || ' are ' || v_pct ||
              '% of the ' || v_method || ' prediction ' || ROUND(v_pred) ||
              ' (limit ' || pkg_rules.c_below_forecast_pct || '%)');
      COMMIT;
      DBMS_OUTPUT.PUT_LINE(v_label || ': ALERT created. Actual is ' || v_pct || '% of the prediction.');
    ELSE
      DBMS_OUTPUT.PUT_LINE(v_label || ': no alert. Actual is ' || v_pct || '% of the prediction.');
    END IF;
  END check_month;

END pkg_sales_alerts;
/