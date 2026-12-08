/* Task 20: 20_analytics_views.sql
   I create one view for each question in my proposal so the charts,
   the findings and the AI feature can all read from them. Revenue
   counts only active invoices. In this dataset a cancelled invoice is
   how a return shows up, so I treat the quantity on cancelled
   invoices as the returned quantity and compare it with the quantity
   bought on active invoices to get a return rate. All views use only
   invoices dated before 2012, which leaves out my own test invoices
   from today. The monthly sales view also stops at November 2011,
   because December 2011 only has 9 days of data and would look like
   a false drop in sales. */

CREATE OR REPLACE VIEW v_monthly_sales AS
SELECT TRUNC(invoice_date, 'MM') AS sales_month,
       COUNT(*) AS invoices,
       ROUND(SUM(total_amount), 2) AS revenue
FROM invoices
WHERE status = 'ACTIVE'
  AND invoice_date < DATE '2011-12-01'
GROUP BY TRUNC(invoice_date, 'MM');

CREATE OR REPLACE VIEW v_q1_country_revenue AS
SELECT co.country_name,
       COUNT(*) AS invoices,
       ROUND(SUM(i.total_amount), 2) AS revenue
FROM invoices i
JOIN customers c  ON c.customer_id = i.customer_id
JOIN countries co ON co.country_id = c.country_id
WHERE i.status = 'ACTIVE' AND i.invoice_date < DATE '2012-01-01'
GROUP BY co.country_name;

CREATE OR REPLACE VIEW v_q1_product_revenue AS
SELECT p.stock_code, p.description,
       SUM(l.quantity) AS units_sold,
       ROUND(SUM(l.quantity * l.unit_price), 2) AS revenue
FROM invoice_lines l
JOIN invoices i ON i.invoice_no = l.invoice_no
JOIN products p ON p.stock_code = l.stock_code
WHERE i.status = 'ACTIVE' AND i.invoice_date < DATE '2012-01-01'
GROUP BY p.stock_code, p.description;

CREATE OR REPLACE VIEW v_q2_customer_returns AS
SELECT c.customer_id, co.country_name,
       SUM(CASE WHEN i.status = 'ACTIVE'    THEN l.quantity ELSE 0 END) AS bought_qty,
       SUM(CASE WHEN i.status = 'CANCELLED' THEN l.quantity ELSE 0 END) AS returned_qty,
       ROUND(100 * SUM(CASE WHEN i.status = 'CANCELLED' THEN l.quantity ELSE 0 END)
             / NULLIF(SUM(CASE WHEN i.status = 'ACTIVE' THEN l.quantity ELSE 0 END), 0), 1)
             AS return_rate_pct
FROM customers c
JOIN countries co ON co.country_id = c.country_id
JOIN invoices i   ON i.customer_id = c.customer_id
JOIN invoice_lines l ON l.invoice_no = i.invoice_no
WHERE i.invoice_date < DATE '2012-01-01'
GROUP BY c.customer_id, co.country_name;

CREATE OR REPLACE VIEW v_q3_product_returns AS
SELECT p.stock_code, p.description,
       SUM(CASE WHEN i.status = 'ACTIVE'    THEN l.quantity ELSE 0 END) AS bought_qty,
       SUM(CASE WHEN i.status = 'CANCELLED' THEN l.quantity ELSE 0 END) AS returned_qty,
       ROUND(100 * SUM(CASE WHEN i.status = 'CANCELLED' THEN l.quantity ELSE 0 END)
             / NULLIF(SUM(CASE WHEN i.status = 'ACTIVE' THEN l.quantity ELSE 0 END), 0), 1)
             AS return_rate_pct
FROM products p
JOIN invoice_lines l ON l.stock_code = p.stock_code
JOIN invoices i      ON i.invoice_no = l.invoice_no
WHERE i.invoice_date < DATE '2012-01-01'
GROUP BY p.stock_code, p.description;

CREATE OR REPLACE VIEW v_q4_cancellations AS
SELECT TRUNC(invoice_date, 'MM') AS cancel_month,
       COUNT(*) AS cancelled_invoices,
       ROUND(SUM(total_amount), 2) AS cancelled_value
FROM invoices
WHERE status = 'CANCELLED' AND invoice_date < DATE '2012-01-01'
GROUP BY TRUNC(invoice_date, 'MM');

SELECT * FROM v_monthly_sales ORDER BY sales_month;
SELECT * FROM v_q1_country_revenue ORDER BY revenue DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM v_q1_product_revenue ORDER BY revenue DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM v_q2_customer_returns WHERE bought_qty >= 500
 ORDER BY return_rate_pct DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM v_q3_product_returns WHERE bought_qty >= 500
 ORDER BY return_rate_pct DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM v_q4_cancellations ORDER BY cancel_month;