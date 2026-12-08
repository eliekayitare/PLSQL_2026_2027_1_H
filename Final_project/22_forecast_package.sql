/* Task 22: 22_forecast_package.sql
   I forecast monthly net revenue with two methods and compare them
   on the same test months, the last six (June to November 2011).
   For each test month, both methods use only the months before it:
   the moving average is the average of the previous 3 months, and the
   linear regression is the best straight line through all previous
   months, extended one step. The view v_forecast_backtest shows the
   actual value next to both predictions. run_forecast stores each
   method's average error (MAE, the average gap between prediction
   and reality) in prediction_eval, then predicts the next 3 months
   (December 2011 to February 2012) with both methods. Only users
   with the RUN_FORECAST permission can run it. */

CREATE TABLE prediction_eval (
  method        VARCHAR2(30),
  test_months   NUMBER NOT NULL,
  mae           NUMBER(14,2) NOT NULL,
  evaluated_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_prediction_eval PRIMARY KEY (method),
  CONSTRAINT ck_eval_method CHECK (method IN ('MOVING_AVG_3M', 'LINEAR_REGRESSION'))
);

CREATE TABLE sales_predictions (
  pred_month             DATE,
  method                 VARCHAR2(30),
  predicted_net_revenue  NUMBER(14,2) NOT NULL,
  created_at             TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_sales_predictions PRIMARY KEY (pred_month, method),
  CONSTRAINT ck_pred_method CHECK (method IN ('MOVING_AVG_3M', 'LINEAR_REGRESSION'))
);

INSERT INTO role_permissions (role_id, action_name)
SELECT role_id, 'RUN_FORECAST' FROM roles WHERE role_name IN ('RETURNS_MANAGER', 'ADMIN');
COMMIT;

CREATE OR REPLACE VIEW v_forecast_backtest AS
WITH m AS (
  SELECT sales_month, net_revenue,
         ROW_NUMBER() OVER (ORDER BY sales_month) AS n
  FROM v_monthly_net_sales
)
SELECT sales_month, n,
       net_revenue AS actual,
       ROUND(AVG(net_revenue) OVER (ORDER BY n ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING), 2)
         AS moving_avg_pred,
       ROUND(REGR_SLOPE(net_revenue, n) OVER (ORDER BY n ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) * n
           + REGR_INTERCEPT(net_revenue, n) OVER (ORDER BY n ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 2)
         AS regression_pred
FROM m;

CREATE OR REPLACE PACKAGE pkg_forecast AS
  PROCEDURE run_forecast (p_user_id IN NUMBER);
END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

  PROCEDURE run_forecast (p_user_id IN NUMBER) IS
    TYPE t_nums IS TABLE OF NUMBER;
    v_vals       t_nums;
    v_cnt        PLS_INTEGER;
    v_slope      NUMBER;
    v_icpt       NUMBER;
    v_last_month DATE;
    v_ma         NUMBER;
    v_best       prediction_eval.method%TYPE;
  BEGIN
    pkg_access.check_access(p_user_id, 'RUN_FORECAST');
    pkg_context.set_user(p_user_id);

    DELETE FROM sales_predictions;
    DELETE FROM prediction_eval;

    INSERT INTO prediction_eval (method, test_months, mae)
    SELECT 'MOVING_AVG_3M', COUNT(*), ROUND(AVG(ABS(actual - moving_avg_pred)), 2)
      FROM v_forecast_backtest WHERE n >= 7
    UNION ALL
    SELECT 'LINEAR_REGRESSION', COUNT(*), ROUND(AVG(ABS(actual - regression_pred)), 2)
      FROM v_forecast_backtest WHERE n >= 7;

    SELECT net_revenue BULK COLLECT INTO v_vals
      FROM v_monthly_net_sales ORDER BY sales_month;
    v_cnt := v_vals.COUNT;

    SELECT MAX(sales_month) INTO v_last_month FROM v_monthly_net_sales;

    SELECT REGR_SLOPE(net_revenue, n), REGR_INTERCEPT(net_revenue, n)
      INTO v_slope, v_icpt
      FROM (SELECT net_revenue, ROW_NUMBER() OVER (ORDER BY sales_month) AS n
              FROM v_monthly_net_sales);

    FOR i IN 1 .. 3 LOOP
      v_vals.EXTEND;
      v_ma := ROUND((v_vals(v_cnt + i - 1) + v_vals(v_cnt + i - 2) + v_vals(v_cnt + i - 3)) / 3, 2);
      v_vals(v_cnt + i) := v_ma;

      INSERT INTO sales_predictions (pred_month, method, predicted_net_revenue)
      VALUES (ADD_MONTHS(v_last_month, i), 'MOVING_AVG_3M', v_ma);

      INSERT INTO sales_predictions (pred_month, method, predicted_net_revenue)
      VALUES (ADD_MONTHS(v_last_month, i), 'LINEAR_REGRESSION',
              ROUND(v_slope * (v_cnt + i) + v_icpt, 2));
    END LOOP;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Method comparison on the same test months:');
    FOR e IN (SELECT method, test_months, mae FROM prediction_eval ORDER BY mae) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || e.method || ' | test months ' || e.test_months ||
                           ' | average error ' || e.mae);
    END LOOP;

    SELECT method INTO v_best FROM prediction_eval ORDER BY mae FETCH FIRST 1 ROWS ONLY;
    DBMS_OUTPUT.PUT_LINE('More accurate method: ' || v_best);
  END run_forecast;

END pkg_forecast;
/