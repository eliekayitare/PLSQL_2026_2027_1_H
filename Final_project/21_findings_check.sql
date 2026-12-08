/* Task 21: 21_findings_checks.sql
   I check my findings before I write them down. First I get the
   exact share of revenue and the average invoice size for the top
   countries (up to 9 December 2011). Then I list the lines with
   50,000 or more units, to confirm the two huge orders. Last I create
   a net monthly sales view: active revenue minus the value of
   invoices cancelled in the same month. I will use it for the
   forecast, because a cancellation in this dataset is a separate
   invoice that does not point back to the original sale. */

SELECT country_name, invoices, revenue,
       ROUND(100 * revenue / SUM(revenue) OVER (), 1) AS pct_of_revenue,
       ROUND(revenue / invoices) AS avg_invoice
FROM v_q1_country_revenue
ORDER BY revenue DESC
FETCH FIRST 5 ROWS ONLY;

SELECT i.invoice_no, i.customer_id, i.invoice_date, i.status,
       l.stock_code, l.quantity, l.unit_price
FROM invoice_lines l JOIN invoices i ON i.invoice_no = l.invoice_no
WHERE l.quantity >= 50000
ORDER BY i.invoice_date;

CREATE OR REPLACE VIEW v_monthly_net_sales AS
SELECT s.sales_month,
       s.revenue AS gross_revenue,
       NVL(c.cancelled_value, 0) AS cancelled_value,
       s.revenue - NVL(c.cancelled_value, 0) AS net_revenue
FROM v_monthly_sales s
LEFT JOIN v_q4_cancellations c ON c.cancel_month = s.sales_month;

SELECT * FROM v_monthly_net_sales ORDER BY sales_month;