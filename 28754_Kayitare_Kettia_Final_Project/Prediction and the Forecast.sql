-- Prediction: next month's orders, two methods compared, and a warning when demand drops.
-- Safe to run again. The last line runs the forecast.
SET DEFINE OFF;
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. the forecast table (created only if it does not exist yet)
BEGIN
  EXECUTE IMMEDIATE 'CREATE TABLE sales_forecast (
    forecast_id       NUMBER GENERATED ALWAYS AS IDENTITY,
    forecast_month    DATE NOT NULL,
    method_name       VARCHAR2(40) NOT NULL,
    predicted_orders  NUMBER(8) NOT NULL,
    backtest_mae      NUMBER(10,2),
    is_selected       CHAR(1) DEFAULT ''N'' NOT NULL,
    created_at        DATE DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_sales_forecast PRIMARY KEY (forecast_id),
    CONSTRAINT ck_forecast_selected CHECK (is_selected IN (''Y'',''N'')),
    CONSTRAINT ck_forecast_orders CHECK (predicted_orders >= 0))';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/

-- 2. all alert types the system uses
ALTER TABLE alerts DROP CONSTRAINT ck_alerts_type;
ALTER TABLE alerts ADD CONSTRAINT ck_alerts_type CHECK (alert_type IN
  ('LATE_DELIVERY','LOW_STOCK','ORDER_RETURNED','HIGH_VALUE_ORDER',
   'PAYMENT_MISMATCH','DEMAND_WARNING','REVIEW_GIVEN'));

-- 3. the monthly history the forecast learns from (test orders left out)
CREATE OR REPLACE VIEW v_orders_by_month_history AS
SELECT TRUNC(order_date, 'MM') AS sales_month, COUNT(*) AS orders
FROM orders WHERE order_id NOT LIKE 'NEW%'
GROUP BY TRUNC(order_date, 'MM');

-- 4. the forecast procedure
CREATE OR REPLACE PROCEDURE run_forecast IS
  v_mae_ma      NUMBER;
  v_mae_lr      NUMBER;
  v_f_ma        NUMBER;
  v_f_lr        NUMBER;
  v_avg6        NUMBER;
  v_last_month  DATE;
  v_next_month  DATE;
  v_sel_name    VARCHAR2(40);
  v_sel_pred    NUMBER;
BEGIN
  -- backtest: predict each of the last 6 months from the months before it
  SELECT ROUND(AVG(ABS(ma_pred - orders)), 2),
         ROUND(AVG(ABS(lr_pred - orders)), 2)
    INTO v_mae_ma, v_mae_lr
    FROM (
      SELECT rn, max_rn, orders,
             AVG(orders) OVER (ORDER BY rn ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING) AS ma_pred,
             GREATEST(0,
               REGR_INTERCEPT(orders, rn) OVER (ORDER BY rn ROWS BETWEEN 6 PRECEDING AND 1 PRECEDING)
             + REGR_SLOPE(orders, rn)     OVER (ORDER BY rn ROWS BETWEEN 6 PRECEDING AND 1 PRECEDING) * rn
             ) AS lr_pred
        FROM (SELECT ROW_NUMBER() OVER (ORDER BY sales_month) AS rn,
                     COUNT(*) OVER () AS max_rn,
                     orders
                FROM v_orders_by_month_history)
    )
   WHERE rn > max_rn - 6;

  -- forecast for the next month, from the last 6 months
  SELECT ROUND(AVG(CASE WHEN back <= 3 THEN orders END)),
         GREATEST(0, ROUND(REGR_INTERCEPT(orders, -back))),
         ROUND(AVG(orders), 1)
    INTO v_f_ma, v_f_lr, v_avg6
    FROM (SELECT orders, ROW_NUMBER() OVER (ORDER BY sales_month DESC) AS back
            FROM v_orders_by_month_history)
   WHERE back <= 6;

  SELECT MAX(sales_month) INTO v_last_month FROM v_orders_by_month_history;
  v_next_month := ADD_MONTHS(v_last_month, 1);

  IF v_mae_lr < v_mae_ma THEN
    v_sel_name := 'Linear trend (6 months)';  v_sel_pred := v_f_lr;
  ELSE
    v_sel_name := '3-month moving average';   v_sel_pred := v_f_ma;
  END IF;

  DELETE FROM sales_forecast WHERE forecast_month = v_next_month;
  INSERT INTO sales_forecast (forecast_month, method_name, predicted_orders, backtest_mae, is_selected)
  VALUES (v_next_month, '3-month moving average', v_f_ma, v_mae_ma,
          CASE WHEN v_sel_name = '3-month moving average' THEN 'Y' ELSE 'N' END);
  INSERT INTO sales_forecast (forecast_month, method_name, predicted_orders, backtest_mae, is_selected)
  VALUES (v_next_month, 'Linear trend (6 months)', v_f_lr, v_mae_lr,
          CASE WHEN v_sel_name = 'Linear trend (6 months)' THEN 'Y' ELSE 'N' END);

  -- use the prediction: one warning, replaced each run, when demand is expected to fall sharply
  DELETE FROM alerts WHERE alert_type = 'DEMAND_WARNING';
  IF v_sel_pred < pkg_rules.c_warning_ratio * v_avg6 THEN
    INSERT INTO alerts (alert_type, message)
    VALUES ('DEMAND_WARNING',
            'Demand warning: ' || TO_CHAR(v_next_month, 'Mon YYYY') || ' is forecast at ' ||
            v_sel_pred || ' orders, below half of the 6-month average (' || v_avg6 || ').');
  END IF;
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Backtest error, moving average : ' || v_mae_ma);
  DBMS_OUTPUT.PUT_LINE('Backtest error, linear trend   : ' || v_mae_lr);
  DBMS_OUTPUT.PUT_LINE('Forecast for ' || TO_CHAR(v_next_month, 'Mon YYYY') || ' (moving average): ' || v_f_ma);
  DBMS_OUTPUT.PUT_LINE('Forecast for ' || TO_CHAR(v_next_month, 'Mon YYYY') || ' (linear trend)  : ' || v_f_lr);
  DBMS_OUTPUT.PUT_LINE('Selected method: ' || v_sel_name);
END run_forecast;
/

EXEC run_forecast;