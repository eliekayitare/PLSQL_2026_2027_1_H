/* Task 8: Check the result of the validation.
   First I count the rejected rows by reason, to see that each rule
   caught what I expected and that exact duplicates equal 5,268.
   Then I profile the clean rows: how many invoices, customers,
   products and countries they contain, and how many lines belong to
   cancelled invoices. COUNT(DISTINCT ...) counts each value once. */

SELECT reason, COUNT(*) AS rows_rejected
FROM rejected_rows
GROUP BY reason
ORDER BY rows_rejected DESC;

SELECT COUNT(DISTINCT invoice_no)  AS invoices,
       COUNT(DISTINCT customer_id) AS customers,
       COUNT(DISTINCT stock_code)  AS products,
       COUNT(DISTINCT country)     AS countries,
       COUNT(CASE WHEN SUBSTR(invoice_no,1,1) = 'C' THEN 1 END) AS cancelled_lines,
       COUNT(CASE WHEN quantity < 0 THEN 1 END) AS negative_lines
FROM clean_rows;


/* Task 8b: Check that each invoice is consistent.
   My invoices table stores one customer and one date per invoice, so
   I count the invoice numbers that appear with more than one
   customer or more than one date. If the result is 0, I can load the
   invoices table safely. */

SELECT COUNT(*) AS inconsistent_invoices
FROM (SELECT invoice_no
      FROM clean_rows
      GROUP BY invoice_no
      HAVING COUNT(DISTINCT customer_id) > 1
          OR COUNT(DISTINCT invoice_date) > 1);
          
/* Task 8c: See why the 31 invoices are inconsistent.
   For each problem invoice I show how many different customers and
   how many different dates it has, plus its earliest and latest date
   and the gap between them in minutes. If the gap is tiny, the
   invoice was probably just recorded across a minute boundary, and
   if there are several customers, the invoice is genuinely mixed. */

SELECT invoice_no,
       COUNT(DISTINCT customer_id)  AS customers,
       COUNT(DISTINCT invoice_date) AS dates,
       MIN(invoice_date) AS first_date,
       MAX(invoice_date) AS last_date,
       ROUND((MAX(invoice_date) - MIN(invoice_date)) * 24 * 60) AS gap_minutes,
       COUNT(*) AS lines_found
FROM clean_rows
GROUP BY invoice_no
HAVING COUNT(DISTINCT customer_id) > 1
    OR COUNT(DISTINCT invoice_date) > 1
ORDER BY customers DESC, gap_minutes DESC;

SELECT reason, COUNT(*) AS rows_rejected
FROM rejected_rows
GROUP BY reason
ORDER BY rows_rejected DESC;