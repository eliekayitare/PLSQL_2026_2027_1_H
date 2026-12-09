/* Task 27: 27_ai_views.sql
   I create the views the AI is allowed to read. They are all
   summaries: months, countries, products, cancellations, forecasts
   and alerts. They hold no individual customer rows. Then I give
   ai_reader the SELECT permission on these views only, and nothing
   else, so the AI can read but never change anything. */

CREATE OR REPLACE VIEW v_ai_monthly_sales AS
SELECT n.sales_month, s.invoices, n.gross_revenue, n.cancelled_value, n.net_revenue
FROM v_monthly_net_sales n
JOIN v_monthly_sales s ON s.sales_month = n.sales_month;

CREATE OR REPLACE VIEW v_ai_country_revenue AS
SELECT country_name, invoices, revenue FROM v_q1_country_revenue;

CREATE OR REPLACE VIEW v_ai_product_revenue AS
SELECT stock_code, description, units_sold, revenue FROM v_q1_product_revenue;

CREATE OR REPLACE VIEW v_ai_product_returns AS
SELECT stock_code, description, bought_qty, returned_qty, return_rate_pct
FROM v_q3_product_returns;

CREATE OR REPLACE VIEW v_ai_cancellations AS
SELECT cancel_month, cancelled_invoices, cancelled_value FROM v_q4_cancellations;

CREATE OR REPLACE VIEW v_ai_forecast AS
SELECT p.pred_month, p.method, p.predicted_net_revenue, e.mae AS method_average_error
FROM sales_predictions p
JOIN prediction_eval e ON e.method = p.method;

CREATE OR REPLACE VIEW v_ai_alerts AS
SELECT alert_type, message, created_at FROM alerts;

GRANT SELECT ON v_ai_monthly_sales   TO ai_reader;
GRANT SELECT ON v_ai_country_revenue TO ai_reader;
GRANT SELECT ON v_ai_product_revenue TO ai_reader;
GRANT SELECT ON v_ai_product_returns TO ai_reader;
GRANT SELECT ON v_ai_cancellations   TO ai_reader;
GRANT SELECT ON v_ai_forecast        TO ai_reader;
GRANT SELECT ON v_ai_alerts          TO ai_reader;