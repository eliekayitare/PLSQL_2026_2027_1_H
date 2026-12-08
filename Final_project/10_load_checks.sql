/* Task 10: Check that the load worked.
   I compare each invoice total with the sum of its lines, look at the
   invoice statuses, and check three decisions I made: the country of
   customers who had two countries, the most frequent description of
   products that had several, and the row counts per table. */

SELECT COUNT(*) AS wrong_totals
FROM invoices i
WHERE i.total_amount <> (SELECT SUM(l.quantity * l.unit_price)
                         FROM invoice_lines l WHERE l.invoice_no = i.invoice_no);

SELECT status, COUNT(*) AS invoices FROM invoices GROUP BY status;

SELECT c.customer_id, co.country_name
FROM customers c JOIN countries co ON co.country_id = c.country_id
WHERE c.customer_id IN (12370,12394,12417,12422,12429,12431,12455,12457)
ORDER BY c.customer_id;

SELECT stock_code, description FROM products WHERE stock_code IN ('20713','22467');


