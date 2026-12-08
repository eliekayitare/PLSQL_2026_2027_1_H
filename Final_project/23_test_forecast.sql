/* Task 23: 23_test_forecast.sql
   I look at the backtest view, try the forecast as a customer (must
   be stopped by R2), run it as the returns manager, and then show
   the stored comparison and the predictions for the next 3 months. */

SET SERVEROUTPUT ON
BEGIN
  BEGIN
    pkg_forecast.run_forecast(5);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('Customer: ' || SQLERRM);
  END;
  pkg_forecast.run_forecast(4);
END;
/

SELECT sales_month, actual, moving_avg_pred, regression_pred
FROM v_forecast_backtest ORDER BY sales_month;

SELECT method, test_months, mae FROM prediction_eval ORDER BY mae;

SELECT pred_month, method, predicted_net_revenue
FROM sales_predictions ORDER BY pred_month, method;